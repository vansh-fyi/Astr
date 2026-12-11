import { cellToLatLng, getResolution, isValidCell } from 'h3-js';
import { buildBundledReleases } from './releases/index.js';
import zoneContract from '../docs/data/zones/schema-2-contract.json' with { type: 'json' };

/**
 * Cloudflare Worker for ASTR Zone API
 *
 * Serves every zone answer from versioned, integrity-checked releases in R2.
 * Each lookup is one etag-pinned ranged read of a single block, checked
 * against the bundled CRC table before any value is returned.
 * The legacy offline download is pinned to the compatible ASTR v1 object.
 *
 * The SQL database that once answered the bare zone route was retired on
 * 2026-12-11 (plan 14-18): the Worker no longer binds or queries it, and the
 * bare route reads the active release from R2 like the schema-2 route does.
 *
 * API:
 *   GET /zone/{h3_index_hex}            → { bortle, ratio, sqm } from the active release
 *   GET /zone/{h3_index_hex}?schema=2   → schema-2 answer (optionally &release={id})
 *   GET /health, /stats                 → active release and bundled metadata (no storage reads)
 *   GET /download                       → streams zones.db from R2 (for offline mode)
 *
 * wrangler.toml:
 *   ZONE_BUCKET    → R2 bucket "astr-zones"
 *   ACTIVE_RELEASE → id of the bundled release that answers unpinned requests
 */

// Cache zone data for 1 hour (it's static satellite data)
const CACHE_TTL = 3600;

// A cell absent from the table is a dark site: Zone 1, ratio 0, sky brightness 22.0.
const IMPLICIT_ZONE = { bortle: 1, ratio: 0, sqm: 22 };

const corsHeaders = {
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Methods': 'GET, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type',
};

function jsonResponse(data, status = 200, extraHeaders = {}) {
    return new Response(JSON.stringify(data), {
        status,
        headers: {
            ...corsHeaders,
            'Content-Type': 'application/json',
            ...extraHeaders,
        },
    });
}

const { headerBytes, recordBytes, blockRecords } = zoneContract.astrV2;

const crcTable = Uint32Array.from({ length: 256 }, (_, value) => {
    for (let bit = 0; bit < 8; bit++) {
        value = (value >>> 1) ^ ((value & 1) ? 0xedb88320 : 0);
    }
    return value >>> 0;
});

export function crc32(bytes) {
    let crc = 0xffffffff;
    for (const value of bytes) crc = (crc >>> 8) ^ crcTable[(crc ^ value) & 255];
    return (crc ^ 0xffffffff) >>> 0;
}

export function loadRelease(meta, indexBuffer, crcBuffer) {
    const blocks = Math.ceil(meta.count / blockRecords);
    if (!Number.isSafeInteger(meta.count) || meta.count < 0 ||
        meta.blockRecords !== blockRecords ||
        meta.byteSize !== headerBytes + meta.count * recordBytes ||
        indexBuffer.byteLength !== blocks * 8 || crcBuffer.byteLength !== blocks * 4 ||
        !Object.hasOwn(zoneContract.models, meta.modelVersion) ||
        zoneContract.models[meta.modelVersion].encodingVersion !== meta.version) {
        throw new Error('Invalid release metadata or block tables');
    }
    const index = new DataView(indexBuffer);
    const checksums = new DataView(crcBuffer);
    const keys = new BigUint64Array(blocks);
    const crc = new Uint32Array(blocks);
    for (let block = 0; block < blocks; block++) {
        keys[block] = index.getBigUint64(block * 8, true);
        if (block && keys[block - 1] >= keys[block]) throw new Error('Unsorted release index');
        crc[block] = checksums.getUint32(block * 4, true);
    }
    return { ...meta, keys, crc };
}

// Return the last index with a key at or below the requested one.
function floorIndex(count, keyAt, target) {
    let lo = 0;
    let hi = count;
    while (lo < hi) {
        const mid = lo + Math.floor((hi - lo) / 2);
        if (keyAt(mid) <= target) lo = mid + 1;
        else hi = mid;
    }
    return lo - 1;
}

function validateCell(hex) {
    return /^[0-9a-f]{15}$/.test(hex) && isValidCell(hex) && getResolution(hex) === 8;
}

function inCoverage(release, hex) {
    const { rule, latMin, latMax } = release?.coverage ?? {};
    if (rule !== 'H3 cell centre latitude' || !Number.isFinite(latMin) ||
        !Number.isFinite(latMax) || latMin > latMax) return null;
    const [latitude] = cellToLatLng(hex);
    return latitude >= latMin && latitude <= latMax;
}

const DEFAULT_ACTIVE = 'legacy-unversioned';
const cacheHeaders = { 'Cache-Control': `public, max-age=${CACHE_TTL}` };

function legacyImplicit(hex) {
    return jsonResponse({ ...IMPLICIT_ZONE, h3: hex, implicit: true }, 200, cacheHeaders);
}

async function handleReleaseLookup(hex, requested, releases, env, legacy = false) {
    const error = (reason, status) => jsonResponse({ reason, h3: hex }, status);
    const id = requested ?? env.ACTIVE_RELEASE ?? DEFAULT_ACTIVE;
    const release = Object.hasOwn(releases, id) ? releases[id] : null;
    if (!release) return error('release_unavailable', requested == null ? 503 : 409);
    if (!release.etag) return error('release_unverified', 503);
    const identity = { h3: hex, release: id, schemaVersion: 2, modelVersion: release.modelVersion };
    const covered = inCoverage(release, hex);
    if (covered === null) return error('release_unverified', 503);
    if (!covered) {
        return legacy ? error('outside_coverage', 404) : jsonResponse({
            ...identity, coverage: 'outside', zone: null, implicit: false, radiance: null, r: null, sqm: null,
        });
    }
    const profile = zoneContract.models[release.modelVersion];
    const implicit = () => legacy ? legacyImplicit(hex) : jsonResponse({
        ...identity, coverage: 'inside', zone: 1, implicit: true, radiance: null, r: null, sqm: null,
        rUpperBound: profile.implicitUpperBound,
    }, 200, cacheHeaders);
    const key = BigInt(`0x${hex}`);
    const block = floorIndex(release.keys.length, index => release.keys[index], key);
    if (block < 0) return implicit();
    const first = block * blockRecords;
    const count = Math.min(blockRecords, release.count - first);
    const length = count * recordBytes;

    try {
        const object = await env.ZONE_BUCKET.get(release.key, {
            range: { offset: headerBytes + first * recordBytes, length },
            onlyIf: { etagMatches: release.etag },
        });
        if (!object || !object.body || typeof object.arrayBuffer !== 'function' ||
            object.size !== release.byteSize ||
            (object.etag != null && object.etag !== release.etag)) {
            return error('release_mismatch', 503);
        }
        const bytes = new Uint8Array(await object.arrayBuffer());
        if (bytes.byteLength !== length || crc32(bytes) !== release.crc[block]) {
            return error('release_corrupt', 503);
        }
        const view = new DataView(bytes.buffer);
        const keyAt = index => view.getBigUint64(index * recordBytes, true);
        const index = floorIndex(count, keyAt, key);
        if (index < 0 || keyAt(index) !== key) return implicit();
        const at = index * recordBytes;
        const zone = view.getUint8(at + 8);
        const radiance = view.getFloat32(at + 9, true);
        const value = view.getFloat32(at + 13, true);
        if (!Number.isFinite(value) || value < 0 || !Number.isFinite(radiance) || radiance < 0 ||
            zone < 1 || zone > profile.maxZone) return error('release_corrupt', 503);
        const r = release.version === 2 ? value : null;
        if (r !== null && zone !== 1 + profile.edges.filter(edge => r >= Math.fround(edge)).length) {
            return error('release_corrupt', 503);
        }
        const sqm = r === null ? value : 22 - 2.5 * Math.log10(1 + r);
        const roundedSqm = Math.round(sqm * 100) / 100;
        if (legacy) {
            const bortle = profile.maxZone === 10 ? Math.max(1, zone - 1) : zone;
            if (profile.maxZone === 10 && bortle === 1) return legacyImplicit(hex);
            return jsonResponse({
                bortle, ratio: Math.round(radiance * 100) / 100, sqm: roundedSqm, h3: hex,
            }, 200, cacheHeaders);
        }
        return jsonResponse({
            ...identity, coverage: 'inside', zone, implicit: false,
            radiance: Math.round(radiance * 10000) / 10000, r, sqm: roundedSqm,
        }, 200, cacheHeaders);
    } catch (cause) {
        console.error('Zone release range read failed', cause);
        return error('storage_error', 500);
    }
}

export function createWorker(releases) {
    return { async fetch(request, env) {
        const url = new URL(request.url);
        const path = url.pathname;

        // CORS preflight
        if (request.method === 'OPTIONS') {
            return new Response(null, { headers: corsHeaders });
        }

        // Route: GET /zone/{h3_hex}
        const zoneMatch = path.match(/^\/zone\/([^/]+)$/);
        if (zoneMatch) {
            const h3Hex = zoneMatch[1].toLowerCase();
            if (url.searchParams.get('schema') === '2') {
                if (!validateCell(h3Hex)) {
                    return jsonResponse({ reason: 'invalid_cell', h3: h3Hex }, 400);
                }
                const releaseId = url.searchParams.get('release');
                return handleReleaseLookup(h3Hex, releaseId, releases, env);
            }
            if (!validateCell(h3Hex)) return jsonResponse({ reason: 'invalid_cell', h3: h3Hex }, 400);
            return handleZoneLookup(h3Hex, releases, env);
        }

        if (path === '/health' || path === '/stats') {
            const active = env.ACTIVE_RELEASE ?? DEFAULT_ACTIVE;
            const bundled = Object.values(releases).map(({ id, count, byteSize, sha256 }) => ({ id, count, byteSize, sha256 }));
            return jsonResponse({ status: Object.hasOwn(releases, active) ? 'ok' : 'error', active, releases: bundled },
                Object.hasOwn(releases, active) ? 200 : 503);
        }

        if (path === '/download') {
            if (url.searchParams.get('schema') !== '2') {
                const pinned = releases[zoneContract.download.legacyRelease];
                return pinned?.etag ? handleReleaseDownload(env, pinned, true) : handleDownload(env);
            }
            const requested = url.searchParams.get('release');
            const selected = requested ?? env.ACTIVE_RELEASE ?? DEFAULT_ACTIVE;
            const release = Object.hasOwn(releases, selected) ? releases[selected] : null;
            if (!release) return jsonResponse({ reason: 'release_unavailable' }, requested ? 409 : 503);
            if (!release.etag) return jsonResponse({ reason: 'release_unverified' }, 503);
            return handleReleaseDownload(env, release, false);
        }

        return jsonResponse({ error: 'Not Found' }, 404);
    } };
}

export const BUNDLED_RELEASES = buildBundledReleases(loadRelease);
export default createWorker(BUNDLED_RELEASES);

// ============================================================================
// Route Handlers
// ============================================================================

/**
 * Look up zone data for a given H3 hex index on the bare (legacy) route.
 *
 * Reads the active release from R2 and answers in the legacy shape
 * { bortle, ratio, sqm, h3 }. A release stores only lit cells, so a cell
 * inside coverage with no record is a dark site: it is answered as implicit
 * Zone 1 (ratio 0, sky brightness 22.0) with `implicit: true`, by owner
 * decision of 2026-11-07 (see website/content/light-pollution.mdx and
 * zone-scale.mdx). A cell outside the release's coverage is a 404
 * `outside_coverage`. Only the not-found path is implicit: an unverified,
 * mismatched or corrupt release and a storage error are typed errors, never
 * Zone 1.
 */
function handleZoneLookup(h3Hex, releases, env) {
    return handleReleaseLookup(h3Hex, null, releases, env, true);
}


async function handleReleaseDownload(env, release, legacy) {
    try {
        const object = await env.ZONE_BUCKET.get(release.key, { onlyIf: { etagMatches: release.etag } });
        if (!object) return jsonResponse({ reason: 'release_unavailable' }, 404);
        if (!object.body || object.size !== release.byteSize || object.etag !== release.etag) {
            return jsonResponse({ reason: 'release_mismatch' }, 503);
        }
        const filename = legacy ? 'zones.db' : `astr-zones-${release.id}.bin`;
        return new Response(object.body, { headers: {
            ...corsHeaders,
            'Access-Control-Expose-Headers': 'X-Astr-Release, X-Astr-Sha256',
            'Content-Type': 'application/octet-stream',
            'Content-Length': String(release.byteSize),
            'Content-Disposition': `attachment; filename="${filename}"`,
            'X-Astr-Release': release.id,
            'X-Astr-Sha256': release.sha256,
        } });
    } catch (error) {
        console.error('Release download failed:', error);
        return jsonResponse({ reason: 'storage_error' }, 500);
    }
}


/**
 * Stream zones.db from R2 for offline download.
 * 
 * Sends the file with Content-Length header so clients can show progress.
 * Uses R2's streaming response to avoid loading the full file into memory.
 */
async function handleDownload(env) {
    try {
        const obj = await env.ZONE_BUCKET.get('zones.db');

        if (!obj) {
            return jsonResponse({ error: 'zones.db not found in R2' }, 404);
        }

        return new Response(obj.body, {
            headers: {
                ...corsHeaders,
                'Content-Type': 'application/octet-stream',
                'Content-Length': obj.size.toString(),
                'Content-Disposition': 'attachment; filename="zones.db"',
            },
        });
    } catch (e) {
        console.error('Download error:', e);
        return jsonResponse({ error: 'Download failed' }, 500);
    }
}

import zoneContract from '../docs/data/zones/schema-2-contract.json' with { type: 'json' };

/**
 * Cloudflare Worker for ASTR Zone API
 * 
 * Serves zone data from Cloudflare D1 (SQLite) database.
 * Fallback zones.db download served from R2 for offline mode.
 * 
 * API:
 *   GET /zone/{h3_index_hex}  → { bortle, ratio, sqm } or missing coverage
 *   GET /health               → { status: "ok" } (reads one row)
 *   GET /stats                → { records, backend } (reads one meta row)
 *   GET /download             → streams zones.db from R2 (for offline mode)
 * 
 * wrangler.toml bindings:
 *   DB          → D1 database "astr-zones-db"
 *   ZONE_BUCKET → R2 bucket "astr-zones" (for /download endpoint)
 *
 * Cost rule: every D1 query here reads at most one row. D1 bills rows read,
 * and `count(*)` on the zones table reads all 37.5M of them, over the free
 * daily limit in one public request. Never count the table in a handler.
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

async function handleReleaseLookup(hex, id, releases, env) {
    const error = (reason, status) => jsonResponse({ reason, h3: hex }, status);
    const release = Object.hasOwn(releases, id) ? releases[id] : null;
    if (!release) return error('release_unavailable', 409);
    if (!release.etag) return error('release_unverified', 503);
    const key = BigInt(`0x${hex}`);
    const block = floorIndex(release.keys.length, index => release.keys[index], key);
    if (block < 0) return error('not_implemented', 503);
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
        if (index < 0 || keyAt(index) !== key) return error('not_implemented', 503);
        if (release.version !== 2) return error('not_implemented', 503);
        const at = index * recordBytes;
        const zone = view.getUint8(at + 8);
        const radiance = view.getFloat32(at + 9, true);
        const r = view.getFloat32(at + 13, true);
        const profile = zoneContract.models[release.modelVersion];
        const expectedZone = 1 + profile.edges.filter(edge => r >= Math.fround(edge)).length;
        if (!Number.isFinite(r) || r < 0 || !Number.isFinite(radiance) || radiance < 0 ||
            zone !== expectedZone) return error('release_corrupt', 503);
        const sqm = 22 - 2.5 * Math.log10(1 + r);
        return jsonResponse({
            h3: hex, release: id, schemaVersion: 2, modelVersion: release.modelVersion,
            coverage: 'inside', zone, implicit: false,
            radiance: Math.round(radiance * 10000) / 10000, r,
            sqm: Math.round(sqm * 100) / 100,
        }, 200, { 'Cache-Control': `public, max-age=${CACHE_TTL}` });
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
        const zoneMatch = path.match(/^\/zone\/([0-9a-fA-F]+)$/);
        if (zoneMatch) {
            const h3Hex = zoneMatch[1].toLowerCase();
            if (url.searchParams.get('schema') === '2') {
                if (!/^88[0-9a-f]{13}$/.test(h3Hex)) {
                    return jsonResponse({ reason: 'invalid_cell', h3: h3Hex }, 400);
                }
                const releaseId = url.searchParams.get('release') ?? env.ACTIVE_RELEASE;
                return handleReleaseLookup(h3Hex, releaseId, releases, env);
            }
            return handleZoneLookup(h3Hex, env);
        }

        // Route: GET /health
        if (path === '/health') {
            return handleHealth(env);
        }

        // Route: GET /stats
        if (path === '/stats') {
            return handleStats(env);
        }

        // Route: GET /download — stream zones.db from R2 for offline mode
        if (path === '/download') {
            return handleDownload(env);
        }

        return jsonResponse({ error: 'Not Found' }, 404);
    } };
}

export default createWorker({});

// ============================================================================
// Route Handlers
// ============================================================================

/**
 * Look up zone data for a given H3 hex index.
 * 
 * D1 table schema:
 *   zones(h3 INTEGER PRIMARY KEY, zone INTEGER, radiance REAL, sqm REAL)
 * 
 * "h3" is stored as a signed 64-bit integer (SQLite INTEGER).
 * We convert the hex string to a BigInt, then to a signed int for SQL.
 *
 * The validated global table stores only lit cells, so a cell with no row is
 * a dark site: it is answered as implicit Zone 1 (ratio 0, sky brightness
 * 22.0) with `implicit: true`, by owner decision of 2026-11-07 (see
 * website/content/light-pollution.mdx and zone-scale.mdx). Only the
 * not-found path is implicit; a D1 error is still a 500 and never Zone 1.
 */
async function handleZoneLookup(h3Hex, env) {
    try {
        // Convert hex to BigInt, then to signed 64-bit for D1 (SQLite stores signed)
        const h3BigInt = BigInt('0x' + h3Hex);

        // Convert unsigned to signed 64-bit representation
        const h3Signed = toSigned64(h3BigInt);

        const row = await env.DB.prepare(
            'SELECT zone, radiance, sqm FROM zones WHERE h3 = ?'
        ).bind(h3Signed.toString()).first();

        if (row) {
            return jsonResponse({
                bortle: row.zone,
                ratio: Math.round(row.radiance * 100) / 100,
                sqm: Math.round(row.sqm * 100) / 100,
                h3: h3Hex,
            }, 200, {
                'Cache-Control': `public, max-age=${CACHE_TTL}`,
            });
        }

        // The table stores only lit cells: an absent cell is implicit Zone 1.
        return jsonResponse({
            bortle: IMPLICIT_ZONE.bortle,
            ratio: IMPLICIT_ZONE.ratio,
            sqm: IMPLICIT_ZONE.sqm,
            h3: h3Hex,
            implicit: true,
        }, 200, {
            'Cache-Control': `public, max-age=${CACHE_TTL}`,
        });

    } catch (error) {
        console.error('Zone lookup error:', error);
        return jsonResponse({ error: 'Internal server error' }, 500);
    }
}


/**
 * D1 is reachable and the zones table has data: one row read.
 */
async function handleHealth(env) {
    try {
        const row = await env.DB.prepare('SELECT 1 AS ok FROM zones LIMIT 1').first();
        if (!row) {
            return jsonResponse({ status: 'error', message: 'zones table is empty' }, 503);
        }
        return jsonResponse({ status: 'ok' });
    } catch (e) {
        return jsonResponse({ status: 'error', message: e.message }, 503);
    }
}


/**
 * The record count written at import time (zones_meta.sql): one row read.
 * Missing until that file has been loaded; reported as such, never counted.
 */
async function handleStats(env) {
    try {
        const row = await env.DB.prepare("SELECT value FROM meta WHERE key = 'records'").first();
        if (!row) {
            return jsonResponse({ records: null, backend: 'd1', reason: 'not_recorded' });
        }
        return jsonResponse({ records: row.value, backend: 'd1' });
    } catch (e) {
        if (/no such table/i.test(e.message)) {
            return jsonResponse({ records: null, backend: 'd1', reason: 'not_recorded' });
        }
        return jsonResponse({ error: e.message }, 500);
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


// ============================================================================
// Helpers
// ============================================================================

/**
 * Convert an unsigned 64-bit BigInt to signed 64-bit representation.
 * 
 * SQLite/D1 stores INTEGER as signed. H3 indices use the full unsigned
 * 64-bit range, so values with the high bit set appear negative in SQL.
 */
function toSigned64(unsigned) {
    const MAX_UINT64 = (1n << 64n) - 1n;
    const MAX_INT64 = (1n << 63n) - 1n;

    if (unsigned > MAX_UINT64) {
        throw new Error('Value exceeds uint64 range');
    }

    if (unsigned > MAX_INT64) {
        // High bit set → negative in signed representation
        return unsigned - (1n << 64n);
    }

    return unsigned;
}

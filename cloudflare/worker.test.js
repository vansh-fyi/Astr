import { describe, it, expect, vi } from 'vitest';

// Import the worker module
import { readFileSync } from 'node:fs';
import worker, { BUNDLED_RELEASES, createWorker, crc32, loadRelease } from './worker.js';

// Zone lookups are served only from R2 releases (the SQL backend was retired
// in plan 14-18). The legacy-shape assertions below run against a small
// ASTR v1 release built in memory and read through the same ranged-read path
// production uses.

// ============================================================================
// Mock factories
// ============================================================================

function mockR2(body, size) {
    return {
        get: vi.fn().mockResolvedValue(body ? { body, size } : null),
    };
}

function mockR2Error(error) {
    return {
        get: vi.fn().mockRejectedValue(new Error(error)),
    };
}

function makeRequest(path, method = 'GET') {
    return new Request(`https://worker.test${path}`, { method });
}

const backing = bytes => bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength);

/** A bucket that answers etag-pinned ranged reads from `data`, as R2 does. */
function rangeBucket(data, etag) {
    return {
        get: vi.fn(async (_, { range, onlyIf }) => onlyIf.etagMatches === etag ? {
            body: true,
            size: data.length,
            etag,
            arrayBuffer: async () => backing(data.subarray(range.offset, range.offset + range.length)),
        } : null),
    };
}

const fixtureMeta = JSON.parse(readFileSync(new URL('./test/fixtures/zr-test-1/release.json', import.meta.url)));

/**
 * One-block ASTR v1 release (the legacy-unversioned format) holding `rows`
 * of { h3, zone, radiance, sqm }, with its bucket.
 */
function legacyRelease(rows, id = 'legacy-unversioned') {
    const sorted = [...rows].sort((a, b) => (BigInt(`0x${a.h3}`) < BigInt(`0x${b.h3}`) ? -1 : 1));
    const data = Buffer.alloc(16 + 20 * sorted.length);
    data.write('ASTR');
    data[4] = 1;
    data.writeBigUInt64LE(BigInt(sorted.length), 8);
    sorted.forEach(({ h3, zone, radiance, sqm }, index) => {
        const at = 16 + index * 20;
        data.writeBigUInt64LE(BigInt(`0x${h3}`), at);
        data[at + 8] = zone;
        data.writeFloatLE(radiance, at + 9);
        data.writeFloatLE(sqm, at + 13);
    });
    const checksum = Buffer.alloc(4);
    checksum.writeUInt32LE(crc32(data.subarray(16)));
    const etag = `fixture-etag-${id}`;
    const release = loadRelease({
        ...fixtureMeta, id, key: 'zones.db', version: 1, count: sorted.length, byteSize: data.length,
        modelVersion: 'astr-zone-legacy-thresholds-2', etag,
    }, backing(data.subarray(16, 24)), backing(checksum));
    return { release, bucket: rangeBucket(data, etag), data };
}

// Resolution-8 cells: two lit (New York), one dark gap next to them, one
// south of the release's coverage (latitude -85).
const LIT = '882a1072d7fffff';
const LIT_2 = '882a100c37fffff';
const DARK = '8858e06829fffff';
const OUTSIDE = '88f168c751fffff';

function legacyFixture(rows = [
    { h3: LIT, zone: 5, radiance: 0.456789, sqm: 19.876 },
    { h3: LIT_2, zone: 3, radiance: 0.1, sqm: 21.0 },
]) {
    const { release, bucket } = legacyRelease(rows);
    return { legacyWorker: createWorker({ [release.id]: release }), bucket, release };
}

// ============================================================================
// Tests
// ============================================================================

describe('Cloudflare Worker', () => {
    describe('CORS', () => {
        it('returns CORS headers on OPTIONS preflight', async () => {
            const env = { ZONE_BUCKET: mockR2(null, 0) };
            const res = await worker.fetch(makeRequest('/zone/abc', 'OPTIONS'), env);

            expect(res.headers.get('Access-Control-Allow-Origin')).toBe('*');
            expect(res.headers.get('Access-Control-Allow-Methods')).toContain('GET');
        });
    });

    describe('GET /zone/:h3hex (legacy shape, served from the active R2 release)', () => {
        it('returns zone data for a stored cell', async () => {
            const { legacyWorker, bucket } = legacyFixture();

            const res = await legacyWorker.fetch(makeRequest(`/zone/${LIT}`), { ZONE_BUCKET: bucket });
            const body = await res.json();

            expect(res.status).toBe(200);
            expect(body.bortle).toBe(5);
            expect(body.ratio).toBe(0.46);   // rounded to 2 decimals
            expect(body.sqm).toBe(19.88);    // rounded to 2 decimals
            expect(body.h3).toBe(LIT);
        });

        it('answers an absent cell with implicit Zone 1 (a dark site) and the same public cache header', async () => {
            const { legacyWorker, bucket } = legacyFixture();

            const res = await legacyWorker.fetch(makeRequest(`/zone/${DARK}`), { ZONE_BUCKET: bucket });
            const body = await res.json();

            expect(res.status).toBe(200);
            expect(body.bortle).toBe(1);
            expect(body.ratio).toBe(0);
            expect(body.sqm).toBe(22);
            expect(body.h3).toBe(DARK);
            expect(body.implicit).toBe(true);
            expect(body.reason).toBeUndefined();
            expect(res.headers.get('Cache-Control')).toContain('max-age=3600');
        });

        it('does not mark a measured row as implicit', async () => {
            const { legacyWorker, bucket } = legacyFixture();

            const res = await legacyWorker.fetch(makeRequest(`/zone/${LIT}`), { ZONE_BUCKET: bucket });
            const body = await res.json();

            expect(body.implicit).toBeUndefined();
        });

        it('answers a cell outside the release coverage with 404 outside_coverage and no storage read', async () => {
            const { legacyWorker, bucket } = legacyFixture();

            const res = await legacyWorker.fetch(makeRequest(`/zone/${OUTSIDE}`), { ZONE_BUCKET: bucket });

            expect(res.status).toBe(404);
            expect(await res.json()).toEqual({ reason: 'outside_coverage', h3: OUTSIDE });
            expect(bucket.get).not.toHaveBeenCalled();
        });

        it('returns 500 storage_error on an R2 error, never implicit Zone 1', async () => {
            const { legacyWorker } = legacyFixture();
            const log = vi.spyOn(console, 'error').mockImplementation(() => {});
            try {
                const res = await legacyWorker.fetch(makeRequest(`/zone/${LIT}`), { ZONE_BUCKET: mockR2Error('R2 offline') });
                const body = await res.json();

                expect(res.status).toBe(500);
                expect(body).toEqual({ reason: 'storage_error', h3: LIT });
            } finally {
                log.mockRestore();
            }
        });

        it('handles Cache-Control header for found zones', async () => {
            const { legacyWorker, bucket } = legacyFixture();

            const res = await legacyWorker.fetch(makeRequest(`/zone/${LIT_2}`), { ZONE_BUCKET: bucket });

            expect(res.headers.get('Cache-Control')).toContain('max-age=3600');
        });

        it('normalises hex to lowercase before lookup', async () => {
            const { legacyWorker, bucket } = legacyFixture();

            const res = await legacyWorker.fetch(makeRequest(`/zone/${LIT.toUpperCase()}`), { ZONE_BUCKET: bucket });
            const body = await res.json();

            expect(body.h3).toBe(LIT);
            expect(body.bortle).toBe(5);
        });

        it('rejects a malformed or non-resolution-8 cell with 400 invalid_cell and no storage read', async () => {
            const { legacyWorker, bucket } = legacyFixture();

            for (const hex of ['abc123', '8a2a1072b59ffff', 'zzzz']) {
                const res = await legacyWorker.fetch(makeRequest(`/zone/${hex}`), { ZONE_BUCKET: bucket });
                expect(res.status).toBe(400);
                expect((await res.json()).reason).toBe('invalid_cell');
            }
            expect(bucket.get).not.toHaveBeenCalled();
        });

        it('reads the active release with one ranged read pinned by its etag', async () => {
            const { legacyWorker, bucket, release } = legacyFixture();

            await legacyWorker.fetch(makeRequest(`/zone/${LIT}`), { ZONE_BUCKET: bucket });

            expect(bucket.get).toHaveBeenCalledExactlyOnceWith('zones.db', {
                range: { offset: 16, length: 20 * release.count },
                onlyIf: { etagMatches: release.etag },
            });
        });
    });

    describe('GET /health and /stats', () => {
        it('surfaces bundled release metadata without touching R2', async () => {
            const bucket = mockR2Error('R2 offline');
            for (const path of ['/health', '/stats']) {
                const response = await worker.fetch(makeRequest(path), { ZONE_BUCKET: bucket });
                expect(response.status).toBe(200);
                expect(await response.json()).toMatchObject({
                    status: 'ok', active: 'legacy-unversioned',
                    // The legacy release stays bundled as the rollback target next to newer releases.
                    releases: expect.arrayContaining([
                        expect.objectContaining({ id: 'legacy-unversioned', count: 37528537, byteSize: 750570756 }),
                    ]),
                });
            }
            expect(bucket.get).not.toHaveBeenCalled();
            expect(BUNDLED_RELEASES['legacy-unversioned'].keys).toHaveLength(36649);
            expect(BUNDLED_RELEASES['legacy-unversioned'].crc).toHaveLength(36649);
        });

        it('reports an unbundled active pointer as unavailable', async () => {
            const response = await worker.fetch(makeRequest('/health'), { ACTIVE_RELEASE: 'not-bundled' });
            expect(response.status).toBe(503);
        });
    });

    describe('R2-only serving', () => {
        // The SQL store once answered the bare route; a single count over its
        // 37.5M rows exhausted the free daily limit. It is retired, so no
        // route may reach for any binding other than the bucket and the pointer.
        it('no route reads any binding but ZONE_BUCKET and ACTIVE_RELEASE', async () => {
            const { legacyWorker, bucket } = legacyFixture();
            const read = new Set();
            const env = new Proxy({ ZONE_BUCKET: bucket }, {
                get(target, key) {
                    if (typeof key === 'string') read.add(key);
                    return target[key];
                },
            });
            for (const path of [`/zone/${LIT}`, `/zone/${DARK}`, `/zone/${OUTSIDE}`, `/zone/${LIT}?schema=2`,
                '/health', '/stats', '/download', '/download?schema=2', '/unknown']) {
                await legacyWorker.fetch(makeRequest(path), env);
            }
            expect([...read].sort()).toEqual(['ACTIVE_RELEASE', 'ZONE_BUCKET']);
        });

        it('wrangler.toml binds no SQL database and no backend switch', () => {
            const toml = readFileSync(new URL('./wrangler.toml', import.meta.url), 'utf8');
            expect(toml).not.toMatch(/^\s*\[\[d1_databases\]\]/m);
            expect(toml).not.toMatch(/^\s*LEGACY_BACKEND\s*=/m);
            expect(toml).toMatch(/^\s*ACTIVE_RELEASE\s*=\s*"[^"]+"/m);
            expect(toml).toMatch(/^\s*binding\s*=\s*"ZONE_BUCKET"/m);
        });
    });

    describe('GET /download', () => {
        // The bundled legacy release carries the etag verified against its
        // manifest (plan 14-12), so the legacy download is pinned to it.
        const pinned = BUNDLED_RELEASES['legacy-unversioned'];

        it('streams the verified zones.db from R2, pinned by etag', async () => {
            const fileBody = new ReadableStream();
            const bucket = { get: vi.fn().mockResolvedValue({ body: fileBody, size: pinned.byteSize, etag: pinned.etag }) };
            const env = { ZONE_BUCKET: bucket };

            const res = await worker.fetch(makeRequest('/download'), env);

            expect(pinned.etag).toMatch(/^[0-9a-f]{32}(-\d+)?$/);
            expect(bucket.get).toHaveBeenCalledExactlyOnceWith('zones.db', { onlyIf: { etagMatches: pinned.etag } });
            expect(res.status).toBe(200);
            expect(res.headers.get('Content-Type')).toBe('application/octet-stream');
            expect(res.headers.get('Content-Length')).toBe(String(pinned.byteSize));
            expect(res.headers.get('Content-Disposition')).toContain('zones.db');
            expect(res.headers.get('X-Astr-Release')).toBe('legacy-unversioned');
        });

        it('refuses an object whose size or etag differs from the verified release', async () => {
            const env = { ZONE_BUCKET: mockR2(new ReadableStream(), 1048576) };

            const res = await worker.fetch(makeRequest('/download'), env);

            expect(res.status).toBe(503);
            expect((await res.json()).reason).toBe('release_mismatch');
        });

        it('returns 404 when zones.db not in R2', async () => {
            const env = { ZONE_BUCKET: mockR2(null, 0) };

            const res = await worker.fetch(makeRequest('/download'), env);
            const body = await res.json();

            expect(res.status).toBe(404);
            expect(body.reason).toBe('release_unavailable');
        });

        it('streams the unpinned object while the release has no verified etag', async () => {
            const unverified = createWorker({ [pinned.id]: { ...pinned, etag: null } });
            const env = { ZONE_BUCKET: mockR2(new ReadableStream(), 1048576) };

            const res = await unverified.fetch(makeRequest('/download'), env);

            expect(res.status).toBe(200);
            expect(res.headers.get('Content-Length')).toBe('1048576');
            expect(env.ZONE_BUCKET.get).toHaveBeenCalledExactlyOnceWith('zones.db');
        });

        it('returns 500 on R2 error', async () => {
            const env = { ZONE_BUCKET: mockR2Error('R2 unavailable') };

            const res = await worker.fetch(makeRequest('/download'), env);

            expect(res.status).toBe(500);
        });
    });

    describe('Unknown routes', () => {
        it('returns 404 for unknown paths', async () => {
            const env = { ZONE_BUCKET: mockR2(null, 0) };

            const res = await worker.fetch(makeRequest('/unknown'), env);
            const body = await res.json();

            expect(res.status).toBe(404);
            expect(body.error).toBe('Not Found');
        });
    });
});

describe('schema 2 tracer', () => {
    const read = file => readFileSync(new URL(`./test/fixtures/zr-test-1/${file}`, import.meta.url));
    const bytes = read('zones.bin');
    const index = read('index.bin');
    const crc = read('crc.bin');
    const metadata = JSON.parse(read('release.json'));
    const release = loadRelease(metadata, backing(index), backing(crc));
    const expected = JSON.parse(readFileSync(new URL('../test/fixtures/zone_release/v2_found.json', import.meta.url)));
    const schemaWorker = createWorker({ [release.id]: release });
    const lookup = (bucket, id = release.id, hex = expected.h3) =>
        schemaWorker.fetch(makeRequest(`/zone/${hex}?schema=2&release=${id}`), { ZONE_BUCKET: bucket });
    const fixtureBucket = (data = bytes, etag = release.etag) => rangeBucket(data, etag);

    it('returns the shared response with one matched ranged read', async () => {
        const bucket = fixtureBucket();
        const response = await lookup(bucket);
        expect(response.status).toBe(200);
        expect(await response.json()).toEqual(expected);
        expect(bucket.get).toHaveBeenCalledExactlyOnceWith(release.key, {
            range: { offset: 16 + 1024 * 20, length: 1024 * 20 },
            onlyIf: { etagMatches: release.etag },
        });
    });

    it('distinguishes outside coverage, sparse darkness, and malformed cells', async () => {
        const bucket = fixtureBucket();
        const outside = await lookup(bucket, release.id, '88f29380e1fffff');
        expect(outside.status).toBe(200);
        expect(await outside.json()).toMatchObject({ coverage: 'outside', zone: null });
        const sparse = await lookup(bucket, release.id, '88754e6499fffff');
        expect(sparse.status).toBe(200);
        expect(await sparse.json()).toMatchObject({ coverage: 'inside', zone: 1, r: null, rUpperBound: .32 });
        const invalid = await lookup(bucket, release.id, 'abc');
        expect(invalid.status).toBe(400);
        expect((await invalid.json()).reason).toBe('invalid_cell');
    });

    it('dispatches explicit downloads with the resolved release ETag and identity', async () => {
        const bucket = { get: vi.fn(async () => ({
            body: new ReadableStream(), size: release.byteSize, etag: release.etag,
        })) };
        const response = await schemaWorker.fetch(makeRequest(`/download?schema=2&release=${release.id}`), {
            ZONE_BUCKET: bucket,
        });
        expect(response.status).toBe(200);
        expect(response.headers.get('X-Astr-Release')).toBe(release.id);
        expect(response.headers.get('X-Astr-Sha256')).toBe(release.sha256);
        expect(bucket.get).toHaveBeenCalledExactlyOnceWith(release.key, { onlyIf: { etagMatches: release.etag } });
    });

    it('returns the selected ten-zone sparse bound without changing nine-zone reads', async () => {
        const ten = { ...release, id: 'ten', modelVersion: 'astr-zone-calibrated-10-1' };
        const both = createWorker({ [release.id]: release, [ten.id]: ten });
        const bucket = fixtureBucket();
        for (const [id, bound] of [[release.id, .32], [ten.id, .08]]) {
            const response = await both.fetch(makeRequest(`/zone/88754e6499fffff?schema=2&release=${id}`), {
                ZONE_BUCKET: bucket, ACTIVE_RELEASE: ten.id,
            });
            expect(response.status).toBe(200);
            expect(await response.json()).toMatchObject({ release: id, zone: 1, rUpperBound: bound });
        }
    });

    it('does not treat a missing release, ETag mismatch or corrupt block as darkness', async () => {
        const damaged = Buffer.from(bytes);
        damaged[16 + 1024 * 20] ^= 1;
        for (const [bucket, id, status, reason] of [
            [fixtureBucket(), 'other', 409, 'release_unavailable'],
            [fixtureBucket(bytes, 'wrong'), release.id, 503, 'release_mismatch'],
            [fixtureBucket(damaged), release.id, 503, 'release_corrupt'],
        ]) {
            const response = await lookup(bucket, id);
            expect(response.status).toBe(status);
            expect(await response.json()).toEqual({ reason, h3: expected.h3 });
        }
    });

    it('returns storage failure after a throwing range read', async () => {
        const log = vi.spyOn(console, 'error').mockImplementation(() => {});
        try {
            const response = await lookup(mockR2Error('test failure'));
            expect(response.status).toBe(500);
            expect((await response.json()).reason).toBe('storage_error');
        } finally {
            log.mockRestore();
        }
    });

    it('serves the legacy response from an ASTR v1 release byte for byte as the retired backend did', async () => {
        // The retired backend answered a stored row { zone 5, radiance 3.25, sqm 19.375 } with
        // exactly this body; the R2 path must keep the same text (field order and rounding).
        const h3 = expected.h3;
        const { release: v1, bucket } = legacyRelease([{ h3, zone: 5, radiance: 3.25, sqm: 19.375 }]);
        const v1Worker = createWorker({ [v1.id]: v1 });
        const r2 = await v1Worker.fetch(makeRequest(`/zone/${h3}`), { ZONE_BUCKET: bucket });
        expect(r2.status).toBe(200);
        expect(await r2.text()).toBe(JSON.stringify({ bortle: 5, ratio: 3.25, sqm: 19.38, h3 }));
    });

    it('returns a typed error before reading an unverified or unbundled active release', async () => {
        const unverified = createWorker({ [release.id]: { ...release, etag: null } });
        const bucket = fixtureBucket();
        for (const [id, reason] of [[release.id, 'release_unverified'], ['missing', 'release_unavailable']]) {
            for (const suffix of ['?schema=2', '']) {
                const response = await unverified.fetch(makeRequest(`/zone/${expected.h3}${suffix}`), {
                    ZONE_BUCKET: bucket, ACTIVE_RELEASE: id,
                });
                expect(response.status).toBe(503);
                expect((await response.json()).reason).toBe(reason);
            }
        }
        expect(bucket.get).not.toHaveBeenCalled();
    });

    it('agrees with the independently generated CRC for every fixture block', () => {
        for (let block = 0; block < release.crc.length; block++) {
            const offset = 16 + block * 1024 * 20;
            expect(crc32(bytes.subarray(offset, offset + 1024 * 20))).toBe(crc.readUInt32LE(block * 4));
        }
    });
});

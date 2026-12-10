import { describe, it, expect, vi, beforeEach } from 'vitest';

// Import the worker module
import { readFileSync } from 'node:fs';
import worker, { BUNDLED_RELEASES, createWorker, crc32, loadRelease } from './worker.js';

// ============================================================================
// Mock factories
// ============================================================================

function mockD1(rows) {
    return {
        prepare: vi.fn().mockReturnValue({
            bind: vi.fn().mockReturnValue({
                first: vi.fn().mockResolvedValue(rows),
            }),
            first: vi.fn().mockResolvedValue(rows),
        }),
    };
}

function mockD1Error(error) {
    return {
        prepare: vi.fn().mockReturnValue({
            bind: vi.fn().mockReturnValue({
                first: vi.fn().mockRejectedValue(new Error(error)),
            }),
            first: vi.fn().mockRejectedValue(new Error(error)),
        }),
    };
}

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

// ============================================================================
// Tests
// ============================================================================

describe('Cloudflare Worker', () => {
    describe('CORS', () => {
        it('returns CORS headers on OPTIONS preflight', async () => {
            const env = { DB: mockD1(null), ZONE_BUCKET: mockR2(null, 0) };
            const res = await worker.fetch(makeRequest('/zone/abc', 'OPTIONS'), env);

            expect(res.headers.get('Access-Control-Allow-Origin')).toBe('*');
            expect(res.headers.get('Access-Control-Allow-Methods')).toContain('GET');
        });
    });

    describe('GET /zone/:h3hex', () => {
        it('returns zone data when found in D1', async () => {
            const row = { zone: 5, radiance: 0.456789, sqm: 19.876 };
            const env = { DB: mockD1(row), ZONE_BUCKET: mockR2(null, 0) };

            const res = await worker.fetch(makeRequest('/zone/8a2a1072b59ffff'), env);
            const body = await res.json();

            expect(res.status).toBe(200);
            expect(body.bortle).toBe(5);
            expect(body.ratio).toBe(0.46);   // rounded to 2 decimals
            expect(body.sqm).toBe(19.88);    // rounded to 2 decimals
            expect(body.h3).toBe('8a2a1072b59ffff');
        });

        it('answers an absent cell with implicit Zone 1 (a dark site) and the same public cache header', async () => {
            const env = { DB: mockD1(null), ZONE_BUCKET: mockR2(null, 0) };

            const res = await worker.fetch(makeRequest('/zone/8a2a1072b59ffff'), env);
            const body = await res.json();

            expect(res.status).toBe(200);
            expect(body.bortle).toBe(1);
            expect(body.ratio).toBe(0);
            expect(body.sqm).toBe(22);
            expect(body.h3).toBe('8a2a1072b59ffff');
            expect(body.implicit).toBe(true);
            expect(body.reason).toBeUndefined();
            expect(res.headers.get('Cache-Control')).toContain('max-age=3600');
        });

        it('does not mark a measured row as implicit', async () => {
            const row = { zone: 5, radiance: 0.456789, sqm: 19.876 };
            const env = { DB: mockD1(row), ZONE_BUCKET: mockR2(null, 0) };

            const res = await worker.fetch(makeRequest('/zone/8a2a1072b59ffff'), env);
            const body = await res.json();

            expect(body.implicit).toBeUndefined();
        });

        it('returns 500 on D1 error', async () => {
            const env = { DB: mockD1Error('DB offline'), ZONE_BUCKET: mockR2(null, 0) };

            const res = await worker.fetch(makeRequest('/zone/abc123'), env);
            const body = await res.json();

            expect(res.status).toBe(500);
            expect(body.error).toBe('Internal server error');
        });

        it('handles Cache-Control header for found zones', async () => {
            const row = { zone: 3, radiance: 0.1, sqm: 21.0 };
            const env = { DB: mockD1(row), ZONE_BUCKET: mockR2(null, 0) };

            const res = await worker.fetch(makeRequest('/zone/abc'), env);

            expect(res.headers.get('Cache-Control')).toContain('max-age=3600');
        });

        it('normalises hex to lowercase before lookup', async () => {
            const row = { zone: 4, radiance: 0.5, sqm: 20.0 };
            const db = mockD1(row);
            const env = { DB: db, ZONE_BUCKET: mockR2(null, 0) };

            const res = await worker.fetch(makeRequest('/zone/ABC123'), env);
            const body = await res.json();

            expect(body.h3).toBe('abc123');
        });
    });

    describe('GET /health and /stats', () => {
        it('surfaces bundled release metadata without touching D1 or R2', async () => {
            const db = mockD1Error('connection lost');
            const bucket = mockR2Error('R2 offline');
            for (const path of ['/health', '/stats']) {
                const response = await worker.fetch(makeRequest(path), { DB: db, ZONE_BUCKET: bucket });
                expect(response.status).toBe(200);
                expect(await response.json()).toMatchObject({
                    status: 'ok', active: 'legacy-unversioned',
                    // The legacy release stays bundled as the rollback target next to newer releases.
                    releases: expect.arrayContaining([
                        expect.objectContaining({ id: 'legacy-unversioned', count: 37528537, byteSize: 750570756 }),
                    ]),
                });
            }
            expect(db.prepare).not.toHaveBeenCalled();
            expect(bucket.get).not.toHaveBeenCalled();
            expect(BUNDLED_RELEASES['legacy-unversioned'].keys).toHaveLength(36649);
            expect(BUNDLED_RELEASES['legacy-unversioned'].crc).toHaveLength(36649);
        });

        it('reports an unbundled active pointer as unavailable', async () => {
            const response = await worker.fetch(makeRequest('/health'), { ACTIVE_RELEASE: 'not-bundled' });
            expect(response.status).toBe(503);
        });
    });

    describe('D1 read cost', () => {
        // D1 bills rows read; one count(*) on the zones table read 37.5M rows
        // and exhausted the free daily limit. Every query must read one row.
        it('no route counts a table or reads more than one row', async () => {
            const statements = [];
            for (const path of ['/zone/8a2a1072b59ffff', '/health', '/stats', '/download', '/unknown']) {
                const db = mockD1({ zone: 3, radiance: 0.1, sqm: 21, ok: 1, value: 1 });
                await worker.fetch(makeRequest(path), { DB: db, ZONE_BUCKET: mockR2(null, 0) });
                statements.push(...db.prepare.mock.calls.map((call) => call[0]));
            }
            expect(statements.length).toBeGreaterThan(0);
            for (const sql of statements) {
                expect(sql).not.toMatch(/count\s*\(/i);
                expect(sql).toMatch(/LIMIT 1$|WHERE h3 = \?$|WHERE key = 'records'$/);
            }
        });
    });

    describe('GET /download', () => {
        // The bundled legacy release carries the etag verified against its
        // manifest (plan 14-12), so the legacy download is pinned to it.
        const pinned = BUNDLED_RELEASES['legacy-unversioned'];

        it('streams the verified zones.db from R2, pinned by etag', async () => {
            const fileBody = new ReadableStream();
            const bucket = { get: vi.fn().mockResolvedValue({ body: fileBody, size: pinned.byteSize, etag: pinned.etag }) };
            const env = { DB: mockD1(null), ZONE_BUCKET: bucket };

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
            const env = { DB: mockD1(null), ZONE_BUCKET: mockR2(new ReadableStream(), 1048576) };

            const res = await worker.fetch(makeRequest('/download'), env);

            expect(res.status).toBe(503);
            expect((await res.json()).reason).toBe('release_mismatch');
        });

        it('returns 404 when zones.db not in R2', async () => {
            const env = { DB: mockD1(null), ZONE_BUCKET: mockR2(null, 0) };

            const res = await worker.fetch(makeRequest('/download'), env);
            const body = await res.json();

            expect(res.status).toBe(404);
            expect(body.reason).toBe('release_unavailable');
        });

        it('streams the unpinned object while the release has no verified etag', async () => {
            const unverified = createWorker({ [pinned.id]: { ...pinned, etag: null } });
            const env = { DB: mockD1(null), ZONE_BUCKET: mockR2(new ReadableStream(), 1048576) };

            const res = await unverified.fetch(makeRequest('/download'), env);

            expect(res.status).toBe(200);
            expect(res.headers.get('Content-Length')).toBe('1048576');
            expect(env.ZONE_BUCKET.get).toHaveBeenCalledExactlyOnceWith('zones.db');
        });

        it('returns 500 on R2 error', async () => {
            const env = { DB: mockD1(null), ZONE_BUCKET: mockR2Error('R2 unavailable') };

            const res = await worker.fetch(makeRequest('/download'), env);

            expect(res.status).toBe(500);
        });
    });

    describe('Unknown routes', () => {
        it('returns 404 for unknown paths', async () => {
            const env = { DB: mockD1(null), ZONE_BUCKET: mockR2(null, 0) };

            const res = await worker.fetch(makeRequest('/unknown'), env);
            const body = await res.json();

            expect(res.status).toBe(404);
            expect(body.error).toBe('Not Found');
        });
    });
});

describe('schema 2 tracer', () => {
    const read = file => readFileSync(new URL(`./test/fixtures/zr-test-1/${file}`, import.meta.url));
    const backing = bytes => bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength);
    const bytes = read('zones.bin');
    const index = read('index.bin');
    const crc = read('crc.bin');
    const metadata = JSON.parse(read('release.json'));
    const release = loadRelease(metadata, backing(index), backing(crc));
    const expected = JSON.parse(readFileSync(new URL('../test/fixtures/zone_release/v2_found.json', import.meta.url)));
    const schemaWorker = createWorker({ [release.id]: release });
    const lookup = (bucket, id = release.id, hex = expected.h3) =>
        schemaWorker.fetch(makeRequest(`/zone/${hex}?schema=2&release=${id}`), { ZONE_BUCKET: bucket });

    function rangeBucket(data = bytes, etag = release.etag) {
        return {
            get: vi.fn(async (_, { range, onlyIf }) => onlyIf.etagMatches === etag ? {
                body: true,
                size: data.length,
                etag,
                arrayBuffer: async () => backing(data.subarray(range.offset, range.offset + range.length)),
            } : null),
        };
    }

    it('returns the shared response with one matched ranged read', async () => {
        const bucket = rangeBucket();
        const response = await lookup(bucket);
        expect(response.status).toBe(200);
        expect(await response.json()).toEqual(expected);
        expect(bucket.get).toHaveBeenCalledExactlyOnceWith(release.key, {
            range: { offset: 16 + 1024 * 20, length: 1024 * 20 },
            onlyIf: { etagMatches: release.etag },
        });
    });

    it('distinguishes outside coverage, sparse darkness, and malformed cells', async () => {
        const bucket = rangeBucket();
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
        const bucket = rangeBucket();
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
            [rangeBucket(), 'other', 409, 'release_unavailable'],
            [rangeBucket(bytes, 'wrong'), release.id, 503, 'release_mismatch'],
            [rangeBucket(damaged), release.id, 503, 'release_corrupt'],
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

    it('serves the same legacy response through the D1 and R2 backends', async () => {
        const h3 = expected.h3;
        const data = Buffer.alloc(16 + 20);
        data.write('ASTR');
        data[4] = 1;
        data.writeBigUInt64LE(1n, 8);
        data.writeBigUInt64LE(BigInt(`0x${h3}`), 16);
        data[24] = 5;
        data.writeFloatLE(3.25, 25);
        data.writeFloatLE(19.375, 29);
        const checksum = Buffer.alloc(4);
        checksum.writeUInt32LE(crc32(data.subarray(16)));
        const v1 = loadRelease({
            ...metadata, id: 'legacy-unversioned', version: 1, count: 1, byteSize: data.length,
            modelVersion: 'astr-zone-legacy-thresholds-2',
        }, backing(data.subarray(16, 24)), backing(checksum));
        const v1Worker = createWorker({ [v1.id]: v1 });
        const bucket = rangeBucket(data);
        const r2 = await v1Worker.fetch(makeRequest(`/zone/${h3}`), { LEGACY_BACKEND: 'r2', ZONE_BUCKET: bucket });
        const d1 = await v1Worker.fetch(makeRequest(`/zone/${h3}`), {
            DB: mockD1({ zone: 5, radiance: 3.25, sqm: 19.375 }),
        });
        expect(r2.status).toBe(200);
        expect(await r2.text()).toBe(await d1.text());
    });

    it('returns a typed error before reading an unverified or unbundled active release', async () => {
        const unverified = createWorker({ [release.id]: { ...release, etag: null } });
        const bucket = rangeBucket();
        for (const [id, reason] of [[release.id, 'release_unverified'], ['missing', 'release_unavailable']]) {
            for (const suffix of ['?schema=2', '']) {
                const response = await unverified.fetch(makeRequest(`/zone/${expected.h3}${suffix}`), {
                    ZONE_BUCKET: bucket, ACTIVE_RELEASE: id, LEGACY_BACKEND: 'r2',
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

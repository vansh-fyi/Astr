import { describe, it, expect, vi, beforeEach } from 'vitest';

// Import the worker module
import worker from './worker.js';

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

    describe('GET /health', () => {
        it('returns ok when the zones table has a row', async () => {
            const db = mockD1({ ok: 1 });
            const env = { DB: db, ZONE_BUCKET: mockR2(null, 0) };

            const res = await worker.fetch(makeRequest('/health'), env);
            const body = await res.json();

            expect(res.status).toBe(200);
            expect(body.status).toBe('ok');
            expect(db.prepare).toHaveBeenCalledWith(expect.stringMatching(/LIMIT 1$/));
        });

        it('returns 503 when the zones table is empty', async () => {
            const env = { DB: mockD1(null), ZONE_BUCKET: mockR2(null, 0) };

            const res = await worker.fetch(makeRequest('/health'), env);
            const body = await res.json();

            expect(res.status).toBe(503);
            expect(body.message).toContain('empty');
        });

        it('returns 503 on D1 error', async () => {
            const env = { DB: mockD1Error('connection lost'), ZONE_BUCKET: mockR2(null, 0) };

            const res = await worker.fetch(makeRequest('/health'), env);
            const body = await res.json();

            expect(res.status).toBe(503);
            expect(body.status).toBe('error');
        });
    });

    describe('GET /stats', () => {
        it('returns the record count stored at import time', async () => {
            const db = mockD1({ value: 37528537 });
            const env = { DB: db, ZONE_BUCKET: mockR2(null, 0) };

            const res = await worker.fetch(makeRequest('/stats'), env);
            const body = await res.json();

            expect(res.status).toBe(200);
            expect(body.records).toBe(37528537);
            expect(body.backend).toBe('d1');
            expect(db.prepare).toHaveBeenCalledWith(expect.stringContaining('FROM meta'));
        });

        it('reports a missing count instead of counting the table', async () => {
            const env = { DB: mockD1Error('D1_ERROR: no such table: meta'), ZONE_BUCKET: mockR2(null, 0) };

            const res = await worker.fetch(makeRequest('/stats'), env);
            const body = await res.json();

            expect(res.status).toBe(200);
            expect(body.records).toBeNull();
            expect(body.reason).toBe('not_recorded');
        });

        it('returns 500 on other D1 errors', async () => {
            const env = { DB: mockD1Error('timeout'), ZONE_BUCKET: mockR2(null, 0) };

            const res = await worker.fetch(makeRequest('/stats'), env);

            expect(res.status).toBe(500);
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
        it('streams zones.db from R2', async () => {
            const fileBody = new ReadableStream();
            const env = { DB: mockD1(null), ZONE_BUCKET: mockR2(fileBody, 1048576) };

            const res = await worker.fetch(makeRequest('/download'), env);

            expect(res.status).toBe(200);
            expect(res.headers.get('Content-Type')).toBe('application/octet-stream');
            expect(res.headers.get('Content-Length')).toBe('1048576');
            expect(res.headers.get('Content-Disposition')).toContain('zones.db');
        });

        it('returns 404 when zones.db not in R2', async () => {
            const env = { DB: mockD1(null), ZONE_BUCKET: mockR2(null, 0) };

            const res = await worker.fetch(makeRequest('/download'), env);
            const body = await res.json();

            expect(res.status).toBe(404);
            expect(body.error).toContain('not found');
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

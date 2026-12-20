#!/usr/bin/env node
// Holds the observing-family web port and its public vectors to their rules.
//   node scripts/check-observing-families.mjs
// Parity with the app, the committed copy, the fixture allowlist, no provider payload or contact field, and no request
// from the browser code. Node loads the port directly by stripping its types.
import { createHash } from "node:crypto";
import { existsSync, readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { assertObservingVectors, observe } from "../src/lib/astr-observing-family.ts";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..");
const REPO = join(ROOT, "..");
const VECTORS = "docs/data/observing-family-vectors.json";
const COPY = join(ROOT, "content/source", VECTORS);
const BROWSER_FILES = ["src/lib/astr-observing-family.ts", "src/components/app/observing-family-example.tsx"];
/** The only repository files a case may take public inputs from. */
const FIXTURES = ["test/fixtures/ephemeris/fixed_sky_sofa_reference.json"];

function fail(message) {
  console.error(`FAIL: ${message}`);
  process.exit(1);
}
const ok = (message) => console.log(`ok   ${message}`);
const assert = (condition, message) => condition || fail(message);

assert(existsSync(COPY), `${VECTORS} is not copied into content/source (run npm run sync)`);
const original = join(REPO, VECTORS);
const text = readFileSync(existsSync(original) ? original : COPY, "utf8");
assert(text === readFileSync(COPY, "utf8"), `content/source/${VECTORS} differs from the repository (run npm run sync)`);
const vectors = JSON.parse(text);

try {
  assertObservingVectors(vectors);
} catch (error) {
  fail(error.message);
}
ok(`parity: ${vectors.cases.length} cases show what the app shows, ${vectors.cases.filter((c) => c.computed).length} of them computed by the port`);

// The check must be able to fail: a moved result and a changed word are both refused.
for (const [what, break_] of [
  ["a moved altitude", (c) => (c.computed.altitudeDegrees += 1e-3)],
  ["a changed reading", (c) => (c.reading.note = "Changed")],
]) {
  const broken = structuredClone(vectors);
  break_(broken.cases.find((c) => c.computed));
  let refused = false;
  try {
    assertObservingVectors(broken);
  } catch {
    refused = true;
  }
  assert(refused, `the parity check accepted ${what}`);
}
ok("parity check refuses a moved altitude and a changed reading");

const unsupported = vectors.cases.filter((c) => c.reading.values.some((v) => v.value === null));
assert(unsupported.length > 0, "no case shows an unavailable value");
for (const c of vectors.cases) {
  assert(c.name && c.identifier, `${c.key}: a case keeps its name and identifier`);
  if (c.reading.values.some((v) => v.value === null)) assert(c.reading.note, `${c.key}: an unavailable value needs its reason`);
  assert(observe(c).reading.values.length === c.reading.values.length, `${c.key}: cell count differs`);
}
ok(`every case keeps its identity; ${unsupported.length} unavailable with one reason each`);

const listed = new Map(vectors.fixtures.map((f) => [f.id, f]));
for (const fixture of vectors.fixtures) {
  assert(FIXTURES.includes(fixture.path), `${fixture.path} is not an allowed public fixture`);
  assert(fixture.rights, `${fixture.id}: no rights statement`);
  const path = join(REPO, fixture.path);
  if (existsSync(path))
    assert(createHash("sha256").update(readFileSync(path)).digest("hex") === fixture.sha256, `${fixture.path} changed since the vectors were written`);
}
for (const c of vectors.cases) assert(listed.has(c.fixture), `${c.key}: fixture ${c.fixture} is not listed`);
const forbidden = /"(payload|payloadSha256|contact|userAgent|email|signature)"|https?:\/\/|[\w.+-]+@[\w-]+\.[a-z]{2,}/i;
assert(!forbidden.test(text), `${VECTORS} holds a payload, contact or address field: ${forbidden.exec(text)?.[0]}`);
ok(`public inputs: ${listed.size} allowlisted fixtures with provenance; no payload, contact or address`);

for (const file of BROWSER_FILES) {
  const code = readFileSync(join(ROOT, file), "utf8");
  const hit = /\bfetch\s*\(|XMLHttpRequest|WebSocket|sendBeacon|EventSource|ssd-api|celestrak\.org|jpl\.nasa\.gov/i.exec(code);
  assert(!hit, `${file} can reach a network: ${hit?.[0]}`);
}
ok("the browser code makes no request and names no provider host");

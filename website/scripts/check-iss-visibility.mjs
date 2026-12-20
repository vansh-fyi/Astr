#!/usr/bin/env node
// Holds the ISS visibility web port to the shared cases.
//   node scripts/check-iss-visibility.mjs
// Parity with the independent reference, the committed copy, a check that can fail, no request from the browser code.
// Node loads the port directly by stripping its types.
import { existsSync, readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { assertIssVectors, evaluateCase } from "../src/lib/astr-iss-visibility.ts";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..");
const VECTORS = "test/fixtures/ephemeris/iss_visibility.json";
const COPY = join(ROOT, "content/source", VECTORS);
const BROWSER_FILES = ["src/lib/astr-iss-visibility.ts", "src/components/app/iss-visibility-example.tsx"];

function fail(message) {
  console.error(`FAIL: ${message}`);
  process.exit(1);
}
const ok = (message) => console.log(`ok   ${message}`);
const assert = (condition, message) => condition || fail(message);

assert(existsSync(COPY), `${VECTORS} is not copied into content/source (run npm run sync)`);
const original = join(ROOT, "..", VECTORS);
const text = readFileSync(existsSync(original) ? original : COPY, "utf8");
assert(text === readFileSync(COPY, "utf8"), `content/source/${VECTORS} differs from the repository (run npm run sync)`);
const vectors = JSON.parse(text);

try {
  assertIssVectors(vectors);
} catch (error) {
  fail(error.message);
}
const counts = {};
for (const c of vectors.cases) counts[evaluateCase(c).visibility.class] = (counts[evaluateCase(c).visibility.class] ?? 0) + 1;
ok(`parity: ${vectors.cases.length} cases classify and read as the reference does (${Object.entries(counts).map(([k, v]) => `${v} ${k}`).join(", ")})`);

// The check must be able to fail: a moved time, a moved rule and a changed word are each refused.
for (const [what, break_] of [
  ["a moved viewing time", (v) => (v.cases.find((c) => c.expected.intervals.length).expected.intervals[0].peakUtc = "2000-01-01T00:00:00.000Z")],
  ["a moved darkness rule", (v) => (v.policy.darkSunAltitudeDegrees = -12)],
  ["a changed readout", (v) => (v.cases[0].reading.note = "Changed")],
]) {
  const broken = structuredClone(vectors);
  break_(broken);
  let refused = false;
  try {
    assertIssVectors(broken);
  } catch {
    refused = true;
  }
  assert(refused, `the parity check accepted ${what}`);
}
ok("parity check refuses a moved viewing time, a moved darkness rule and a changed readout");

for (const file of BROWSER_FILES) {
  const code = readFileSync(join(ROOT, file), "utf8");
  assert(!/\bfetch\s*\(|XMLHttpRequest|WebSocket|sendBeacon|https?:\/\//.test(code), `${file} makes or names a request`);
}
ok("the browser code asks nobody for anything");

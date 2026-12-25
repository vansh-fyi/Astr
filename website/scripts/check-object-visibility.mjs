#!/usr/bin/env node
// Holds the Objects visibility web port and its public vectors to their rules.
//   node scripts/check-object-visibility.mjs
// Parity with the Dart code and the Python reference, the committed copy, a check that can fail, the hand-written
// intent of each case, the numbers the science page states, no payload or address in the vectors and no request from
// the browser code. Node loads the port directly by stripping its types.
import { existsSync, readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { MINUTE, assertVisibilityVectors } from "../src/lib/astr-object-visibility.ts";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..");
const REPO = join(ROOT, "..");
const VECTORS = "docs/data/object-visibility-vectors.json";
const COPY = join(ROOT, "content/source", VECTORS);
const BROWSER_FILES = ["src/lib/astr-object-visibility.ts"];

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
  assertVisibilityVectors(vectors);
} catch (error) {
  fail(error.message);
}
const counts = {};
let references = 0;
for (const c of vectors.cases)
  for (const r of c.references) {
    counts[r.expected.status] = (counts[r.expected.status] ?? 0) + 1;
    references++;
  }
ok(`parity: ${vectors.cases.length} cases, ${references} reference instants rate as the app does (${Object.entries(counts).map(([k, v]) => `${v} ${k}`).join(", ")})`);

// The check must be able to fail: a moved window, a moved tier, a moved rule and a moved interval are each refused.
for (const [what, break_] of [
  ["a moved window", (v) => (v.cases.find((c) => c.references.some((r) => r.expected.window)).references.find((r) => r.expected.window).expected.window.endMs += 1)],
  ["a moved tier", (v) => (v.cases.find((c) => c.references.some((r) => r.expected.tier === "good")).references.find((r) => r.expected.tier === "good").expected.tier = "excellent")],
  ["a moved cloud limit", (v) => (v.policy.usable.cloudAtMost = 0.71)],
  ["a moved interval", (v) => (v.cases.find((c) => c.intervals.clear?.usable.length).intervals.clear.usable[0][0] += 1)],
  ["a moved reason", (v) => (v.cases.find((c) => c.references.some((r) => r.expected.cause === "staleOrbit")).references[0].expected.cause = "unsupportedPosition")],
]) {
  const broken = structuredClone(vectors);
  break_(broken);
  let refused = false;
  try {
    assertVisibilityVectors(broken);
  } catch {
    refused = true;
  }
  assert(refused, `the parity check accepted ${what}`);
}
ok("parity check refuses a moved window, tier, cloud limit, interval and reason");

// The hand-written intent of each case holds: it was predicted before the reference computed it.
let intents = 0;
for (const c of vectors.cases)
  for (const r of c.references) {
    for (const [key, wanted] of Object.entries(r.want)) {
      assert(JSON.stringify(r.expected[key]) === JSON.stringify(wanted), `${c.key} at ${r.at}: ${key} is ${JSON.stringify(r.expected[key])}, the intent was ${JSON.stringify(wanted)}`);
      intents++;
    }
  }
ok(`intent: ${intents} hand-written expectations hold`);

// Every status, tier and cause is exercised, and a case that carries its own reason keeps it.
const seen = { status: new Set(), tier: new Set(), cause: new Set() };
for (const c of vectors.cases)
  for (const { expected: e } of c.references) {
    seen.status.add(e.status);
    if (e.tier) seen.tier.add(e.tier);
    if (e.cause) seen.cause.add(e.cause);
  }
assert(seen.status.size === 5, `statuses covered: ${[...seen.status]}`);
assert(seen.tier.size === 5, `tiers covered: ${[...seen.tier]}`);
assert(seen.cause.size === 9, `causes covered: ${[...seen.cause]}`);
for (const c of vectors.cases) assert(c.note && c.label, `${c.key}: a case keeps its label and its note`);
ok(`coverage: ${seen.status.size} statuses, ${seen.tier.size} tiers, ${seen.cause.size} causes, every case labelled and explained`);

// The worked numbers the science page states are the ones these cases measure.
const page = readFileSync(join(ROOT, "content/planets-sky.mdx"), "utf8");
const first = (key) => vectors.cases.find((c) => c.key === key).references[0].expected;
const fmt = (ms) => `${(ms / MINUTE).toFixed(1)} minutes`;
const stated = [
  ["strong-82-5", "strongMs"],
  ["strong-37-5", "strongMs"],
  ["usable-37-5", "usableMs"],
  ["transition-interpolated", "usableMs"],
];
for (const [key, field] of stated) {
  const words = fmt(first(key)[field]);
  assert(page.includes(words), `planets-sky.mdx does not state ${words} (${key} ${field})`);
}
for (const [key, field] of [["strong-60-exact", "strongMs"], ["usable-60-exact", "usableMs"], ["strong-30-exact", "strongMs"], ["usable-30-exact", "usableMs"]]) {
  assert(page.includes(`${(first(key)[field] / MINUTE).toFixed(0)} minutes`), `planets-sky.mdx does not state the ${key} boundary`);
}
ok(`the page states ${stated.length + 4} worked numbers the cases measure`);

const forbidden = /"(payload|payloadSha256|contact|userAgent|email|signature)"|https?:\/\/|[\w.+-]+@[\w-]+\.[a-z]{2,}/i;
assert(!forbidden.test(text), `${VECTORS} holds a payload, contact or address field: ${forbidden.exec(text)?.[0]}`);
assert(vectors.cases.every((c) => !c.sky || c.sky.hours.every((h) => typeof h.dark === "boolean")), "a sky hour lost its dark flag");
ok("public inputs: made-up values only; no payload, contact or address");

for (const file of BROWSER_FILES) {
  const code = readFileSync(join(ROOT, file), "utf8");
  const hit = /\bfetch\s*\(|XMLHttpRequest|WebSocket|sendBeacon|EventSource|ssd-api|celestrak\.org|jpl\.nasa\.gov|open-meteo/i.exec(code);
  assert(!hit, `${file} can reach a network: ${hit?.[0]}`);
}
ok("the browser code makes no request and names no provider host");

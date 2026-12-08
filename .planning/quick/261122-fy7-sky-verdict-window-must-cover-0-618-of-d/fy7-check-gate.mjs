#!/usr/bin/env node
// Gate for quick task 261122-fy7 (reused by plan B).
// Runs website/scripts/check-docs.mjs from the repository root and passes in two cases only:
//   A: it exits 0.
//   B: the page structure check printed its ok line and the only failure is the source-copy drift,
//      whose file list is a subset of the known owner-experiment files below.
// Everything else prints why and exits 1.
import { spawnSync } from "node:child_process";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", "..", "..");
// The five drifted copies recorded at planning time, plus hourly_forecast_list.dart, which the owner
// modified afterwards (listed in the execution constraints as owner work in progress).
const KNOWN = [
  "lib/features/context/presentation/widgets/location_sheet.dart",
  "lib/features/dashboard/presentation/home_screen.dart",
  "lib/features/dashboard/presentation/providers/visibility_provider.dart",
  "lib/features/dashboard/presentation/widgets/atmospherics_sheet.dart",
  "lib/features/dashboard/presentation/widgets/conditions_graph.dart",
  "lib/features/dashboard/presentation/widgets/hourly_forecast_list.dart",
];

const r = spawnSync("node", ["website/scripts/check-docs.mjs"], { cwd: ROOT, encoding: "utf8", maxBuffer: 64 * 1024 * 1024 });
const out = `${r.stdout || ""}\n${r.stderr || ""}`;
if (r.status === 0) {
  console.log("gate: check-docs passes (case A)");
  process.exit(0);
}
const lines = out.split("\n");
const fails = lines.filter((l) => l.startsWith("FAIL:"));
const pageOk = lines.some((l) => l.startsWith("ok   content/*.mdx"));
if (!pageOk) {
  console.error("gate: FAILED, the page structure check (content/*.mdx) did not pass");
  console.error(fails.join("\n") || out.slice(-2000));
  process.exit(1);
}
const prefix = "FAIL: content/source differs from the repository:";
if (fails.length !== 1 || !fails[0].startsWith(prefix)) {
  console.error("gate: FAILED, unexpected failure");
  console.error(fails.join("\n") || out.slice(-2000));
  process.exit(1);
}
const list = fails[0]
  .slice(prefix.length)
  .replace(/Run npm run sync\.\s*$/, "")
  .split(",")
  .map((s) => s.trim().replace(/\.$/, ""))
  .filter(Boolean)
  .sort();
const unexpected = list.filter((f) => !KNOWN.includes(f));
if (unexpected.length) {
  console.error(`gate: FAILED, unexpected drifted source copies: ${unexpected.join(", ")}`);
  process.exit(1);
}
console.log(`gate: baseline failure unchanged (case B), ${list.length} drifted owner copies: ${list.join(", ")}`);
process.exit(0);

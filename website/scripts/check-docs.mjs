#!/usr/bin/env node
// Verification for the Astr colour-system docs app.
//   node scripts/check-docs.mjs               static checks
//   node scripts/check-docs.mjs --http prod   serve `next start` (needs a build) and check HTTP
//   node scripts/check-docs.mjs --http dev    serve `next dev` and check HTTP
import { execFileSync, spawn, spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import { existsSync, readFileSync, readdirSync, statSync } from "node:fs";
import { dirname, join, relative } from "node:path";
import { fileURLToPath } from "node:url";
import { verify as verifySource } from "./sync-source.mjs";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..");
const GLOBALS = join(ROOT, "src/app/globals.css");
const SCALE = join(ROOT, "src/app/scale.css");
const EXPECTED_SHA =
  "3e3d60003ee84a7bface6a8ff088f03c592c141c875c80eb0b8cd79e2231ae1c";
const PAGES = ["/", "/colour-stops", "/opacity-ladder", "/gradients", "/spacing", "/typography", "/layout", "/time", "/components", "/components/icon-tile", "/components/button", "/components/toggle", "/components/text-field", "/components/nav-bar", "/components/night-calendar", "/components/cloud-bar", "/components/sky-hero", "/components/visibility-card", "/components/moon-card", "/components/conditions-card", "/components/highlights", "/components/sky-state", "/components/conditions-graph", "/components/cloud-cover-graph", "/components/object-graph", "/sky-science", "/zone-scale", "/light-pollution", "/sky-brightness", "/sky-states", "/weather-clouds", "/aurora-chance", "/planets-sky", "/graphs", "/offline", "/catalogue-paths", "/components/theme", "/components/pressable", "/components/focus-and-hit-targets", "/components/spinner", "/components/pill", "/components/rating-bars", "/components/screen", "/components/startup", "/components/list-row", "/components/choice-group", "/components/readout", "/components/status", "/components/toast", "/components/sheet", "/components/dialog", "/components/graph-primitives", "/components/graph-legend", "/components/graph-chrome", "/components/hourly-forecast", "/components/search-group", "/components/scope-line", "/components/guidance-card", "/components/event-row", "/components/event-list", "/components/forecast-day-row", "/components/sky-map", "/components/sky-map-header", "/components/sky-path-panel", "/components/sky-compass", "/privacy", "/terms", "/accreditation"];
const LABELS = ["Introduction", "Colour stops", "Opacity ladder", "Gradients", "Spacing", "Typography", "Layout and size", "Time", "Overview", "Icon tile", "Button", "Toggle", "Text field", "Nav bar", "Night calendar", "Cloud bar", "Sky hero", "Visibility card", "Moon card", "Conditions card", "Highlights feed", "Sky state background", "Conditions graph", "Cloud cover graph", "Object visibility graph", "Overview", "Zone scale", "Light pollution data", "Moonlight and sky brightness", "Sky states", "Weather and clouds", "Aurora chance", "Planets and the sky", "Graphs", "Offline and sync", "Catalogue lookup", "Theme", "Pressable", "Focus and hit targets", "Spinner", "Pill", "Rating bars", "Screen", "Startup", "List row", "Choice group", "Readout", "Status", "Toast", "Sheet", "Dialog", "Graph primitives", "Graph legend", "Graph chrome", "Hourly forecast", "Search group", "Scope line", "Guidance card", "Event row", "Event list", "Forecast day row", "Sky Map", "Sky Map header", "Sky path panel", "Sky compass", "Privacy Policy", "Terms of Service", "Accreditation"];
const PHI = (1 + Math.sqrt(5)) / 2;

function fail(message) {
  console.error(`FAIL: ${message}`);
  process.exit(1);
}
function ok(message) {
  console.log(`ok   ${message}`);
}
function assert(cond, message) {
  if (!cond) fail(message);
}
const count = (haystack, needle) => haystack.split(needle).length - 1;
const squash = (s) => s.replace(/\\,/g, "").replace(/\s+/g, "");

function walk(dir, skip = new Set(["node_modules", ".next"])) {
  const out = [];
  for (const name of readdirSync(dir)) {
    if (skip.has(name)) continue;
    const full = join(dir, name);
    if (statSync(full).isDirectory()) out.push(...walk(full, skip));
    else out.push(full);
  }
  return out;
}

// ----------------------------------------------------------------- scale ----
const remPx = (v) => {
  const m = /^calc\(var\(--u\) \* (-?[\d.]+)\)$/.exec(v);
  return parseFloat(m ? m[1] : v) * 16;
};
const near = (a, b, eps) => Math.abs(a - b) <= eps;

function scaleChecks() {
  const raw = readFileSync(SCALE, "utf8");
  const text = raw.replace(/\/\*[\s\S]*?\*\//g, "");
  assert(!/--color-|--mag-|#[0-9a-f]{3,8}\b|rgba?\(|hsla?\(/i.test(text), "scale.css must not define or use a colour");
  const tok = new Map();
  for (const m of text.matchAll(/^\s*(--[\w-]+)\s*:\s*([^;]+);/gm)) tok.set(m[1], m[2].trim());

  const fib = [1, 1];
  while (fib.length < 20) fib.push(fib.at(-1) + fib.at(-2));
  const isFib = (n) => fib.includes(n);
  const px = (name) => {
    assert(tok.has(name), `scale.css lacks ${name}`);
    return remPx(tok.get(name));
  };
  const group = (prefix) => [...tok.keys()].filter((k) => k.startsWith(prefix) && /^\d+$/.test(k.slice(prefix.length)));
  for (const prefix of ["--spacing-f", "--radius-f", "--container-f", "--breakpoint-f"]) {
    const keys = group(prefix);
    assert(keys.length > 0, `scale.css has no ${prefix}* tokens`);
    for (const k of keys) {
      const n = Number(k.slice(prefix.length));
      assert(isFib(n), `${k} is not a Fibonacci number`);
      assert(px(k) === n, `${k} is ${tok.get(k)}, expected ${n}px`);
    }
  }
  assert(group("--spacing-f").length === 11, "expected 11 spacing steps");
  assert(near(Number(tok.get("--phi")), PHI, 0.0005), "--phi is not the golden ratio");
  assert(near(Number(tok.get("--phi-inverse")), 1 / PHI, 0.0005), "--phi-inverse is wrong");
  assert(near(Number(tok.get("--phi-inverse-squared")), 1 / PHI ** 2, 0.0005), "--phi-inverse-squared is wrong");
  assert(near(1.618, PHI, 0.0005) && tok.get("--aspect-golden") === "1.618 / 1", "--aspect-golden is not phi to 1");
  for (let n = -2; n <= 6; n++) {
    const k = `--text-s${n}`;
    const size = Math.round(16 * PHI ** (n / 2));
    assert(px(k) === size, `${k} is ${tok.get(k)}, expected ${size}px`);
    const lh = 1 + PHI ** -(1 + n / 2);
    assert(near(Number(tok.get(`${k}--line-height`)), lh, 0.0005), `${k}--line-height drifted from ${lh.toFixed(3)}`);
    const tr = -(PHI ** (n / 2) - 1) / 89;
    assert(near(parseFloat(tok.get(`${k}--letter-spacing`)), tr, 0.00005), `${k}--letter-spacing drifted from ${tr.toFixed(4)}`);
  }
  assert(tok.get("--u") === "1rem", "--u must be 1rem, the 16 px unit on every screen");
  assert(tok.get("--measure") === "76ch", "--measure must be 76ch");
  for (const k of [...tok.keys()].filter((k) => /^--(spacing|text|radius|container)-/.test(k) && !k.includes("--line-height") && !k.includes("--letter-spacing") && k !== "--radius-full"))
    assert(/^calc\(var\(--u\) \* [\d.]+\)$/.test(tok.get(k)), `${k} must be a multiple of --u`);

  // The shell shares its panes by Fibonacci proportions and is the size container.
  const css = readFileSync(join(ROOT, "src/components/docs/docs.css"), "utf8");
  assert(/container-type:\s*inline-size/.test(css), "docs.css: .docs-root must be a size container");
  assert(css.includes("minmax(0, 144fr) minmax(0, 843fr)"), "docs.css: workspace must split 144 : 843 (sidebar : article + outline)");
  assert(css.includes("minmax(0, 610fr) minmax(0, 233fr)"), "docs.css: page must split 610 : 233 (article : outline)");
  assert(144 + 610 + 233 === 987 && 610 + 233 === 843, "pane proportions are not 144 / 610 / 233");
  assert(!/max-width:\s*var\(--(breakpoint|container)-f1597\)/.test(css), "docs.css: the layout must not be capped in pixels");
  const mobileCss = readFileSync(join(ROOT, "src/components/docs/docs-mobile.css"), "utf8");
  assert(/\.docs-header,[\s\S]*?\{\s*display:\s*none;/.test(mobileCss), "docs-mobile.css: the phone header must be hidden by default");
  assert(/@container \(max-width: 986px\)\s*\{\s*\.docs-header \{\s*display:\s*flex;/.test(mobileCss), "docs-mobile.css: the phone header must show only below the 987 container");
  // 233 + 377 = 610 keeps the panes golden.
  assert(px("--container-f233") + px("--container-f377") === px("--container-f610"), "panes are not consecutive Fibonacci widths");

  // Dart mirrors must agree with the stylesheet value for value.
  const dart = (f) => readFileSync(join(ROOT, "content/flutter", f), "utf8");
  const consts = (src, cls) => {
    const body = new RegExp(`abstract final class ${cls} \\{([\\s\\S]*?)\\n\\}`).exec(src)?.[1] ?? "";
    return new Map([...body.matchAll(/static const double (\w+) = (-?[\d.]+);/g)].map((m) => [m[1], Number(m[2])]));
  };
  const sp = dart("astr_spacing.dart");
  const space = consts(sp, "AstrSpace");
  for (const k of group("--spacing-f")) assert(space.get(k.slice(10)) === px(k), `AstrSpace.${k.slice(10)} drifted from ${k}`);
  const rad = consts(sp, "AstrRadius");
  for (const k of group("--radius-f")) assert(rad.get(k.slice(9)) === px(k), `AstrRadius.${k.slice(9)} drifted from ${k}`);
  const ty = dart("astr_type.dart");
  const tcs = consts(ty, "AstrType");
  const list = (name) => (new RegExp(`${name} = <double>\\[([^\\]]*)\\]`).exec(ty)?.[1] ?? "").split(",").map((v) => v.replace(/\/\/.*/g, "").trim()).filter(Boolean).map(Number);
  const leadList = list("leading");
  const trackList = list("tracking");
  assert(leadList.length === 9 && trackList.length === 9, "astr_type.dart needs nine leading and tracking values");
  for (let n = -2; n <= 6; n++) {
    const k = `--text-s${n}`;
    const name = n < 0 ? `sNeg${-n}` : `s${n}`;
    assert(tcs.get(name) === px(k), `AstrType.${name} drifted from ${k}`);
    assert(leadList[n + 2] === Number(tok.get(`${k}--line-height`)), `AstrType.leading[${n + 2}] drifted from ${k}--line-height`);
    assert(trackList[n + 2] === parseFloat(tok.get(`${k}--letter-spacing`)), `AstrType.tracking[${n + 2}] drifted from ${k}--letter-spacing`);
  }
  const lay = consts(dart("astr_layout.dart"), "AstrLayout");
  for (const [name, token] of [["w233", "--container-f233"], ["w377", "--container-f377"], ["w610", "--container-f610"], ["w987", "--container-f987"], ["bp377", "--breakpoint-f377"], ["bp610", "--breakpoint-f610"], ["bp987", "--breakpoint-f987"], ["bp1597", "--breakpoint-f1597"]])
    assert(lay.get(name) === px(token), `AstrLayout.${name} drifted from ${token}`);
  assert(lay.get("major") === Number(tok.get("--phi-inverse")) && lay.get("minor") === Number(tok.get("--phi-inverse-squared")) && lay.get("goldenAspect") === 1.618, "AstrLayout golden constants drifted");
  const size = consts(dart("astr_layout.dart"), "AstrSize");
  for (const [name, v] of size) assert(isFib(v), `AstrSize.${name} = ${v} is not a Fibonacci number`);

  // The shell stylesheet may not carry raw pixel sizes: everything is on the scale.
  const shell = readFileSync(join(ROOT, "src/components/docs/docs.css"), "utf8").replace(/\/\*[\s\S]*?\*\//g, "");
  const rawPx = shell
    .split("\n")
    .filter((l) => !/^\s*@(media|container)/.test(l) && /(?<![\w.-])-?\d*\.?\d+px\b/.test(l));
  assert(rawPx.length === 0, `docs.css has raw pixel sizes (use the scale tokens):\n${rawPx.join("\n")}`);
  ok("docs.css: no raw pixel sizes outside media and container queries");
  // The app components must be made of tokens only: no hex, rgb(), hsl() or pixel numbers in their stylesheet,
  // and no hex or rgba() in their code. Colour comes from stops at --mag steps, sizes from the Fibonacci tokens.
  const appCss = readFileSync(join(ROOT, "src/components/app/app-ui.css"), "utf8").replace(/\/\*[\s\S]*?\*\//g, "");
  const cssHits = appCss.split("\n").filter((l) => /#[0-9a-f]{3,8}\b|\brgba?\(|\bhsla?\(|\d\.?\d*px\b/i.test(l.replace(/@media[^{]*|@container[^{]*/g, "")));
  assert(cssHits.length === 0, `app-ui.css has raw colour or pixel values (use stops, --mag-* and the scale tokens):\n    ${cssHits.join("\n    ")}`);
  for (const f of readdirSync(join(ROOT, "src/components/app")).filter((n) => n.endsWith(".tsx"))) {
    const code = readFileSync(join(ROOT, "src/components/app", f), "utf8").split("\n");
    const hits = code.filter((l) => !l.trimStart().startsWith("//") && !l.trimStart().startsWith("*") && /["'`]#[0-9a-f]{3,8}["'`]|rgba?\(/i.test(l));
    assert(hits.length === 0, `${f} has raw colours (use stop() from tokens.ts):\n    ${hits.join("\n    ")}`);
  }
  const tokensTs = readFileSync(join(ROOT, "src/components/app/tokens.ts"), "utf8");
  const stylesCss = readFileSync(join(ROOT, "src/app/styles.css"), "utf8");
  const usedStops = new Set([...tokensTs.matchAll(/"((?:space-grey|deep-space|aurora-green|aurora-pink|sodium-airglow|oxygen-airglow)-\d+)"/g)].map((m) => m[1]));
  for (const stopName of usedStops) assert(stylesCss.includes(`var(--color-${stopName})`), `styles.css must keep --color-${stopName} alive (tokens.ts uses it at run time)`);
  ok("app components: tokens only, no raw hex, rgb() or pixel values");
  // The documentation interface is made of the documented components: its controls carry the button and tile
  // classes, its cards share the card material, and the first-pass chart components are gone.
  const docsCss = readFileSync(join(ROOT, "src/components/docs/docs.css"), "utf8");
  for (const dead of [".docs-chip-button", ".docs-copy {", ".docs-tab {", ".docs-search-trigger {\n    display", ".docs-dialog-close {\n    padding"])
    assert(!docsCss.includes(dead), `docs.css still styles ${dead.trim()} itself: use the app-button classes`);
  assert(docsCss.includes("--docs-glass-block: var(--sheen), var(--fill)"), "docs.css cards must use the card material (--sheen over --fill)");
  assert(!/\.viz-(?!flow)/.test(docsCss), "docs.css has rules for the removed first-pass chart components");
  for (const [file, needles] of [["src/components/docs/code-block.tsx", ["app-button"]], ["src/components/docs/code-tabs-client.tsx", ["app-button"]], ["src/components/docs/docs-shell.tsx", ["app-tile", "app-field", "app-sheet"]]])
    for (const needle of needles) assert(readFileSync(join(ROOT, file), "utf8").includes(needle), `${file} must use the ${needle} component classes`);
  // A text field's clear is the Text field's documented clear button (AppTextFieldClear), never a one-off: no class
  // ending in -clear in the shell's stylesheets or in a className of the shell.
  for (const file of ["src/components/docs/docs.css", "src/components/docs/docs-mobile.css"]) {
    const css = readFileSync(join(ROOT, file), "utf8").replace(/\/\*[\s\S]*?\*\//g, "");
    const own = [...css.matchAll(/\.([A-Za-z][\w-]*-clear)(?![\w-])/g)].map((m) => m[1]);
    assert(own.length === 0, `${file} styles a one-off clear (${[...new Set(own)].join(", ")}): use AppTextFieldClear, the Text field's documented clear button`);
  }
  const shellTsx = readFileSync(join(ROOT, "src/components/docs/docs-shell.tsx"), "utf8");
  const shellClears = shellTsx
    .split("\n")
    .filter((l) => l.includes("className="))
    .flatMap((l) => [...l.slice(l.indexOf("className=")).matchAll(/(?<![\w-])([A-Za-z][\w-]*-clear)(?![\w-])/g)].map((m) => m[1]));
  assert(shellClears.length === 0, `src/components/docs/docs-shell.tsx has a one-off clear class (${[...new Set(shellClears)].join(", ")}): use AppTextFieldClear, the Text field's documented clear button`);
  assert(shellTsx.includes("AppTextFieldClear"), "src/components/docs/docs-shell.tsx must clear the search with AppTextFieldClear, the Text field's documented clear button");
  for (const gone of ["sky-charts", "night-graphs", "cloud-visuals", "moon-visuals", "zone-visuals"])
    assert(!existsSync(join(ROOT, `src/components/docs/viz/${gone}.tsx`)), `first-pass chart component ${gone}.tsx should be deleted`);
  ok("docs interface: controls use the button and tile components, cards use the card material, old charts removed, the search clears with the documented clear button");


  ok("scale.css: Fibonacci spacing, radii, widths and breakpoints, phi-derived type, no colour; Dart mirrors match");
}

// ------------------------------------------------------------------ time ----
// The time family (a PROPOSAL): scripts/time-derive.js writes content/data/time-fit.json, and scale.css and tokens.ts
// must equal it. There is no Dart comparison: the family has no Dart mirror yet, by design.
function timeChecks() {
  const data = JSON.parse(readFileSync(join(ROOT, "content/data/time-fit.json"), "utf8"));
  const text = readFileSync(SCALE, "utf8").replace(/\/\*[\s\S]*?\*\//g, "");
  const tok = new Map();
  for (const m of text.matchAll(/^\s*(--[\w-]+)\s*:\s*([^;]+);/gm)) tok.set(m[1], m[2].trim());
  const steps = [1, 2, 3, 5, 8, 13, 21, 34, 55, 89, 144];

  assert(tok.get("--time-unit") === "1ms", "scale.css: --time-unit must be 1ms");
  assert([...tok.keys()].filter((k) => /^--time-f\d+$/.test(k)).length === steps.length, "scale.css: expected 11 --time-f* tokens");
  assert(data.ladder.steps.length === steps.length, "time-fit.json: expected 11 ladder steps");
  for (const [i, n] of steps.entries()) {
    const ms = Math.round(n ** 1.5);
    assert(data.ladder.steps[i].f === n && data.ladder.steps[i].ms === ms, `time-fit.json: step f${n} is not round(f^1.5) = ${ms}`);
    assert(tok.get(`--time-f${n}`) === `calc(var(--time-unit) * ${ms})`, `scale.css: --time-f${n} drifted from ${ms} ms`);
  }
  for (const [name, kind] of Object.entries(data.fit.tokens)) {
    const want = `cubic-bezier(${data.fit.kinds[kind].kepler.points.join(", ")})`;
    assert(tok.get(`--${name}`) === want, `scale.css: --${name} is ${tok.get(`--${name}`)}, the fit says ${want}`);
  }
  const springs = { "--ease-spring": data.spring.bouncy.linear.value, "--ease-spring-soft": data.spring.soft.linear.value };
  for (const [name, want] of Object.entries(springs)) {
    if (data.springDelivery === "css") assert(tok.get(name) === want, `scale.css: ${name} differs from the sampled oscillator in time-fit.json`);
    else assert(!tok.has(name), `scale.css: ${name} must not exist when the spring is delivered inline`);
  }

  // The run-time mirror in tokens.ts, parsed with regular expressions.
  const ts = readFileSync(join(ROOT, "src/components/app/tokens.ts"), "utf8");
  const block = (name) => new RegExp(`export const ${name} = \\{([\\s\\S]*?)\\n\\} as const;`).exec(ts)?.[1] ?? "";
  const time = new Map([...block("TIME").matchAll(/f(\d+):\s*(\d+)/g)].map((m) => [Number(m[1]), Number(m[2])]));
  for (const [i, n] of steps.entries()) assert(time.get(n) === data.ladder.steps[i].ms, `tokens.ts: TIME.f${n} drifted from ${data.ladder.steps[i].ms}`);
  const orbit = new Map([...block("EASE_ORBIT").matchAll(/(\w+):\s*\[([^\]]*)\]/g)].map((m) => [m[1], m[2].split(",").map(Number)]));
  for (const kind of ["in", "out", "inOut"])
    assert(JSON.stringify(orbit.get(kind)) === JSON.stringify(data.fit.kinds[kind].kepler.points), `tokens.ts: EASE_ORBIT.${kind} drifted from the fit`);
  const spring = block("SPRING");
  const linear = [...spring.matchAll(/linear:\s*"([^"]*)"/g)].map((m) => m[1]);
  const zeta = [...spring.matchAll(/zeta:\s*([\d.]+)/g)].map((m) => Number(m[1]));
  assert(linear[0] === springs["--ease-spring"] && linear[1] === springs["--ease-spring-soft"], "tokens.ts: SPRING.linear drifted from time-fit.json");
  assert(zeta[0] === data.spring.bouncy.zeta && zeta[1] === data.spring.soft.zeta, "tokens.ts: SPRING.zeta drifted from time-fit.json");
  assert(/t0:\s*TIME\.f55,/.test(spring) && /horizon:\s*TIME\.f89,/.test(spring), "tokens.ts: SPRING must take t0 from TIME.f55 and the horizon from TIME.f89");
  assert(data.spring.t0Ms === time.get(55) && data.spring.horizonMs === time.get(89) && data.spring.validOnlyAtDurationMs === time.get(89), "time-fit.json: spring t0 and horizon must be f55 and f89");

  // Every threshold is the measured maximum rounded error times one plus the stated margin (two units of the data
  // precision of slack: the data is rounded to nine decimals). No number is chosen in advance of the measurement.
  for (const kind of ["in", "out", "inOut"])
    for (const which of ["kepler", "sine"]) {
      const fit = data.fit.kinds[kind][which];
      const want = fit.roundedError.max * (1 + data.fit.margin);
      assert(Math.abs(fit.threshold - want) <= 2 * data.precision, `time-fit.json: ${kind} ${which} threshold ${fit.threshold} is not ${want.toFixed(9)}`);
      assert(Boolean(fit.roundedError.span) && Boolean(fit.unroundedError.span), `time-fit.json: ${kind} ${which} error figures lack their span`);
    }
  ok("time family: --time-f*, --ease-orbit-*, --ease-spring* and tokens.ts equal time-fit.json; thresholds derive from measured maxima");
}

// The Dart mirror of the time family: content/flutter/astr_time.dart (AstrTime, AstrCurves) must equal scale.css and
// time-fit.json, value for value. The app copy in lib/core/design is held byte for byte equal to this file by
// test/core/design/token_mirror_test.dart.
function timeDartChecks() {
  const data = JSON.parse(readFileSync(join(ROOT, "content/data/time-fit.json"), "utf8"));
  const css = readFileSync(SCALE, "utf8").replace(/\/\*[\s\S]*?\*\//g, "");
  const tok = new Map();
  for (const m of css.matchAll(/^\s*(--[\w-]+)\s*:\s*([^;]+);/gm)) tok.set(m[1], m[2].trim());
  const dart = readFileSync(join(ROOT, "content/flutter/astr_time.dart"), "utf8").replace(/\/\/[^\n]*/g, "");
  assert(/abstract final class AstrTime\b/.test(dart) && /abstract final class AstrCurves\b/.test(dart), "astr_time.dart: AstrTime and AstrCurves must exist");

  const interfaceSteps = data.ladder.steps.filter((s) => s.interface);
  const durations = new Map([...dart.matchAll(/static const Duration f(\d+) = Duration\(milliseconds: (\d+)\);/g)].map((m) => [Number(m[1]), Number(m[2])]));
  assert(durations.size === interfaceSteps.length && count(dart, "static const Duration ") === interfaceSteps.length, `astr_time.dart: AstrTime must hold exactly the ${interfaceSteps.length} interface steps as Duration constants`);
  for (const step of interfaceSteps) {
    assert(durations.get(step.f) === step.ms, `astr_time.dart: AstrTime.f${step.f} is ${durations.get(step.f)} ms, time-fit.json says ${step.ms}`);
    assert(tok.get(`--time-f${step.f}`) === `calc(var(--time-unit) * ${durations.get(step.f)})`, `astr_time.dart: AstrTime.f${step.f} differs from --time-f${step.f} in scale.css`);
  }

  const cubic = (name) => {
    const m = new RegExp(`static const Cubic ${name} = Cubic\\(([^)]*)\\);`).exec(dart);
    return m ? m[1].split(",").map((n) => Number(n.trim())) : null;
  };
  for (const [name, kind] of [["orbitOut", "out"], ["orbitIn", "in"], ["orbitInOut", "inOut"]]) {
    const want = data.fit.kinds[kind].kepler.points;
    assert(JSON.stringify(cubic(name)) === JSON.stringify(want), `astr_time.dart: AstrCurves.${name} is ${JSON.stringify(cubic(name))}, time-fit.json says ${JSON.stringify(want)}`);
    const token = Object.entries(data.fit.tokens).find(([, k]) => k === kind)[0];
    assert(tok.get(`--${token}`) === `cubic-bezier(${want.join(", ")})`, `astr_time.dart: AstrCurves.${name} differs from --${token} in scale.css`);
  }
  ok("time dart: AstrTime.f13 to f144 and the three AstrCurves.orbit* curves equal scale.css and time-fit.json");

  // The springs: each sample list in Dart must equal, number for number, the list inside --ease-spring and
  // --ease-spring-soft of scale.css and the values of time-fit.json, and the curve must be built from that list.
  const samples = (name) => {
    const m = new RegExp(`static const List<double> ${name} = <double>\\[([^\\]]*)\\];`).exec(dart);
    return m ? m[1].split(",").map((n) => n.trim()).filter(Boolean).map(Number) : null;
  };
  const cssList = (token) => {
    const m = /^linear\(([^)]*)\)$/.exec(tok.get(token) ?? "");
    return m ? m[1].split(",").map((n) => Number(n.trim())) : null;
  };
  for (const [name, list, token, which] of [
    ["spring", "_springSamples", "--ease-spring", "bouncy"],
    ["springSoft", "_springSoftSamples", "--ease-spring-soft", "soft"],
  ]) {
    const got = samples(list);
    assert(got !== null && got.length === data.spring[which].linear.points, `astr_time.dart: ${list} must hold the ${data.spring[which].linear.points} samples of the ${which} spring`);
    assert(JSON.stringify(got) === JSON.stringify(data.spring[which].linear.values), `astr_time.dart: AstrCurves.${name} samples differ from time-fit.json (${which} spring)`);
    assert(JSON.stringify(got) === JSON.stringify(cssList(token)), `astr_time.dart: AstrCurves.${name} samples differ from ${token} in scale.css`);
    assert(new RegExp(`static const Curve ${name} = AstrSpringCurve\\(${list}\\);`).test(dart), `astr_time.dart: AstrCurves.${name} must be an AstrSpringCurve over ${list}`);
  }
  assert(/static const Curve linear = Curves\.linear;/.test(dart), "astr_time.dart: AstrCurves.linear must exist and be Curves.linear");
  ok("time dart: AstrCurves.orbitIn, orbitInOut, spring, springSoft (every sample) and linear equal scale.css and time-fit.json");
}

// The TypeScript port in src/lib/time.ts must reproduce the data at its sample points, and every shipped curve must
// still meet the threshold derived from its measured maximum error. A failure is fixed in the port or the data,
// never here.
function timePortChecks() {
  const probe = spawnSync(process.execPath, [join(ROOT, "scripts/time-port-probe.mjs")], {
    encoding: "utf8",
    env: { ...process.env, NODE_NO_WARNINGS: "1" },
    maxBuffer: 1 << 24,
  });
  assert(probe.status === 0, `time-port-probe.mjs failed:\n${probe.stderr}`);
  const out = JSON.parse(probe.stdout);
  for (const [series, d] of Object.entries(out.maxDiff))
    assert(d <= out.precision, `time port: ${series} differs from time-fit.json by ${d}, more than the data precision ${out.precision}`);
  for (const [name, f] of Object.entries(out.fitErrors)) {
    assert(f.max <= f.threshold, `time port: the ${name} curve has maximum error ${f.max}, over its threshold ${f.threshold}`);
    assert(Math.abs(f.max - f.recordedMax) <= 2 * out.precision, `time port: the ${name} curve measures ${f.max}, the data records ${f.recordedMax}`);
  }
  ok(`time port: reproduces time-fit.json at ${out.pointCount} points within ${out.precision}; every fit meets its derived threshold`);
}

// The observing-family port, its public vectors and the differences planets-sky.mdx states are held by their own
// script, which only runs from here.
function observingFamilyChecks() {
  const run = spawnSync(process.execPath, [join(ROOT, "scripts/check-observing-families.mjs")], {
    encoding: "utf8",
    env: { ...process.env, NODE_NO_WARNINGS: "1" },
    maxBuffer: 1 << 24,
  });
  assert(run.status === 0, `check-observing-families.mjs failed:\n${run.stderr}`);
  process.stdout.write(run.stdout);
}

// The search group and the scope line (plan 18-14): the React and Flutter components keep the same statuses, the same words and
// one Retry, and the pages state the contract. Additions only; no earlier check was changed.
function searchComponentChecks() {
  const tsx = readFileSync(join(ROOT, "src/components/app/app-search.tsx"), "utf8");
  const dart = readFileSync(join(ROOT, "content/flutter/astr_search.dart"), "utf8");
  const mirror = join(ROOT, "..", "lib/core/design/astr_search.dart");
  if (existsSync(mirror)) assert(Buffer.compare(readFileSync(mirror), readFileSync(join(ROOT, "content/flutter/astr_search.dart"))) === 0, "lib/core/design/astr_search.dart differs from content/flutter/astr_search.dart");
  const tsKeys = [...tsx.matchAll(/^  (\w+): \{ settled:/gm)].map((m) => m[1]);
  const enumBody = /enum AstrSearchGroupStatus \{([\s\S]*?);\n/.exec(dart)?.[1] ?? "";
  const dartKeys = [...enumBody.replace(/\/\/\/[^\n]*/g, "").matchAll(/\b([a-z]\w*)\b/g)].map((m) => m[1]);
  assert(tsKeys.length === 11 && JSON.stringify(tsKeys) === JSON.stringify(dartKeys), `search group: the React statuses (${tsKeys.join(", ")}) and the Dart enum (${dartKeys.join(", ")}) must be the same eleven in the same order`);
  for (const words of ["Showing the first 50 \\u00b7 Refine your search", "Results were limited to 50. Refine your search", "Offline. Online results are not available"]) {
    const plain = words.replace("\\u00b7", "\u00b7");
    assert(tsx.includes(words) && dart.includes(plain), `search group: "${plain}" must be the same words in app-search.tsx and astr_search.dart`);
  }
  assert(count(tsx, "<AppBusyAction") === 1 && count(dart, "AstrBusyAction(") === 1, "search group: exactly one Retry in each implementation");
  assert(!/\bstyle=/.test(tsx) && !/#[0-9a-fA-F]{3,8}\b/.test(tsx), "app-search.tsx: no inline style and no colour literal");
  const group = readFileSync(join(ROOT, "content/components/search-group.mdx"), "utf8");
  for (const needle of ["Partial results \u00b7 {reason}", "Showing the first 50 \u00b7 Refine your search", "No match in {scope}", "never worded as a miss", "never an empty card", "55 hit area", "never inside it"])
    assert(group.includes(needle), `search-group.mdx lacks "${needle}"`);
  const scope = readFileSync(join(ROOT, "content/components/scope-line.mdx"), "utf8");
  for (const needle of ["Searching Popular objects", "Searched Popular objects and live JPL", "Popular objects only", "never a count", "not a live region"])
    assert(scope.includes(needle), `scope-line.mdx lacks "${needle}"`);
  ok("search group and scope line: same eleven statuses and words in React and Flutter, one Retry, no inline style, the pages state the contract");
}

// The guidance card (plan 18-15): the React and Flutter components keep the same six states in the same order, the same words
// and one pill and one Retry, and the page states the contract. Additions only; no earlier check was changed.
function guidanceComponentChecks() {
  const tsx = readFileSync(join(ROOT, "src/components/app/app-guidance-card.tsx"), "utf8");
  const dart = readFileSync(join(ROOT, "content/flutter/astr_guidance.dart"), "utf8");
  const mirror = join(ROOT, "..", "lib/core/design/astr_guidance.dart");
  if (existsSync(mirror)) assert(Buffer.compare(readFileSync(mirror), readFileSync(join(ROOT, "content/flutter/astr_guidance.dart"))) === 0, "lib/core/design/astr_guidance.dart differs from content/flutter/astr_guidance.dart");
  const tsKeys = [...tsx.matchAll(/^  (\w+): \{ verdict:/gm)].map((m) => m[1]);
  const enumBody = /enum AstrGuidanceState \{([\s\S]*?);\n/.exec(dart)?.[1] ?? "";
  const dartKeys = [...enumBody.replace(/\/\/\/[^\n]*/g, "").matchAll(/\b([a-z]\w*)\b/g)].map((m) => m[1]);
  assert(tsKeys.length === 6 && JSON.stringify(tsKeys) === JSON.stringify(dartKeys), `guidance card: the React states (${tsKeys.join(", ")}) and the Dart enum (${dartKeys.join(", ")}) must be the same six in the same order`);
  for (const words of ["Loading guidance", "Brightness unknown \\u00b7 No naked-eye verdict", "No verdict"]) {
    const plain = words.replace("\\u00b7", "\u00b7");
    assert(tsx.includes(words) && dart.includes(plain), `guidance card: "${plain}" must be the same words in app-guidance-card.tsx and astr_guidance.dart`);
  }
  assert(count(tsx, "<AppBusyAction") === 1 && count(dart, "AstrBusyAction(") === 1, "guidance card: exactly one Retry in each implementation");
  assert(count(tsx, "<AppPill") === 1 && count(dart, "AstrPill(") === 1, "guidance card: exactly one pill in each implementation");
  assert(!/\bstyle=/.test(tsx) && !/#[0-9a-fA-F]{3,8}\b/.test(tsx), "app-guidance-card.tsx: no inline style and no colour literal");
  assert(/TablerIcons\.eye\b/.test(dart) && /TablerIcons\.eyeOff\b/.test(dart) && /TablerIcons\.clock\b/.test(dart) && /TablerIcons\.cloud\b/.test(dart) && ["eye", "eye-off", "clock", "cloud"].every((g) => tsx.includes(`"${g}"`)), "guidance card: the eye, eye-off, clock and cloud marks must be in both implementations");
  const page = readFileSync(join(ROOT, "content/components/guidance-card.mdx"), "utf8");
  for (const needle of ["Not observable tonight", "Too cloudy", "Clouds not included", "Brightness unknown \u00b7 No naked-eye verdict", "never share words", "55 hit area", "never inside it", "not a live region", "No verdict", "never glows"])
    assert(page.includes(needle), `guidance-card.mdx lacks "${needle}"`);
  ok("guidance card: same six states, words, marks, one pill and one Retry in React and Flutter, no inline style, the page states the contract");
}

// The event row (plan 19-06): the React and Flutter rows compose the same parts with the same words, say each thing once, draw the
// one map button only when asked, and keep the Flutter mirror byte for byte. Additions only; no earlier check was changed.
function eventRowComponentChecks() {
  const tsx = readFileSync(join(ROOT, "src/components/app/app-event.tsx"), "utf8");
  const dart = readFileSync(join(ROOT, "content/flutter/astr_event.dart"), "utf8");
  const mirror = join(ROOT, "..", "lib/core/design/astr_event.dart");
  if (existsSync(mirror)) assert(Buffer.compare(readFileSync(mirror), readFileSync(join(ROOT, "content/flutter/astr_event.dart"))) === 0, "lib/core/design/astr_event.dart differs from content/flutter/astr_event.dart");
  assert(count(tsx, "<AppListRow") === 1 && count(dart, "AstrListRow(") === 1, "event row: exactly one list row in each implementation");
  assert(/titleMaxLines=\{null\}/.test(tsx) && /titleMaxLines: null/.test(dart), "event row: the name wraps in full (titleMaxLines null) in React and Flutter");
  assert(/decorative/.test(tsx) && /decorative: true/.test(dart) && /round: true/.test(dart), "event row: the leading mark is the decorative round tile in React and Flutter");
  // The file also holds the event list (plan 19-08), whose Retry is a control; the row's own text ends where the list's types begin.
  const rowTsx = tsx.slice(0, tsx.indexOf("export type EventListState"));
  assert(!/onClick|onPressed/.test(rowTsx.replace(/onClick=\{onMap\}/, "")) && count(dart, "onPressed: onMap") === 2, "event row: the row itself is never a button; the map button is the one control");
  assert(tsx.includes("Show on Sky Map") && dart.includes("Show on Sky Map"), "event row: the map button's words must be the same in app-event.tsx and astr_event.dart");
  assert(tsx.includes('glyph="map"') && /TablerIcons\.map\b/.test(dart), "event row: the map glyph must be in both implementations");
  assert(/hasMap \?/.test(tsx) && /onMap == null/.test(dart), "event row: no map button and no placeholder without an object");
  assert(!/\bstyle=/.test(tsx) && !/#[0-9a-fA-F]{3,8}\b/.test(tsx), "app-event.tsx: no inline style and no colour literal");
  assert(!/Color\(0x|Colors\.|fontSize:|fontWeight:/.test(dart), "astr_event.dart: no colour, font size or weight literal");
  const page = readFileSync(join(ROOT, "content/components/event-row.mdx"), "utf8");
  for (const needle of ["each thing once", "never a button", "24-hour", "Show on Sky Map", "no button and no placeholder", "55 hit area", "Checking visibility", "Clouds not included", "wraps in full"])
    assert(page.includes(needle), `event-row.mdx lacks "${needle}"`);
  ok("event row: one list row, the name wrapping in full, the decorative round mark, one map control only with an object, the same words in React and Flutter, the mirror byte for byte, the page states the contract");
}

// The Forecast day row (plan 19-12): the React and Flutter rows compose the same parts, show every line, are static without a callback,
// draw --:-- only with its one pill, and keep the Flutter mirror byte for byte. Additions only; no earlier check was changed.
function forecastDayRowComponentChecks() {
  const tsx = readFileSync(join(ROOT, "src/components/app/app-forecast-day-row.tsx"), "utf8");
  const dartPath = join(ROOT, "content/flutter/astr_forecast.dart");
  const dart = readFileSync(dartPath, "utf8");
  const css = readFileSync(join(ROOT, "src/components/app/app-ui.css"), "utf8");
  const mirror = join(ROOT, "..", "lib/core/design/astr_forecast.dart");
  if (existsSync(mirror)) assert(Buffer.compare(readFileSync(mirror), readFileSync(dartPath)) === 0, "lib/core/design/astr_forecast.dart differs from content/flutter/astr_forecast.dart");
  assert(count(tsx, "<AppListRow") === 1 && count(dart, "AstrListRow(") === 1, "forecast day row: exactly one list row in each implementation");
  assert(/titleMaxLines=\{null\}/.test(tsx) && /subtitleMaxLines=\{null\}/.test(tsx) && /titleMaxLines: null/.test(dart) && /subtitleMaxLines: null/.test(dart), "forecast day row: every line of the title and subtitle shows in React and Flutter");
  assert(/onClick=\{loading \? undefined : onClick\}/.test(tsx) && /onPressed: loading \? null : onPressed/.test(dart), "forecast day row: without a callback, and while loading, the row is static in React and Flutter");
  assert(/AppPill text=\{note\} quiet info/.test(tsx) && /AstrPill\(note!, quiet: true, info: true\)/.test(dart), "forecast day row: the one pill is the quiet info pill in React and Flutter");
  assert(count(tsx, "<AppPill") === 1 && count(dart, "AstrPill(") === 1, "forecast day row: exactly one pill in each implementation");
  assert(tsx.includes("--:--") && dart.includes("'--:--'") && tsx.includes("Unavailable") && dart.includes("'Unavailable'"), "forecast day row: the placeholder and its spoken reading must be the same in React and Flutter");
  assert(/AppSpinner/.test(tsx) && /AstrSpinner\(/.test(dart), "forecast day row: loading is the spinner in both");
  assert(/AstrSpace\.f144/.test(dart) && /\.app-forecast-end \{[^}]*max-width: var\(--spacing-f144\)/.test(css), "forecast day row: the trailing column is capped at f144 in CSS and Flutter");
  assert(!/\bstyle=/.test(tsx) && !/#[0-9a-fA-F]{3,8}\b/.test(tsx), "app-forecast-day-row.tsx: no inline style and no colour literal");
  assert(!/Color\(0x|Colors\.|fontSize:|fontWeight:/.test(dart), "astr_forecast.dart: no colour, font size or weight literal");
  assert(!/\b(stars?|rating|moon)\b/i.test(dart.replace(/\/\/.*$/gm, "").replace(/'[^']*'/g, "")) && !/\b(stars?|rating|moon)\b/i.test(tsx.replace(/\/\*[\s\S]*?\*\//g, "")), "forecast day row: no star rating and no Moon percentage in the component");
  const page = readFileSync(join(ROOT, "content/components/forecast-day-row.mdx"), "utf8");
  for (const needle of ["OPEN-2", "each thing once", "static list row", "never a dimmed disabled row", "never select a night", "--:--", "Weather unavailable", "Date not supported", "The sky does not get dark enough", "the old star rating", "f144", "320", "200 percent", "Nothing significant limits the sky"])
    assert(page.toLowerCase().includes(needle.toLowerCase()), `forecast-day-row.mdx lacks "${needle}"`);
  ok("forecast day row: one list row and one pill, every line shown, static without a callback, --:-- only with its pill, the trailing column capped at f144 in CSS and Flutter, the mirror byte for byte, the page states the contract");
}

// The ISS visibility port and its shared cases are held by their own script.
function eventListComponentChecks() {
  const tsx = readFileSync(join(ROOT, "src/components/app/app-event.tsx"), "utf8");
  const dart = readFileSync(join(ROOT, "content/flutter/astr_event.dart"), "utf8");
  const css = readFileSync(join(ROOT, "src/components/app/app-ui.css"), "utf8");
  const mirror = join(ROOT, "..", "lib/core/design/astr_event.dart");
  if (existsSync(mirror)) assert(Buffer.compare(readFileSync(mirror), readFileSync(join(ROOT, "content/flutter/astr_event.dart"))) === 0, "lib/core/design/astr_event.dart differs from content/flutter/astr_event.dart");
  const states = ["loading", "events", "empty", "failure", "unsupported", "noNight"];
  assert(states.every((s) => tsx.includes(`"${s}"`)), "event list: React must name all six states");
  const dartEnum = dart.slice(dart.indexOf("enum AstrEventListState"), dart.indexOf("}", dart.indexOf("enum AstrEventListState")));
  assert(states.every((s) => new RegExp(`\\b${s},`).test(dartEnum)), "event list: Flutter must name all six states");
  assert(tsx.includes("Couldn\u2019t load this information. Try again.") && dart.includes("Couldn\u2019t load this information. Try again."), "event list: the failure words must be the same in React and Flutter");
  assert(tsx.includes('"Date not supported"') && dart.includes("'Date not supported'"), "event list: the unsupported words must be the same in React and Flutter");
  assert(/AppSectionHeader/.test(tsx) && /AppSpinner/.test(tsx) && /AstrSectionHeader\(/.test(dart) && /AstrSpinner\(/.test(dart), "event list: the section header with a spinner while loading in both");
  assert(/onRetry &&/.test(tsx) && /onRetry != null/.test(dart) && /icon="replay"/.test(tsx) && /TablerIcons\.rotate/.test(dart), "event list: a Retry only when it can recover, the replay icon, in both");
  assert(/drawsGroups/.test(tsx) && /only the events and noNight states draw rows/.test(dart), "event list: rows are drawn only in the events and noNight states");
  assert(/aria-hidden="true"/.test(tsx) && /aria-label=\{group\.label\}/.test(tsx) && /ExcludeSemantics/.test(dart) && /label: group\.label/.test(dart), "event list: a dated group is a labelled region and the date column is hidden from assistive technology");
  assert(/@container \(max-width: 300px\)/.test(css) && /_besideWidth = AstrSize\.mark \+ AstrSpace\.f13 \+ AstrLayout\.w233/.test(dart), "event list: the narrow form (date above the group) must match in CSS and Flutter");
  const listTsx = tsx.slice(tsx.indexOf("export type EventListState"));
  const listDart = dart.slice(dart.indexOf("enum AstrEventListState"));
  assert(!/<AppEventRow|<AppListRow/.test(listTsx) && !/AstrEventRow\(|AstrListRow\(/.test(listDart.replace(/\/\/\/.*$/gm, "")), "event list: the list draws no row of its own; the screen passes the event rows in");
  assert(!/Color\(0x|Colors\.|fontSize:|fontWeight:/.test(dart), "astr_event.dart: no colour, font size or weight literal");
  const page = readFileSync(join(ROOT, "content/components/event-list.mdx"), "utf8");
  for (const needle of ["never share words", "labelled region", "once", "Clouds not included", "No events tonight", "No events in these seven nights", "The sky does not get dark enough", "Date not supported", "Couldn\u2019t load this information. Try again.", "OPEN 8", "OPEN 9", "OPEN 10", "Proposal", "301", "320", "sentence case"])
    assert(page.includes(needle), `event-list.mdx lacks "${needle}"`);
  ok("event list: the same six states and words in React and Flutter, rows only where a state allows them, a labelled region per date, the narrow form matching, the mirror byte for byte, the page states the contract");
}

function issVisibilityChecks() {
  const run = spawnSync(process.execPath, [join(ROOT, "scripts/check-iss-visibility.mjs")], {
    encoding: "utf8",
    env: { ...process.env, NODE_NO_WARNINGS: "1" },
    maxBuffer: 1 << 24,
  });
  assert(run.status === 0, `check-iss-visibility.mjs failed:\n${run.stderr}`);
  process.stdout.write(run.stdout);
}

// The Time page is hand written and is not in the generic content list above: it needs its declared sections, one
// code-tabs block with a second panel that quotes the tracked derivation script, and a manifest entry for that script.
function timePageChecks() {
  const src = readFileSync(join(ROOT, "content/time.mdx"), "utf8");
  assert(src.includes("export const meta"), "time.mdx has no meta export");
  const metaBlock = src.slice(src.indexOf("export const meta"), src.indexOf("};") + 2);
  assert(/title:\s*"Time"/.test(metaBlock) && /group:\s*"Proportion system"/.test(metaBlock), "time.mdx meta must be titled Time in the Proportion system group");
  const ids = [...metaBlock.matchAll(/id:\s*"([^"]+)"/g)].map((m) => m[1]);
  assert(ids.length >= 8, "time.mdx meta must declare its sections");
  for (const id of ids) assert(src.includes(`<DocSection id="${id}"`), `time.mdx: no <DocSection id="${id}">`);
  assert(count(src, "<CodeTabs") === 1, "time.mdx must have exactly one <CodeTabs>");
  assert(src.includes("second={") && src.includes('<SourceFile file="website/scripts/time-derive.js"'), "time.mdx <CodeTabs> must show the derivation script in its second panel");
  const manifest = JSON.parse(readFileSync(join(ROOT, "content/source/manifest.json"), "utf8")).files;
  assert(manifest.includes("website/scripts/time-derive.js"), "manifest.json must list website/scripts/time-derive.js");
  assert(existsSync(join(ROOT, "content/source/website/scripts/time-derive.js")), "the synced copy of time-derive.js is missing (run node scripts/sync-source.mjs)");
  ok("time.mdx: meta, every declared section, one code-tabs block quoting the derivation script");
}

// ------------------------------------------------- the Time rules, kept ----
// Added by quick task 261108-kji (plan 23, D-02) for owner review. Additions only: no earlier line of this file was
// changed. The comment above timeChecks() says the time family has no Dart mirror yet; it was written before
// content/flutter/astr_time.dart existed, and timeDartChecks() now compares that mirror, so the comment is out of
// date and is left as it was. The two functions below keep the rules on the Time page from drifting:
//   motionTokenChecks() fails a free duration, delay or curve in the stylesheets, in the app and documentation
//     components and in the Flutter files (every .dart under content/flutter except astr_time.dart).
//   timingPageChecks() fails a component page that has no Timing section holding a DocTiming.
// A deliberate exception carries the visible marker `motion-allow:` and a reason, in a comment on the same line or
// on the line before it. Every used exception is printed, so each can be audited.
const MOTION_MARK_RE = /motion-allow:[ \t]*(\S[^\n]*?)[ \t]*$/m;
const MOTION_CLOSER_RE = /[ \t]*(\*\/|-->)[ \t]*$/;
const motionIsIdent = (c) => /[A-Za-z0-9_$]/.test(c);

// A comment-aware scanner for css, dart and tsx: `clean` is the text with comments blanked (and, for blankStrings,
// string interiors too), the same length and the same line breaks, so offsets and lines stay the same.
function motionScan(text, lang, blankStrings = false) {
  const n = text.length;
  const out = text.split("");
  const qmap = new Array(n).fill("");
  const comments = [];
  const starts = [0];
  for (let i = 0; i < n; i++) if (text[i] === "\n") starts.push(i + 1);
  const lineOf = (i) => {
    let lo = 0;
    let hi = starts.length;
    while (lo < hi) {
      const mid = (lo + hi) >> 1;
      if (starts[mid] <= i) lo = mid + 1;
      else hi = mid;
    }
    return lo;
  };
  const blank = (a, b) => {
    for (let k = a; k < Math.min(b, n); k++) if (out[k] !== "\n") out[k] = " ";
  };
  let code = () => 0;
  const string = (i0) => {
    let i = i0;
    const q = text[i];
    const triple = lang === "dart" && text.startsWith(q.repeat(3), i);
    const raw = lang === "dart" && i > 0 && text[i - 1] === "r" && !(i >= 2 && motionIsIdent(text[i - 2]));
    const template = lang === "tsx" && q === "`";
    const interp = (lang === "dart" && !raw) || template;
    const closing = triple ? q.repeat(3) : q;
    const start = i;
    let terminated = false;
    i += triple ? 3 : 1;
    while (i < n) {
      const c = text[i];
      if (c === "\\" && !raw) {
        i += 2;
        continue;
      }
      if (text.startsWith(closing, i)) {
        i += closing.length;
        terminated = true;
        break;
      }
      if (!triple && !template && c === "\n") break;
      if (interp && text.startsWith("${", i)) {
        i = code(i + 2, true) + 1;
        continue;
      }
      i += 1;
    }
    const end = Math.min(i, n);
    for (let k = start; k < end; k++) qmap[k] = q;
    if (blankStrings) blank(start + closing.length, end - (terminated ? closing.length : 0));
    return end;
  };
  code = (i0, untilBrace) => {
    let i = i0;
    let depth = 0;
    while (i < n) {
      const c = text[i];
      if (c === "/" && i + 1 < n) {
        const d = text[i + 1];
        if (d === "/" && lang !== "css") {
          let j = text.indexOf("\n", i);
          j = j === -1 ? n : j;
          comments.push([lineOf(i), lineOf(j > i ? j - 1 : i), text.slice(i, j)]);
          blank(i, j);
          i = j;
          continue;
        }
        if (d === "*") {
          const j = text.indexOf("*/", i + 2);
          const end = j === -1 ? n : j + 2;
          comments.push([lineOf(i), lineOf(end - 1), text.slice(i, end)]);
          blank(i, end);
          i = end;
          continue;
        }
      }
      if (c === '"' || c === "'" || (c === "`" && lang === "tsx")) {
        i = string(i);
        continue;
      }
      if (untilBrace) {
        if (c === "{") depth += 1;
        else if (c === "}") {
          if (depth === 0) return i;
          depth -= 1;
        }
      }
      i += 1;
    }
    return i;
  };
  code(0, false);
  const lineText = (line) => {
    const a = starts[line - 1];
    const b = text.indexOf("\n", a);
    return b === -1 ? text.slice(a) : text.slice(a, b);
  };
  return { text, clean: out.join(""), comments, qmap, lineOf, lineText };
}

// The comments that carry a non-empty reason, and those that carry the marker without one (ignored, and reported).
function motionMarkers(sc) {
  const marked = [];
  const bare = [];
  for (const [s, e, raw] of sc.comments) {
    const t = raw.trimEnd().replace(MOTION_CLOSER_RE, "");
    const m = MOTION_MARK_RE.exec(t);
    if (m && m[1].trim()) marked.push([s, e, m[1].trim()]);
    else if (t.includes("motion-allow:")) bare.push([s, e]);
  }
  return { marked, bare };
}
function motionMarkerFor(marked, ...lines) {
  for (const [s, e, reason] of marked) for (const ln of lines) if (s <= ln && ln <= e + 1) return [s, reason];
  return null;
}

const MOTION_TIME_LIT = /^[+-]?(\d+\.?\d*|\.\d+)(ms|s)$/i;
const MOTION_EASE_KEYWORDS = new Set(["ease", "ease-in", "ease-out", "ease-in-out"]);
const MOTION_VAR_OK = /^var\(\s*(--time-f\d+|--ease-[\w-]+)\s*\)$/;
const MOTION_CALC_OK = [/^calc\(\s*var\(\s*--time-f\d+\s*\)\s*\*\s*\d+(\.\d+)?\s*\)$/, /^calc\(\s*\d+(\.\d+)?\s*\*\s*var\(\s*--time-f\d+\s*\)\s*\)$/];
const MOTION_PROP = /^(-webkit-|-moz-)?(transition|animation)(-(duration|delay|timing-function|iteration-count))?$/i;
const MOTION_INNER_TIME = /(?<![\w.-])[+-]?(\d+\.?\d*|\.\d+)(ms|s)\b/i;

// The tokens of one value, split at top-level whitespace and commas, each with its offset.
function motionSplitValue(val) {
  const toks = [];
  let depth = 0;
  let start = -1;
  for (let i = 0; i < val.length; i++) {
    const c = val[i];
    if (c === "(") depth += 1;
    else if (c === ")") depth = Math.max(0, depth - 1);
    const sep = depth === 0 && (/\s/.test(c) || c === ",");
    if (sep) {
      if (start !== -1) {
        toks.push([val.slice(start, i), start]);
        start = -1;
      }
    } else if (start === -1) start = i;
  }
  if (start !== -1) toks.push([val.slice(start), start]);
  return toks;
}

// The findings of one transition or animation value: a time literal, a hand-written curve, a keyword, or anything
// that is not a --time-f* or --ease-* token (or a calc of one --time-f* by a number).
function motionCheckValue(value) {
  const val = value.trim().replace(/!\s*important\s*$/i, "");
  const out = [];
  for (const [tok, off] of motionSplitValue(val)) {
    const low = tok.toLowerCase();
    if (MOTION_TIME_LIT.test(low)) out.push([off, `time literal ${tok} (use a --time-f* token)`]);
    else if (low.startsWith("cubic-bezier(")) out.push([off, "hand-written bezier (use a --ease-* token)"]);
    else if (low.startsWith("linear(")) out.push([off, "linear() easing list (use a --ease-* token)"]);
    else if (low.startsWith("steps(") || low === "step-start" || low === "step-end") out.push([off, "step function (use a --ease-* token)"]);
    else if (MOTION_EASE_KEYWORDS.has(low)) out.push([off, `plain keyword ${tok} (use a --ease-* token)`]);
    else if (low.startsWith("var(")) {
      if (!MOTION_VAR_OK.test(tok)) out.push([off, `var() that is not a --time-f* or --ease-* token: ${tok}`]);
    } else if (low.startsWith("calc(")) {
      if (!MOTION_CALC_OK.some((p) => p.test(tok))) out.push([off, `calc() that is not calc(var(--time-f*) * N): ${tok}`]);
    } else if (low.includes("(") && MOTION_INNER_TIME.test(tok)) out.push([off, `time literal inside ${tok}`]);
  }
  return out;
}

// Every declaration of a comment-stripped stylesheet with its value offset and its selector chain.
function motionCssDeclarations(clean) {
  const n = clean.length;
  const stack = [];
  const decls = [];
  let buf = 0;
  let paren = 0;
  const flush = (end) => {
    const txt = clean.slice(buf, end);
    if (stack.length === 0 || !txt.includes(":")) return;
    if (txt.trimStart().startsWith("@")) return;
    const k = txt.indexOf(":");
    decls.push({ prop: txt.slice(0, k).trim(), value: txt.slice(k + 1), voff: buf + k + 1, sel: stack.filter(Boolean).join(" ") });
  };
  let i = 0;
  while (i < n) {
    const c = clean[i];
    if (c === '"' || c === "'") {
      let j = i + 1;
      while (j < n && clean[j] !== c && clean[j] !== "\n") j += clean[j] === "\\" ? 2 : 1;
      i = j + 1;
      continue;
    }
    if (c === "(") paren += 1;
    else if (c === ")") paren = Math.max(0, paren - 1);
    else if (paren === 0) {
      if (c === "{") {
        stack.push(clean.slice(buf, i).trim());
        buf = i + 1;
      } else if (c === "}") {
        flush(i);
        stack.pop();
        buf = i + 1;
      } else if (c === ";") {
        flush(i);
        buf = i + 1;
      }
    }
    i += 1;
  }
  return decls;
}

function motionCssFile(label, text, report) {
  const sc = motionScan(text, "css");
  const mk = motionMarkers(sc);
  for (const { prop, value, voff, sel } of motionCssDeclarations(sc.clean)) {
    if (!MOTION_PROP.test(prop)) continue;
    const dline = sc.lineOf(voff);
    for (const [off, msg] of motionCheckValue(value)) {
      const line = sc.lineOf(voff + off);
      const hit = motionMarkerFor(mk.marked, line, dline);
      if (hit) report.allowed.push(`${label}:${line}: ${hit[1]}`);
      else report.findings.push(`${label}:${line}: ${msg} [${sel.slice(-60)}: ${prop}]`);
    }
  }
  for (const [s] of mk.bare) report.findings.push(`${label}:${s}: a motion-allow marker without a reason`);
}

const MOTION_DART_PATTERNS = [
  [/(?<![\w.])(?:const\s+)?Duration\s*\(/g, "raw Duration constructor (use AstrTime)"],
  [/(?<![\w.])Curves\s*\.\s*\w+/g, "raw Curves constant (use AstrCurves)"],
  [/(?<![\w.])Cubic\s*\(/g, "cubic constructor (use AstrCurves)"],
  [/\b(?:milliseconds|seconds)\s*:\s*[-+]?\.?\d/g, "numeric milliseconds:/seconds: argument (use AstrTime)"],
];
function motionDartFile(label, text, report) {
  const sc = motionScan(text, "dart", true);
  const mk = motionMarkers(sc);
  for (const [pat, msg] of MOTION_DART_PATTERNS)
    for (const m of sc.clean.matchAll(pat)) {
      const line = sc.lineOf(m.index);
      const hit = motionMarkerFor(mk.marked, line);
      if (hit) report.allowed.push(`${label}:${line}: ${hit[1]}`);
      else report.findings.push(`${label}:${line}: ${msg}: ${sc.lineText(line).trim().slice(0, 100)}`);
    }
  for (const [s] of mk.bare) report.findings.push(`${label}:${s}: a motion-allow marker without a reason`);
}

const MOTION_TSX_KEY = /(?<![\w$.-])["']?(?:transition|animation)(?:-duration|-delay|-timing-function|Duration|Delay|TimingFunction)?["']?\s*:/g;
const MOTION_TSX_TIME = /(?<![\w.$-])(\d+\.?\d*|\.\d+)\s*(ms|s)(?![\w])/gi;
const MOTION_TIMER = /(?<![\w$.])(setTimeout|setInterval)\s*\(/g;
const MOTION_TIME_TOKEN = /\bTIME\.f\d+\b/;
// A bare 0 is the immediate (reduced-motion) delay, not a duration; every other numeric literal is a finding.
const MOTION_NUM_LIT = /(?<![\w.$])(?!0(?![\d.]))\d+(\.\d+)?(?![\w.])/;

function motionValueEnd(clean, i, inQuote) {
  const limit = Math.min(clean.length, i + 600);
  let depth = 0;
  let j = i;
  while (j < limit) {
    const c = clean[j];
    if (inQuote) {
      if (c === inQuote || c === ";") return j;
      j += 1;
      continue;
    }
    if ("([{".includes(c)) depth += 1;
    else if (")]}".includes(c)) {
      if (depth === 0) return j;
      depth -= 1;
    } else if ((c === "," || c === ";") && depth === 0) return j;
    else if ("\"'`".includes(c)) {
      let k = j + 1;
      while (k < limit && clean[k] !== c) k += clean[k] === "\\" ? 2 : 1;
      j = k;
    }
    j += 1;
  }
  return j;
}
function motionSplitArgs(s) {
  const args = [];
  let depth = 0;
  let cur = [];
  let i = 0;
  while (i < s.length) {
    const c = s[i];
    if ("\"'`".includes(c)) {
      let k = i + 1;
      while (k < s.length && s[k] !== c) k += s[k] === "\\" ? 2 : 1;
      cur.push(s.slice(i, k + 1));
      i = k + 1;
      continue;
    }
    if ("([{".includes(c)) depth += 1;
    else if (")]}".includes(c)) {
      if (depth === 0) break;
      depth -= 1;
    }
    if (c === "," && depth === 0) {
      args.push(cur.join(""));
      cur = [];
    } else cur.push(c);
    i += 1;
  }
  if (cur.join("").trim()) args.push(cur.join(""));
  return args;
}

function motionTsxFile(label, text, report) {
  const sc = motionScan(text, "tsx");
  const mk = motionMarkers(sc);
  const flag = (line, msg) => {
    const hit = motionMarkerFor(mk.marked, line);
    if (hit) report.allowed.push(`${label}:${line}: ${hit[1]}`);
    else report.findings.push(`${label}:${line}: ${msg}: ${sc.lineText(line).trim().slice(0, 100)}`);
  };
  for (const m of sc.clean.matchAll(MOTION_TSX_KEY)) {
    const valueStart = m.index + m[0].length;
    const val = sc.clean.slice(valueStart, motionValueEnd(sc.clean, valueStart, sc.qmap[m.index] ?? ""));
    for (const t of val.matchAll(MOTION_TSX_TIME)) flag(sc.lineOf(valueStart + t.index), `inline style time literal ${t[1]}${t[2]} (use TIME.f*)`);
    for (const b of val.matchAll(/cubic-bezier\s*\(|linear\s*\(|steps\s*\(/g)) flag(sc.lineOf(valueStart + b.index), "inline style hand-written easing (use an --ease-* token)");
  }
  for (const m of sc.clean.matchAll(MOTION_TIMER)) {
    const args = motionSplitArgs(sc.clean.slice(m.index + m[0].length, m.index + m[0].length + 2000));
    if (args.length >= 2 && MOTION_NUM_LIT.test(args[1]) && !MOTION_TIME_TOKEN.test(args[1]))
      flag(sc.lineOf(m.index), `${m[1]} with a numeric literal delay ${args[1].trim()} (use TIME.f*)`);
  }
  for (const [s] of mk.bare) report.findings.push(`${label}:${s}: a motion-allow marker without a reason`);
}

function motionTokenChecks() {
  const report = { findings: [], allowed: [] };
  const rel = (f) => relative(ROOT, f);
  for (const css of ["src/components/app/app-ui.css", "src/components/docs/docs.css"]) {
    motionCssFile(css, readFileSync(join(ROOT, css), "utf8"), report);
    assert(report.findings.length === 0, `motion: free duration or curve in ${css}:\n  ${report.findings.join("\n  ")}`);
  }
  const tsx = [...walk(join(ROOT, "src/components/app")), ...walk(join(ROOT, "src/components/docs"))].filter((f) => f.endsWith(".tsx"));
  assert(tsx.length > 10, "motion: expected the app and documentation TSX files");
  for (const f of tsx) motionTsxFile(rel(f), readFileSync(f, "utf8"), report);
  assert(report.findings.length === 0, `motion: free duration, delay or curve in a component:\n  ${report.findings.join("\n  ")}`);
  const dart = walk(join(ROOT, "content/flutter")).filter((f) => f.endsWith(".dart") && !f.endsWith("/astr_time.dart"));
  assert(dart.length > 10, "motion: expected the Flutter files in content/flutter");
  for (const f of dart) motionDartFile(rel(f), readFileSync(f, "utf8"), report);
  assert(report.findings.length === 0, `motion: free duration or curve in Flutter code (use AstrTime and AstrCurves):\n  ${report.findings.join("\n  ")}`);
  ok(`motion: no free duration, delay or curve in app-ui.css, docs.css, ${tsx.length} TSX files or ${dart.length} Flutter files (astr_time.dart is the token home); ${report.allowed.length} marked exception(s)`);
  for (const line of report.allowed) console.log(`     motion-allow ${line}`);
}

// Every component page needs a Timing section that holds a DocTiming, named in its meta section list.
function timingPageChecks() {
  const dir = join(ROOT, "content/components");
  const pages = readdirSync(dir).filter((f) => f.endsWith(".mdx"));
  assert(pages.length > 20, "timing: expected the component pages in content/components");
  for (const name of pages) {
    const raw = readFileSync(join(dir, name), "utf8");
    const blankOut = (m) => m.replace(/[^\n]/g, " ");
    const t = raw.replace(/```[\s\S]*?```/g, blankOut).replace(/\{\/\*[\s\S]*?\*\/\}/g, blankOut).replace(/<!--[\s\S]*?-->/g, blankOut);
    const first = t.search(/<DocSection\b/);
    const meta = first === -1 ? t : t.slice(0, first);
    assert(/export\s+const\s+meta\b/.test(meta) && /\{\s*id:\s*"timing"/.test(meta), `components/${name}: the meta section list has no entry with id "timing"`);
    const open = /<DocSection\b[^>]*\bid="timing"[^>]*>/.exec(t);
    assert(open, `components/${name}: no <DocSection id="timing">`);
    const end = t.indexOf("</DocSection>", open.index + open[0].length);
    const body = t.slice(open.index + open[0].length, end === -1 ? t.length : end);
    assert(/<DocTiming(\s|\/|>)/.test(body), `components/${name}: the Timing section holds no <DocTiming>`);
  }
  ok(`timing: ${pages.length} component pages each have a Timing section with a DocTiming`);
}

// ---------------------------------------------------------------- static ----
function staticChecks() {
  const css = readFileSync(GLOBALS);
  const sha = createHash("sha256").update(css).digest("hex");
  assert(sha === EXPECTED_SHA, `globals.css sha256 is ${sha}`);
  ok("globals.css sha256 matches the recorded original");
  assert(!existsSync(join(ROOT, "globals.css")), "website/globals.css still exists");
  ok("website/globals.css no longer exists");

  try {
    const gone = execFileSync(
      "git",
      ["rev-list", "-n", "1", "HEAD", "--", ":(top)website/globals.css"],
      { cwd: ROOT, encoding: "utf8" },
    ).trim();
    if (gone) {
      const old = execFileSync("git", ["show", `${gone}^:website/globals.css`], {
        cwd: ROOT,
        maxBuffer: 1 << 24,
      });
      assert(Buffer.compare(old, css) === 0, "globals.css differs from the original in git history");
      ok("globals.css is byte-identical to the original in git history");
    }
  } catch {
    console.log("skip original-in-history comparison (not available)");
  }

  const text = css.toString("utf8");
  const colours = (text.match(/^\s*--color-[\w-]+\s*:/gm) ?? []).length;
  assert(colours === 66, `expected 66 --color- declarations, got ${colours}`);
  const mags = (text.match(/^\s*--mag-\d+\s*:/gm) ?? []).length;
  assert(mags === 11, `expected 11 --mag- declarations, got ${mags}`);
  assert((text.match(/@utility /g) ?? []).length === 2, "expected two @utility blocks");
  assert(text.includes("@theme static"), "missing @theme static");
  ok("globals.css: 66 stops, 11 --mag steps, 2 utilities, @theme static");

  scaleChecks();
  timeChecks();
  timePortChecks();
  timeDartChecks();
  timePageChecks();
  motionTokenChecks();
  timingPageChecks();
  observingFamilyChecks();
  issVisibilityChecks();
  searchComponentChecks();
  guidanceComponentChecks();
  eventRowComponentChecks();
  eventListComponentChecks();
  forecastDayRowComponentChecks();

  for (const name of ["introduction", "colour-stops", "opacity-ladder", "gradients", "spacing", "typography", "layout", "components", "sky-science", "zone-scale", "light-pollution", "sky-brightness", "sky-states", "weather-clouds", "aurora-chance", "planets-sky", "graphs", "offline", "catalogue-paths"]) {
    const src = readFileSync(join(ROOT, `content/${name}.mdx`), "utf8");
    assert(src.includes("export const meta"), `${name}.mdx has no meta export`);
    const metaBlock = src.slice(src.indexOf("export const meta"), src.indexOf("};") + 2);
    const ids = [...metaBlock.matchAll(/id:\s*"([^"]+)"/g)].map((m) => m[1]);
    assert(ids.length > 0, `${name}.mdx meta has no sections`);
    for (const id of ids)
      assert(src.includes(`<DocSection id="${id}"`), `${name}.mdx: no <DocSection id="${id}">`);
    assert(count(src, "<CodeTabs") === 1, `${name}.mdx must have exactly one <CodeTabs>`);
    assert(src.includes("flutter={") || src.includes("second={"), `${name}.mdx <CodeTabs> has no second panel`);
  }
  ok("content/*.mdx: meta, section ids and one CodeTabs each");

  const ladder = squash(readFileSync(join(ROOT, "content/opacity-ladder.mdx"), "utf8"));
  assert(ladder.includes("10^{-0.4n/2}"), "opacity-ladder.mdx lacks 10^{-0.4n/2}");
  const grad = squash(readFileSync(join(ROOT, "content/gradients.mdx"), "utf8"));
  for (const needle of ["0.50572", "96.07995", "1.6364", "k=0.2", "^{-\\beta}", "\\beta=3", "4a"])
    assert(grad.includes(needle), `gradients.mdx lacks ${needle}`);
  const lib = readFileSync(join(ROOT, "src/lib/gradients.ts"), "utf8");
  for (const needle of ["0.50572", "96.07995", "1.6364"])
    assert(lib.includes(needle), `src/lib/gradients.ts lacks ${needle}`);
  ok("formula needles present in MDX and in code");

  const files = walk(ROOT).filter((f) => !f.endsWith("package-lock.json") && !f.endsWith("check-docs.mjs"));
  const dartFiles = files.filter((f) => f.endsWith(".dart"));
  assert(
    dartFiles.every((f) => f.includes(`${join(ROOT, "content", "flutter")}/`) || f.includes(`${join(ROOT, "content", "source")}/`)),
    "a .dart file lives outside website/content/flutter and website/content/source",
  );
  for (const name of ["astr_colors.dart", "astr_opacity.dart", "astr_gradients.dart", "astr_spacing.dart", "astr_type.dart", "astr_layout.dart", "astr_roles.dart"])
    assert(
      dartFiles.some((f) => f.endsWith(`/${name}`)),
      `content/flutter/${name} is missing`,
    );
  // Source copies must match the repository, so the code shown on the pages cannot drift.
  const src = verifySource();
  assert(src.missing.length === 0, `content/source is missing ${src.missing.join(", ")}. Run npm run sync.`);
  assert(src.differing.length === 0, `content/source differs from the repository: ${src.differing.join(", ")}. Run npm run sync.`);
  // Satoshi may not be redistributed (ITF Free Font License), so no font file may be tracked by git.
  try {
    const tracked = execFileSync("git", ["ls-files", "-z", ":(top)assets/fonts", ":(top)website/src/fonts"], { cwd: ROOT, encoding: "utf8" })
      .split("\0")
      .filter((f) => /satoshi/i.test(f));
    assert(tracked.length === 0, `Satoshi font files are tracked by git (the licence forbids redistribution): ${tracked.join(", ")}`);
    ok("no Satoshi font files are tracked by git");
  } catch (err) {
    if (err?.status === undefined) throw err;
    console.log("skip tracked-font check (git not available)");
  }
  ok(`${src.checked} source copies match the repository (${src.skipped} originals not present)`);

  const impact = JSON.parse(readFileSync(join(ROOT, "content/data/zone-impact.json"), "utf8"));
  const cells = impact.matrix.flat().reduce((a, b) => a + b, 0);
  assert(cells === impact.records && impact.records === 37528537, "zone-impact.json does not sum to 37,528,537 records");
  const unchanged = impact.matrix.reduce((n, row, i) => n + row[i], 0);
  assert(Math.abs((impact.records - unchanged) / impact.records - 0.1363) < 0.0005, "zone-impact.json: the share of cells that change zone drifted from 13.6%");
  const valid = JSON.parse(readFileSync(join(ROOT, "content/data/validation-25.json"), "utf8"));
  assert(valid.rows.length === 25 && valid.rows.filter((r) => r.expected === r.got).length === 22, "validation-25.json must be 25 rows with 22 matches");
  ok("content/data: zone impact sums to its record count, validation set is 25 places with 22 matches");

  // Phase 14 release data: reduced copies of committed reports, each with its provenance and SHA-256.
  // When the repository's originals are present, the recorded hashes must still be theirs.
  const repoSha = (path) => {
    const original = join(ROOT, "..", path);
    return existsSync(original) ? createHash("sha256").update(readFileSync(original)).digest("hex") : null;
  };
  // The live release's zone at the 25 reference places (owner direction 2026-12-11): a reduced copy of recheck-25.json.
  const places = JSON.parse(readFileSync(join(ROOT, "content/data/zone-places-25.json"), "utf8"));
  assert(JSON.stringify(Object.keys(places).sort()) === JSON.stringify(["matchRadiusKm", "provenance", "release", "rows", "source"]), "zone-places-25.json: the key set must be provenance, source, release, matchRadiusKm, rows");
  assert(/^[0-9a-f]{64}$/.test(places.source.sha256) && places.provenance.includes(places.source.path) && places.provenance.includes(places.source.sha256), "zone-places-25.json: provenance does not name its source by path and SHA-256");
  const placesOriginal = join(ROOT, "..", places.source.path);
  const placesRepo = existsSync(join(ROOT, "..", "docs/data/zones"));
  if (placesRepo) {
    const now = repoSha(places.source.path);
    assert(now !== null, `zone-places-25.json: ${places.source.path} is missing from the repository`);
    assert(now === places.source.sha256, `zone-places-25.json: ${places.source.path} no longer has the recorded SHA-256`);
  }
  assert(places.rows.length === 25, "zone-places-25.json must have 25 rows");
  assert(places.rows.every((r) => (r.zone === null) === (r.coverage === "outside")), "zone-places-25.json: zone must be null exactly when the place is outside the coverage");
  if (existsSync(placesOriginal)) {
    const original = JSON.parse(readFileSync(placesOriginal, "utf8"));
    assert(original.rows.length === places.rows.length, `zone-places-25.json: ${places.source.path} has a different number of rows`);
    places.rows.forEach((r, i) => {
      const o = original.rows[i];
      const live = o?.releases?.[places.release];
      assert(o?.name === r.name && live !== undefined, `zone-places-25.json: row ${i + 1} (${r.name}) does not match ${places.source.path}`);
      assert(r.zone === (live.coverage === "outside" ? null : live.ladderZone), `zone-places-25.json: ${r.name} zone ${r.zone} differs from the ${places.release} ladder zone in ${places.source.path}`);
    });
  }
  ok(`content/data: zone places are 25 rows of ${places.release}, zone null only outside the coverage, provenance hash matches${placesRepo ? "" : " (originals not present)"}`);

  // The live release's measured accuracy (owner direction 2026-12-11): a reduced copy of committed evidence.
  // In a full checkout every named original must exist and still hash to the recorded value, so a moved file fails.
  const acc = JSON.parse(readFileSync(join(ROOT, "content/data/zone-accuracy.json"), "utf8"));
  assert(JSON.stringify(Object.keys(acc).sort()) === JSON.stringify(["accuracy", "bands", "provenance", "referenceAtmosphere", "release", "sources", "stations"]), "zone-accuracy.json: the key set must be provenance, sources, release, stations, accuracy, bands, referenceAtmosphere");
  assert(acc.sources.evaluation && acc.sources.feasibility, "zone-accuracy.json: sources must name the evaluation and the feasibility report");
  const accRepo = existsSync(join(ROOT, "..", "docs/data/zones"));
  for (const [key, src] of Object.entries(acc.sources)) {
    assert(/^[0-9a-f]{64}$/.test(src.sha256) && acc.provenance.includes(src.path) && acc.provenance.includes(src.sha256), `zone-accuracy.json: provenance does not name ${key} by path and SHA-256`);
    if (!accRepo) continue;
    const now = repoSha(src.path);
    assert(now !== null, `zone-accuracy.json: ${src.path} is missing from the repository`);
    assert(now === src.sha256, `zone-accuracy.json: ${src.path} no longer has the recorded SHA-256`);
  }
  assert(acc.bands.rows.reduce((n, b) => n + b.stations, 0) === acc.bands.stations, "zone-accuracy.json: band stations must sum to the station count");
  assert(acc.bands.rows.every((b) => b.status === "measured" || b.status === "not validated"), "zone-accuracy.json: a band status is measured or not validated");
  assert(acc.accuracy.n === acc.bands.rows.filter((b) => b.status === "measured").reduce((n, b) => n + b.stations, 0), "zone-accuracy.json: accuracy.n must equal the stations in measured bands");
  assert(acc.stations.total === acc.bands.stations, "zone-accuracy.json: the scored station count and the band station count differ");
  const measures = acc.accuracy.rows.map((row) => row.measure);
  assert(measures.length === 5 && ["bias", "mae", "rmse", "exact", "withinOne"].every((m) => measures.filter((x) => x === m).length === 1), "zone-accuracy.json: bias, mae, rmse, exact and withinOne must each appear once");
  const wrangler = join(ROOT, "..", "cloudflare/wrangler.toml");
  if (existsSync(wrangler)) {
    const active = /^ACTIVE_RELEASE\s*=\s*"([^"]+)"/m.exec(readFileSync(wrangler, "utf8"))?.[1];
    assert(acc.release === active, `zone-accuracy.json: release ${acc.release} is not ACTIVE_RELEASE (${active}) in cloudflare/wrangler.toml`);
  }
  ok(`content/data: zone accuracy adds up (${acc.accuracy.n} stations in measured bands), provenance hashes match${accRepo ? "" : " (originals not present)"}`);

  // Zone pages state what is live; the journey stays in the committed evidence (owner direction 2026-12-11).
  const JOURNEY_MARKERS = ["preregistration", "not adopted", "adoption", "ten-zone", "calibrated chain", "calibrated kernel", "calibrated candidate", "historical", "supersede", "2026-06-14", "D-04", "held-out", "phase 14"];
  const RELEASE_MARKERS = ["previous release", "legacy-unversioned"];
  const JOURNEY_SCAN = [
    ["zone-scale", [...JOURNEY_MARKERS, ...RELEASE_MARKERS]],
    ["offline", JOURNEY_MARKERS],
    ["light-pollution", [...JOURNEY_MARKERS, ...RELEASE_MARKERS]],
  ];
  for (const [page, markers] of JOURNEY_SCAN) {
    const text = readFileSync(join(ROOT, `content/${page}.mdx`), "utf8").toLowerCase();
    const hits = markers.filter((m) => text.includes(m.toLowerCase()));
    assert(hits.length === 0, `${page}.mdx narrates history (${hits.join(", ")}); state what is live`);
  }
  ok(`journey markers: none in ${JOURNEY_SCAN.map(([page]) => `${page}.mdx`).join(", ")}`);

  const skyVec = JSON.parse(readFileSync(join(ROOT, "content/source/test/fixtures/astr_sky_model.vectors.json"), "utf8"));
  assert(skyVec.anchor.v === 19.855, "the moonlight anchor value must be 19.855");
  const zoneVec = JSON.parse(readFileSync(join(ROOT, "content/source/test/fixtures/astr_zone_scale.vectors.json"), "utf8"));
  assert(JSON.stringify(zoneVec.edges) === JSON.stringify([0.32, 0.64, 1.28, 2.56, 5.12, 10.24, 20.48, 40.96]), "zone vector edges are not the doubling ladder from 0.32");
  const pyConst = (name) => Number(new RegExp(`^${name}\\s*=\\s*([\\d.]+)`, "m").exec(readFileSync(join(ROOT, "content/source/scripts/apply_skyglow.py"), "utf8"))?.[1]);
  assert(pyConst("SCATTER_FRACTION") === 0.12 && pyConst("MAX_RADIUS_KM") === 80, "apply_skyglow.py constants changed: re-check the light-pollution page's prose about the 0.12 default and the 80 km radius");
  ok("vectors: moonlight anchor 19.855, zone ladder edges, skyglow constants the prose depends on");

  for (const f of files.filter((f) => /\/(src|content)\//.test(f) && !f.includes("/content/source/"))) {
    const hit = readFileSync(f, "utf8").match(/sepcare|clinical|infant/i);
    assert(!hit, `forbidden residue "${hit?.[0]}" in ${relative(ROOT, f)}`);
  }
  ok("Dart files confined to content/flutter, no sepcare residue");
}

// ------------------------------------------------------------------ http ----
async function waitFor(base, child, log) {
  const deadline = Date.now() + 90_000;
  while (Date.now() < deadline) {
    if (child.exitCode !== null) fail(`server exited early (${child.exitCode})\n${log.join("")}`);
    try {
      const res = await fetch(`${base}/`);
      if (res.status === 200) return;
    } catch {
      /* not up yet */
    }
    await new Promise((r) => setTimeout(r, 500));
  }
  fail(`server did not become ready within 90 s\n${log.join("")}`);
}

function checkPage(path, html) {
  const where = `${path}`;
  // The legal pages are prose with no code, so they have no code tabs; every other page must.
  const LEGAL = ["/privacy", "/terms", "/accreditation"];
  for (const needle of ["Skip to content", ...(LEGAL.includes(path) ? [] : ['role="tablist"']), "<dialog", "On this page"])
    assert(html.includes(needle), `${where}: missing "${needle}"`);
  for (const bad of ["Application error", "NEXT_NOT_FOUND", "Unhandled Runtime Error", "Minified React error"])
    assert(!html.includes(bad), `${where}: contains "${bad}"`);

  const sidebar = /<aside class="docs-sidebar">([\s\S]*?)<\/aside>/.exec(html)?.[1] ?? "";
  assert(sidebar, `${where}: no sidebar`);
  assert(count(sidebar, "<a ") === 1 + LABELS.length, `${where}: sidebar must have the brand link plus ${LABELS.length} page links`);
  // The top bar is the phone header only: hidden by default, shown inside the narrow container (docs-mobile.css).
  assert(html.includes('class="docs-header"'), `${where}: phone header (docs-header) missing`);
  assert(html.includes("astr-icon"), `${where}: Astr app icon missing`);
  for (const label of LABELS) assert(sidebar.includes(label), `${where}: sidebar lacks ${label}`);
  for (const old of ["Foundations", "Getting started", "Examples"])
    assert(!sidebar.includes(old), `${where}: sidebar contains old template label ${old}`);

  if (path === "/colour-stops") {
    assert(count(html, 'class="docs-color-chip"') === 66, `${where}: expected 66 chips`);
    assert(html.includes("#a6ee8e"), `${where}: missing #a6ee8e`);
  }
  if (path === "/opacity-ladder") {
    assert(html.includes('class="katex"'), `${where}: no KaTeX output`);
    assert(html.includes("--mag-10"), `${where}: missing --mag-10`);
  }
  if (path === "/gradients") {
    assert(html.includes('class="katex"'), `${where}: no KaTeX output`);
    assert(html.includes("gradient-extinction") && html.includes("gradient-moffat"), `${where}: gradient utilities missing`);
    assert(count(html, "<option") >= 132, `${where}: expected at least 132 options`);
    assert(html.includes("0.50572"), `${where}: Kasten-Young constant missing from TeX`);
  }
  if (path === "/spacing") {
    assert(html.includes('class="katex"'), `${where}: no KaTeX output`);
    assert(html.includes("docs-spiral-curve"), `${where}: spiral missing`);
    assert(count(html, "--spacing-f") >= 11, `${where}: spacing tokens missing`);
  }
  if (path === "/typography") {
    assert(html.includes('class="katex"'), `${where}: no KaTeX output`);
    assert(count(html, 'class="docs-typerow"') === 9, `${where}: expected nine type rows`);
  }
  if (path === "/layout") {
    assert(html.includes('class="katex"'), `${where}: no KaTeX output`);
    assert(html.includes("docs-panes"), `${where}: pane diagram missing`);
  }
  if (path === "/time") {
    assert(html.includes('class="katex"'), `${where}: no KaTeX output`);
    assert(html.includes("--time-f144") && html.includes("1728"), `${where}: the duration ladder is missing`);
    assert(html.includes("1.034"), `${where}: the computed speed ratio is missing`);
  }
  if (path === "/zone-scale") {
    assert(html.includes("docs-vectorstatus"), `${where}: vector status line missing`);
    assert(html.includes("40.96") && html.includes("docs-readoutgrid"), `${where}: ladder table or calculator missing`);
    assert(html.includes("astr_zone.py"), `${where}: the Python source is not shown`);
  }
  if (path === "/light-pollution") {
    assert(html.includes("create_scatter_kernel") && html.includes("handleZoneLookup"), `${where}: source excerpts missing`);
    assert(count(html, "<tr>") >= 40, `${where}: tables look empty`);
  }
  if (path === "/sky-brightness") {
    assert(html.includes("19.855"), `${where}: anchor value missing`);
    assert(html.includes("moon_brightness_v"), `${where}: Python source excerpt missing`);
  }
  if (path === "/sky-states") {
    assert(html.includes("docs-readoutgrid") && html.includes("best_window"), `${where}: calculator or source excerpt missing`);
  }
  if (path === "/") {
    assert(count(html, 'class="docs-bento-tile"') === 6, `${where}: bento must have six tiles`);
    assert(html.includes("cdn.jsdelivr.net") || process.env.NEXT_PUBLIC_ASTR_IMAGE_BASE, `${where}: bento images are not served from jsDelivr`);
  }
}

function chromeConsoleCheck(url) {
  const chrome = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome";
  if (!existsSync(chrome)) return false;
  const res = spawnSync(
    chrome,
    ["--headless=new", "--disable-gpu", "--enable-logging=stderr", "--v=0", "--virtual-time-budget=5000", "--dump-dom", url],
    { encoding: "utf8", timeout: 30_000, maxBuffer: 1 << 26 },
  );
  const bad = (res.stderr ?? "")
    .split("\n")
    .filter((l) => /CONSOLE/.test(l) && /error|hydration/i.test(l));
  assert(bad.length === 0, `browser console errors at ${url}:\n${bad.join("\n")}`);
  return true;
}

async function httpChecks(mode) {
  const port = mode === "prod" ? 3107 : 3108;
  const args = mode === "prod" ? ["start", "-p", String(port)] : ["dev", "-p", String(port)];
  if (mode === "prod") assert(existsSync(join(ROOT, ".next/BUILD_ID")), "run `npm run build` before --http prod");
  const base = `http://127.0.0.1:${port}`;
  const log = [];
  const child = spawn(process.execPath, [join(ROOT, "node_modules/next/dist/bin/next"), ...args], {
    cwd: ROOT,
    detached: true,
    env: { ...process.env, NEXT_TELEMETRY_DISABLED: "1", FORCE_COLOR: "0" },
  });
  child.stdout.on("data", (d) => log.push(d.toString()));
  child.stderr.on("data", (d) => log.push(d.toString()));

  let chromeRan = false;
  try {
    await waitFor(base, child, log);
    for (const path of PAGES) {
      const res = await fetch(base + path);
      assert(res.status === 200, `${path}: status ${res.status}`);
      checkPage(path, await res.text());
    }
    const icon = await fetch(`${base}/icon.png`);
    assert(icon.status === 200, `/icon.png: status ${icon.status}`);
    ok(`${mode}: all pages return 200 with the expected content, icon.png is 200`);

    for (const path of PAGES) chromeRan = chromeConsoleCheck(base + path) || chromeRan;
    if (chromeRan) ok(`${mode}: headless Chrome console is clean`);
    else console.log(`skip ${mode}: Chrome not installed, console check skipped`);

    await new Promise((r) => setTimeout(r, 500));
    const noise = /telemetry|attention: next\.js now collects/i;
    const bad = log
      .join("")
      .split("\n")
      .filter((l) => !noise.test(l) && /error|⨯|failed to compile|module not found|hydration/i.test(l));
    assert(bad.length === 0, `${mode} server log has errors:\n${bad.join("\n")}`);
    ok(`${mode}: server log is clean`);
  } finally {
    try {
      process.kill(-child.pid, "SIGTERM");
    } catch {
      /* already gone */
    }
    await new Promise((r) => setTimeout(r, 1500));
    try {
      process.kill(-child.pid, "SIGKILL");
    } catch {
      /* already gone */
    }
  }
}

const args = process.argv.slice(2);
const httpIdx = args.indexOf("--http");
if (httpIdx === -1) {
  staticChecks();
} else {
  const mode = args[httpIdx + 1];
  assert(mode === "prod" || mode === "dev", "usage: --http prod|dev");
  await httpChecks(mode);
}
process.exit(0);

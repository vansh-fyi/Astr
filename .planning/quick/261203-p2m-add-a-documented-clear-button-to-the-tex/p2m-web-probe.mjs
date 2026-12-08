// Probe for quick task 261203-p2m: the Text field's clear button on /components/text-field and in the docs search,
// at 1440 and 520 wide. Starts its own `next start -p 3111` (the owner's :3000 is left alone), drives headless Chrome
// over the DevTools protocol, prints PASS or FAIL per assertion, writes screenshots to ./shots and exits non-zero on
// any FAIL. Uncommitted (.planning is not committed). Needs a prior `npm run build` in website/.
import { spawn } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO = join(HERE, "../../..");
const SITE = join(REPO, "website");
const SHOTS = join(HERE, "shots");
const PORT = 3111;
const DEBUG_PORT = 9333;
const BASE = `http://127.0.0.1:${PORT}`;
const CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome";
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

let failures = 0;
function check(cond, message) {
  console.log(`${cond ? "PASS" : "FAIL"} ${message}`);
  if (!cond) failures++;
}

async function waitFor(url, tries = 120) {
  for (let i = 0; i < tries; i++) {
    try {
      const res = await fetch(url);
      if (res.ok) return res;
    } catch {
      /* not up yet */
    }
    await sleep(500);
  }
  throw new Error(`${url} did not answer`);
}

function killGroup(child) {
  try {
    process.kill(-child.pid, "SIGTERM");
  } catch {
    /* already gone */
  }
}

/** A minimal DevTools protocol client over Node's global WebSocket. */
async function connect(wsUrl) {
  const ws = new WebSocket(wsUrl);
  await new Promise((resolve, reject) => {
    ws.onopen = resolve;
    ws.onerror = reject;
  });
  let next = 0;
  const pending = new Map();
  const listeners = [];
  ws.onmessage = (msg) => {
    const data = JSON.parse(typeof msg.data === "string" ? msg.data : msg.data.toString());
    if (data.id !== undefined && pending.has(data.id)) {
      const { resolve, reject } = pending.get(data.id);
      pending.delete(data.id);
      if (data.error) reject(new Error(`${data.error.message}`));
      else resolve(data.result);
    } else if (data.method) {
      for (const l of [...listeners]) l(data);
    }
  };
  const send = (method, params = {}) =>
    new Promise((resolve, reject) => {
      const id = ++next;
      pending.set(id, { resolve, reject });
      ws.send(JSON.stringify({ id, method, params }));
    });
  const once = (method) =>
    new Promise((resolve) => {
      const l = (data) => {
        if (data.method === method) {
          listeners.splice(listeners.indexOf(l), 1);
          resolve(data.params);
        }
      };
      listeners.push(l);
    });
  return { send, once, close: () => ws.close() };
}

async function main() {
  mkdirSync(SHOTS, { recursive: true });
  const server = spawn(process.execPath, [join(SITE, "node_modules/next/dist/bin/next"), "start", "-p", String(PORT)], {
    cwd: SITE,
    detached: true,
    stdio: "ignore",
    env: { ...process.env, NEXT_TELEMETRY_DISABLED: "1" },
  });
  const profile = mkdtempSync(join(tmpdir(), "p2m-chrome-"));
  let chrome;
  try {
    await waitFor(`${BASE}/`);
    chrome = spawn(
      CHROME,
      ["--headless=new", "--disable-gpu", "--hide-scrollbars", `--remote-debugging-port=${DEBUG_PORT}`, `--user-data-dir=${profile}`, "--no-first-run", "about:blank"],
      { detached: true, stdio: "ignore" },
    );
    const list = await (await waitFor(`http://127.0.0.1:${DEBUG_PORT}/json/list`)).json();
    const page = list.find((t) => t.type === "page");
    const cdp = await connect(page.webSocketDebuggerUrl);
    await cdp.send("Page.enable");
    await cdp.send("Runtime.enable");

    const evaluate = async (expression) => {
      const r = await cdp.send("Runtime.evaluate", { expression, returnByValue: true, awaitPromise: true });
      if (r.exceptionDetails) throw new Error(`${expression}: ${r.exceptionDetails.exception?.description ?? r.exceptionDetails.text}`);
      return r.result.value;
    };
    const navigate = async (path) => {
      const loaded = cdp.once("Page.loadEventFired");
      await cdp.send("Page.navigate", { url: BASE + path });
      await loaded;
      await sleep(2000); // hydration and fonts
    };
    const click = async (x, y) => {
      await cdp.send("Input.dispatchMouseEvent", { type: "mouseMoved", x, y });
      await cdp.send("Input.dispatchMouseEvent", { type: "mousePressed", x, y, button: "left", clickCount: 1 });
      await cdp.send("Input.dispatchMouseEvent", { type: "mouseReleased", x, y, button: "left", clickCount: 1 });
      await sleep(300);
    };
    const escape = async () => {
      const key = { key: "Escape", code: "Escape", windowsVirtualKeyCode: 27, nativeVirtualKeyCode: 27 };
      await cdp.send("Input.dispatchKeyEvent", { type: "rawKeyDown", ...key });
      await cdp.send("Input.dispatchKeyEvent", { type: "keyUp", ...key });
      await sleep(300);
    };
    const type = async (text) => {
      await cdp.send("Input.insertText", { text });
      await sleep(300);
    };
    const shot = async (name) => {
      const { data } = await cdp.send("Page.captureScreenshot", { format: "png" });
      writeFileSync(join(SHOTS, name), Buffer.from(data, "base64"));
      console.log(`shot ${name}`);
    };
    /** Centre of the element `selectorExpr` evaluates to, after scrolling it into view. */
    const centre = async (elementExpr) =>
      evaluate(`(() => { const el = ${elementExpr}; el.scrollIntoView({ block: "center" }); const r = el.getBoundingClientRect(); return { x: r.left + r.width / 2, y: r.top + r.height / 2, w: r.width, h: r.height }; })()`);
    const f21 = async () =>
      evaluate(`(() => { const d = document.createElement("div"); d.style.height = "var(--spacing-f21)"; document.body.append(d); const h = d.getBoundingClientRect().height; d.remove(); return h; })()`);

    for (const width of [1440, 520]) {
      await cdp.send("Emulation.setDeviceMetricsOverride", { width, height: 900, deviceScaleFactor: 2, mobile: false });

      // /components/text-field: the preview's clearable "Search objects" field.
      await navigate("/components/text-field");
      const fieldExpr = `(() => { const l = [...document.querySelectorAll("label")].find((x) => x.textContent === "Search objects"); return document.getElementById(l.htmlFor); })()`;
      const clearExpr = `${fieldExpr}.closest(".app-field-control").querySelector('button[aria-label="Clear"]')`;
      const state = () =>
        evaluate(`(() => { const i = ${fieldExpr}; const b = ${clearExpr}; return { value: i.value, hasClear: !!b, inLabel: b ? !!b.closest("label") : null, labels: [...i.labels].map((l) => l.textContent), focused: document.activeElement === i, height: i.closest(".app-field-control").getBoundingClientRect().height }; })()`);
      let s = await state();
      check(s.hasClear && s.value === "Jupiter", `${width} text-field: preview holds "Jupiter" with a button named Clear`);
      check(s.inLabel === false, `${width} text-field: the Clear button is not inside a <label>`);
      check(s.labels.length === 1 && s.labels[0] === "Search objects", `${width} text-field: the input's label is "Search objects" only (${JSON.stringify(s.labels)})`);
      const withTile = s.height;
      await centre(clearExpr);
      await shot(`text-field-${width}.png`);

      const tile = await centre(clearExpr);
      check(Math.round(tile.w) === 34 && Math.round(tile.h) === 34, `${width} text-field: the tile is drawn 34 by 34 (${tile.w} x ${tile.h})`);
      await click(tile.x, tile.y);
      s = await state();
      check(s.value === "" && !s.hasClear && s.focused, `${width} text-field: a click on the tile empties the field, removes Clear, keeps focus`);
      check(s.height === withTile, `${width} text-field: control height ${s.height} equals ${withTile} with the tile`);

      await type("M31");
      s = await state();
      check(s.value === "M31" && s.hasClear, `${width} text-field: typing M31 brings Clear back`);
      const t2 = await centre(clearExpr);
      const down = await f21();
      await click(t2.x, t2.y + down);
      s = await state();
      check(s.value === "" && !s.hasClear && s.focused, `${width} text-field: a click in the 55 area outside the 34 tile (centre + ${down} down) clears and keeps focus`);

      await type("M31");
      await escape();
      s = await state();
      check(s.value === "" && !s.hasClear && s.focused, `${width} text-field: Escape empties the field and keeps focus`);

      // Docs search.
      await navigate("/components/text-field");
      if (width === 1440) {
        const input = `document.querySelector(".docs-sidebar .docs-search input")`;
        const c = await centre(input);
        await click(c.x, c.y);
        await type("tile");
        const r = await evaluate(`(() => { const i = ${input}; const b = i.closest(".app-field-control").querySelector('button[aria-label="Clear"]'); return { value: i.value, hasClear: !!b, tileClass: b ? b.className : "" }; })()`);
        check(r.value === "tile" && r.hasClear && r.tileClass.includes("app-tile") && r.tileClass.includes("is-sm"), `1440 docs search: typing "tile" shows the Clear tile (${r.tileClass})`);
        await shot("search-1440.png");
        await escape();
        const e = await evaluate(`(() => { const i = ${input}; return { value: i.value, focused: document.activeElement === i }; })()`);
        check(e.value === "" && e.focused, "1440 docs search: Escape empties the query and keeps focus");
      } else {
        const opener = `document.querySelector('[aria-controls="docs-menu"]')`;
        const o = await centre(opener);
        await click(o.x, o.y);
        await sleep(700);
        const open = await evaluate(`!document.getElementById("docs-menu").hidden`);
        check(open, "520 docs menu: the menu tile opens the menu");
        const input = `document.querySelector("#docs-menu .docs-search input")`;
        const c = await evaluate(`(() => { const r = ${input}.getBoundingClientRect(); return { x: r.left + r.width / 2, y: r.top + r.height / 2 }; })()`);
        await click(c.x, c.y);
        await type("tile");
        const r = await evaluate(`(() => { const i = ${input}; const b = i.closest(".app-field-control").querySelector('button[aria-label="Clear"]'); return { value: i.value, hasClear: !!b, tileClass: b ? b.className : "" }; })()`);
        check(r.value === "tile" && r.hasClear && r.tileClass.includes("is-sm"), `520 docs menu search: typing "tile" shows the Clear tile (${r.tileClass})`);
        await sleep(500);
        await shot("search-520.png");
        await escape();
        const e = await evaluate(`(() => { const i = ${input}; return { value: i.value, open: !document.getElementById("docs-menu").hidden }; })()`);
        check(e.value === "" && e.open, "520 docs menu search: Escape empties the query and the menu stays open");
        await escape();
        await sleep(700);
        const closed = await evaluate(`document.getElementById("docs-menu").hidden`);
        check(closed, "520 docs menu search: Escape on the empty field closes the menu (#docs-menu hidden)");
      }
    }
    cdp.close();
  } finally {
    if (chrome) killGroup(chrome);
    killGroup(server);
    await sleep(1500);
    try {
      process.kill(-server.pid, "SIGKILL");
    } catch {
      /* already gone */
    }
    rmSync(profile, { recursive: true, force: true });
  }
  console.log(failures ? `${failures} FAIL` : "all PASS");
  process.exit(failures ? 1 : 0);
}

main().catch((error) => {
  console.error(`FAIL probe error: ${error.message}`);
  process.exit(1);
});

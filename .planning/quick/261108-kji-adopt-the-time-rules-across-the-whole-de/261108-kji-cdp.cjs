#!/usr/bin/env node
// Headless Chrome over the DevTools protocol for quick task 261108-kji (planning only, never committed).
//
//   node 261108-kji-cdp.cjs shot <url> <out-prefix> --width N [--slice-height H] [--height H] [--reduced-motion] [--wait ms]
//   node 261108-kji-cdp.cjs eval <url> <js-expression-or-file> --width N [--height H] [--reduced-motion] [--wait ms]
//
// shot: viewport-sized slices of the whole page as <out-prefix>-<n>.png (full-page capture with a clip), prints
//       "width=N height=H slices=K". If the document does not scroll but one inner element does, the page height is
//       that element's content height (the docs shell scrolls inside a fixed viewport) and the viewport is made as
//       tall as the content for the capture.
// eval: evaluates in the page (top-level await allowed, promises are awaited) and prints the JSON result.
//
// Safety: only the hosts localhost and 127.0.0.1 are accepted (checked before Chrome starts), and every request the
// page makes is intercepted: anything that is not a GET to localhost / 127.0.0.1 (or a data: / blob: URL) is failed,
// so no request leaves the machine and nothing but GETs reach the owner's server. Only the Chrome process this script
// started (its own process group) is closed, and its temporary profile directory is removed, on every exit path.
// Node's global WebSocket is used; there is no dependency.
"use strict";

const fs = require("fs");
const os = require("os");
const path = require("path");
const { spawn } = require("child_process");

const CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome";
const ALLOWED_HOSTS = new Set(["localhost", "127.0.0.1"]);

function die(msg, code = 1) {
  process.stderr.write(msg + "\n");
  process.exit(code);
}

function parseArgs(argv) {
  const pos = [];
  const opt = {};
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === "--reduced-motion") opt.reducedMotion = true;
    else if (a === "--width" || a === "--slice-height" || a === "--height" || a === "--wait") {
      opt[a.slice(2)] = Number(argv[++i]);
      if (!Number.isFinite(opt[a.slice(2)]) || opt[a.slice(2)] < 0) die("bad value for " + a, 2);
    } else if (a.startsWith("--")) die("unknown option " + a, 2);
    else pos.push(a);
  }
  return { pos, opt };
}

function checkUrl(raw) {
  let u;
  try {
    u = new URL(raw);
  } catch (e) {
    die("not a URL: " + raw, 2);
  }
  if (u.protocol !== "http:" && u.protocol !== "https:") die("refused: only http(s) URLs on localhost are accepted", 2);
  if (!ALLOWED_HOSTS.has(u.hostname)) die("refused: host " + u.hostname + " is not localhost or 127.0.0.1", 2);
  return u.toString();
}

function allowedRequest(url, method) {
  if (/^(data|blob|about):/i.test(url)) return true;
  let u;
  try {
    u = new URL(url);
  } catch (e) {
    return false;
  }
  return (u.protocol === "http:" || u.protocol === "https:") && ALLOWED_HOSTS.has(u.hostname) && method === "GET";
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

// ------------------------------------------------------------------ chrome lifecycle

let chrome = null;
let profile = null;
let cleaned = false;

function cleanupSync() {
  if (cleaned) return;
  cleaned = true;
  if (chrome && chrome.pid) {
    try {
      process.kill(-chrome.pid, "SIGKILL"); // our own process group only
    } catch (e) {
      try {
        process.kill(chrome.pid, "SIGKILL");
      } catch (e2) {
        /* already gone */
      }
    }
  }
  if (profile && path.basename(profile).startsWith("astr-kji-cdp-") && path.dirname(profile) === os.tmpdir()) {
    for (let i = 0; i < 20; i++) {
      try {
        fs.rmSync(profile, { recursive: true, force: true });
        if (!fs.existsSync(profile)) break;
      } catch (e) {
        /* retry while Chrome releases files */
      }
      Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 100);
    }
  }
}

process.on("exit", cleanupSync);
for (const sig of ["SIGINT", "SIGTERM", "SIGHUP"]) {
  process.on(sig, () => {
    cleanupSync();
    process.exit(130);
  });
}
process.on("uncaughtException", (e) => {
  process.stderr.write("error: " + (e && e.stack ? e.stack : e) + "\n");
  cleanupSync();
  process.exit(1);
});
process.on("unhandledRejection", (e) => {
  process.stderr.write("error: " + (e && e.stack ? e.stack : e) + "\n");
  cleanupSync();
  process.exit(1);
});

async function startChrome(width, height) {
  if (!fs.existsSync(CHROME)) die("Chrome not found at " + CHROME);
  profile = fs.mkdtempSync(path.join(os.tmpdir(), "astr-kji-cdp-"));
  chrome = spawn(
    CHROME,
    [
      "--headless=new",
      "--remote-debugging-port=0",
      "--remote-debugging-address=127.0.0.1",
      "--user-data-dir=" + profile,
      "--no-first-run",
      "--no-default-browser-check",
      "--disable-background-networking",
      "--disable-component-update",
      "--disable-sync",
      "--disable-extensions",
      "--hide-scrollbars",
      "--force-color-profile=srgb",
      "--window-size=" + width + "," + height,
      "about:blank",
    ],
    { stdio: ["ignore", "ignore", "ignore"], detached: true },
  );
  chrome.on("error", (e) => die("could not start Chrome: " + e.message));
  const portFile = path.join(profile, "DevToolsActivePort");
  for (let i = 0; i < 150; i++) {
    if (fs.existsSync(portFile)) {
      const lines = fs.readFileSync(portFile, "utf8").split("\n");
      if (lines[0] && lines[1]) return Number(lines[0]);
    }
    await sleep(100);
  }
  die("Chrome did not publish DevToolsActivePort");
}

// ------------------------------------------------------------------ protocol client

class Cdp {
  constructor(ws) {
    this.ws = ws;
    this.id = 0;
    this.pending = new Map();
    this.handlers = new Map();
    ws.addEventListener("message", (ev) => {
      const msg = JSON.parse(typeof ev.data === "string" ? ev.data : Buffer.from(ev.data).toString("utf8"));
      if (msg.id && this.pending.has(msg.id)) {
        const { resolve, reject, method } = this.pending.get(msg.id);
        this.pending.delete(msg.id);
        if (msg.error) reject(new Error(method + ": " + msg.error.message));
        else resolve(msg.result);
      } else if (msg.method) {
        for (const h of this.handlers.get(msg.method) || []) h(msg.params || {});
      }
    });
  }
  static async connect(url) {
    const ws = new WebSocket(url);
    await new Promise((resolve, reject) => {
      ws.addEventListener("open", resolve, { once: true });
      ws.addEventListener("error", () => reject(new Error("DevTools socket failed")), { once: true });
    });
    return new Cdp(ws);
  }
  send(method, params = {}) {
    const id = ++this.id;
    return new Promise((resolve, reject) => {
      this.pending.set(id, { resolve, reject, method });
      this.ws.send(JSON.stringify({ id, method, params }));
    });
  }
  on(method, fn) {
    if (!this.handlers.has(method)) this.handlers.set(method, []);
    this.handlers.get(method).push(fn);
  }
}

async function openPage(width, height, opt) {
  const port = await startChrome(width, height);
  let target = null;
  for (let i = 0; i < 100 && !target; i++) {
    try {
      const list = await (await fetch("http://127.0.0.1:" + port + "/json/list")).json();
      target = list.find((t) => t.type === "page");
    } catch (e) {
      /* not ready */
    }
    if (!target) await sleep(100);
  }
  if (!target) die("no page target");
  const cdp = await Cdp.connect(target.webSocketDebuggerUrl);
  const state = { blocked: 0, blockedList: [], inflight: new Map(), lastActivity: Date.now() };
  cdp.on("Fetch.requestPaused", (p) => {
    if (allowedRequest(p.request.url, p.request.method)) {
      cdp.send("Fetch.continueRequest", { requestId: p.requestId }).catch(() => {});
    } else {
      state.blocked++;
      if (state.blockedList.length < 8) state.blockedList.push(p.request.method + " " + p.request.url.slice(0, 120));
      cdp.send("Fetch.failRequest", { requestId: p.requestId, errorReason: "BlockedByClient" }).catch(() => {});
    }
  });
  cdp.on("Network.requestWillBeSent", (p) => {
    if (p.type === "EventSource" || p.type === "WebSocket" || /hmr|__nextjs/i.test(p.request.url)) return;
    state.inflight.set(p.requestId, p.request.url);
    state.lastActivity = Date.now();
  });
  for (const ev of ["Network.loadingFinished", "Network.loadingFailed"]) {
    cdp.on(ev, (p) => {
      state.inflight.delete(p.requestId);
      state.lastActivity = Date.now();
    });
  }
  await cdp.send("Page.enable");
  await cdp.send("Runtime.enable");
  await cdp.send("Network.enable");
  await cdp.send("Fetch.enable", { patterns: [{ urlPattern: "*" }] });
  await cdp.send("Emulation.setDeviceMetricsOverride", { width, height, deviceScaleFactor: 1, mobile: false });
  if (opt.reducedMotion) {
    await cdp.send("Emulation.setEmulatedMedia", { features: [{ name: "prefers-reduced-motion", value: "reduce" }] });
  }
  return { cdp, state };
}

async function load(cdp, state, url, waitMs) {
  const loaded = new Promise((resolve) => cdp.on("Page.loadEventFired", resolve));
  const nav = await cdp.send("Page.navigate", { url });
  if (nav.errorText) die("navigation failed: " + nav.errorText);
  await Promise.race([loaded, sleep(30000)]);
  // network idle: nothing in flight for 600 ms (a stuck request ends the wait after 12 s)
  const t0 = Date.now();
  while (Date.now() - t0 < 12000) {
    if (state.inflight.size === 0 && Date.now() - state.lastActivity > 600) break;
    await sleep(100);
  }
  await cdp.send("Runtime.evaluate", {
    expression:
      "(async () => { try { await document.fonts.ready; } catch (e) {} await new Promise((r) => requestAnimationFrame(() => requestAnimationFrame(r))); })()",
    awaitPromise: true,
  });
  await sleep(waitMs);
}

function reportBlocked(state) {
  if (!state.blocked) return;
  process.stderr.write("blocked " + state.blocked + " non-local or non-GET request(s):\n");
  for (const u of state.blockedList) process.stderr.write("  " + u + "\n");
}

async function evalIn(cdp, expression) {
  // a plain expression first (promises awaited); a script with statements or top-level await falls back to REPL mode
  let r = await cdp.send("Runtime.evaluate", { expression, awaitPromise: true, returnByValue: true });
  if (r.exceptionDetails && r.exceptionDetails.exception && /SyntaxError/.test(r.exceptionDetails.exception.description || "")) {
    r = await cdp.send("Runtime.evaluate", { expression, awaitPromise: true, returnByValue: true, replMode: true });
  }
  if (r.exceptionDetails) {
    const d = r.exceptionDetails;
    throw new Error((d.exception && (d.exception.description || d.exception.value)) || d.text);
  }
  return r.result.value;
}

// ------------------------------------------------------------------ subcommands

const HEIGHT_PROBE = `(() => {
  const doc = Math.max(document.documentElement.scrollHeight, document.body ? document.body.scrollHeight : 0);
  let inner = 0;
  for (const el of document.querySelectorAll("*")) {
    const oy = getComputedStyle(el).overflowY;
    if ((oy === "auto" || oy === "scroll") && el.scrollHeight > el.clientHeight + 1 && el.clientHeight > 200) {
      inner = Math.max(inner, el.scrollHeight);
    }
  }
  return { doc, inner, view: window.innerHeight };
})()`;

async function cmdShot(pos, opt) {
  if (pos.length !== 2) die("usage: shot <url> <out-prefix> --width N [--slice-height H]", 2);
  if (!opt.width) die("--width is required", 2);
  const url = checkUrl(pos[0]);
  const prefix = pos[1];
  const view = opt.height || 900;
  const slice = opt["slice-height"] || view;
  const { cdp, state } = await openPage(opt.width, view, opt);
  await load(cdp, state, url, opt.wait === undefined ? 500 : opt.wait);
  const probe = await evalIn(cdp, HEIGHT_PROBE);
  // a document that scrolls itself uses its height; a shell that scrolls inside a fixed viewport uses the inner height
  const total = Math.max(probe.doc > probe.view + 1 ? probe.doc : 0, probe.inner, probe.view);
  const capped = Math.min(total, 15000);
  if (probe.inner > probe.view + 1 && probe.doc <= probe.view + 1) {
    // make the viewport as tall as the content so the inner scroller shows everything
    await cdp.send("Emulation.setDeviceMetricsOverride", { width: opt.width, height: capped, deviceScaleFactor: 1, mobile: false });
    await sleep(400);
  }
  const slices = Math.ceil(capped / slice);
  if (slices > 60) die("page is " + total + " px tall: " + slices + " slices exceeds 60; raise --slice-height");
  fs.mkdirSync(path.dirname(path.resolve(prefix)), { recursive: true });
  for (let n = 1; n <= slices; n++) {
    const y = (n - 1) * slice;
    const h = Math.min(slice, capped - y);
    const r = await cdp.send("Page.captureScreenshot", {
      format: "png",
      fromSurface: true,
      captureBeyondViewport: true,
      clip: { x: 0, y, width: opt.width, height: h, scale: 1 },
    });
    fs.writeFileSync(prefix + "-" + n + ".png", Buffer.from(r.data, "base64"));
  }
  process.stdout.write("width=" + opt.width + " height=" + total + (capped < total ? " (capped at " + capped + ")" : "") + " slices=" + slices + "\n");
  reportBlocked(state);
}

async function cmdEval(pos, opt) {
  if (pos.length !== 2) die("usage: eval <url> <js-expression-or-file> --width N", 2);
  if (!opt.width) die("--width is required", 2);
  const url = checkUrl(pos[0]);
  let code = pos[1];
  if (fs.existsSync(code) && fs.statSync(code).isFile()) code = fs.readFileSync(code, "utf8");
  const { cdp, state } = await openPage(opt.width, opt.height || 900, opt);
  await load(cdp, state, url, opt.wait === undefined ? 300 : opt.wait);
  const value = await evalIn(cdp, code);
  process.stdout.write(JSON.stringify(value === undefined ? null : value) + "\n");
  reportBlocked(state);
}

async function main() {
  const [sub, ...rest] = process.argv.slice(2);
  const { pos, opt } = parseArgs(rest);
  if (sub !== "shot" && sub !== "eval") die("usage: shot|eval ... (see the header of this file)", 2);
  const timer = setTimeout(() => die("timed out after 120 s"), 120000);
  try {
    if (sub === "shot") await cmdShot(pos, opt);
    else await cmdEval(pos, opt);
  } catch (e) {
    process.stderr.write("error: " + e.message + "\n");
    cleanupSync();
    process.exit(1);
  }
  clearTimeout(timer);
  cleanupSync();
  process.exit(0);
}

main();

// Planning-only probe (never committed): do the --ease-spring tokens survive a real production build?
// Finds every css file under website/.next/static, extracts the declarations, parses the numbers and compares
// them with website/content/data/time-fit.json at its recorded linearDecimals (half a unit in the last place).
const fs = require("fs");
const path = require("path");
const root = path.resolve(__dirname, "..", "..", "..", "website");
const data = JSON.parse(fs.readFileSync(path.join(root, "content/data/time-fit.json"), "utf8"));
const wanted = data.springDelivery === "css" ? { "--ease-spring": data.spring.bouncy.linear, "--ease-spring-soft": data.spring.soft.linear } : {};
function walk(d) {
  let out = [];
  for (const n of fs.readdirSync(d)) {
    const f = path.join(d, n);
    if (fs.statSync(f).isDirectory()) out = out.concat(walk(f));
    else if (n.endsWith(".css")) out.push(f);
  }
  return out;
}
const files = walk(path.join(root, ".next/static"));
if (files.length === 0) { console.error("FAIL: no css files under .next/static"); process.exit(1); }
let fails = 0;
if (data.springDelivery !== "css") console.log("springDelivery is " + data.springDelivery + ": no spring declarations expected in css");
for (const [name, entry] of Object.entries(wanted)) {
  const half = 0.5 * Math.pow(10, -entry.decimals);
  const want = entry.values;
  const hits = [];
  for (const f of files) {
    const css = fs.readFileSync(f, "utf8");
    const re = new RegExp(name.replace(/[-]/g, "\\-") + "\\s*:\\s*linear\\(([^)]*)\\)", "g");
    let m;
    while ((m = re.exec(css))) hits.push({ f, body: m[1] });
  }
  if (hits.length === 0) { console.error("FAIL: " + name + " not found in any css file"); fails++; continue; }
  for (const h of hits) {
    const nums = h.body.split(",").map((s) => s.trim());
    const bad = nums.some((s) => !/^-?\d*\.?\d+$/.test(s));
    const vals = nums.map(Number);
    if (bad || vals.length !== want.length) { console.error("FAIL: " + name + " mangled in " + path.basename(h.f) + " (" + vals.length + " of " + want.length + " numbers)"); fails++; continue; }
    const worst = Math.max(...vals.map((v, i) => Math.abs(v - want[i])));
    if (worst > half + 1e-12) { console.error("FAIL: " + name + " differs by " + worst + " in " + path.basename(h.f)); fails++; continue; }
    console.log("ok   " + name + " in " + path.basename(h.f) + ": " + vals.length + " numbers, worst difference " + worst);
  }
}
process.exit(fails ? 1 : 0);

"""Do constant offsets fitted on part of frozen Set A generalise to the rest?

Research-only follow-up to verdict_bias_diagnostic.py. Offline: reads the frozen, hash-checked
inputs and writes nothing. The 0.30 mag absolute-bias target is held fixed, and no offset is
fitted on the rows it is scored on in the time-split and leave-one-region-out checks.
"""
import json, math, random, statistics, sys
from pathlib import Path
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts")); sys.path.insert(0, str(ROOT / "scripts/zone_ground"))
import verdict_bias_diagnostic as vbd
from astr_zone import nelm_from_sqm
import verdict_check, verdict_inputs

paths = verdict_inputs.default_paths(ROOT)
document, _ = verdict_inputs.startup_guard(ROOT)
verdict_inputs.verify_inputs(document, paths, ROOT)
regions = json.load(open(ROOT / "docs/data/zones/regions.json"))
rows = verdict_check.load_rows(paths.out_dir / "verdict-inputs.csv")
data = []
for r in rows:
    if r["set"] != "A" or verdict_check.runtime_exclusion(r): continue
    m = verdict_check.model_hour(r)
    if m["cause"] not in ("none", "light"): continue
    d = vbd.decompose(r, m, regions)
    d.update(utc=r["utc"], chart=r["chart"], pred_sqm=m["sqm"], loss=m["aerosol_loss"], zone=r["zone"])
    data.append(d)
print("gated rows", len(data), "utc type", type(data[0]["utc"]).__name__, "range", min(x["utc"] for x in data), max(x["utc"] for x in data))

def fit(sub): return statistics.median(x["sqm_error"] for x in sub), statistics.mean(x["conversion"] for x in sub)
def err(x, so, co): return x["chart"] - nelm_from_sqm(x["pred_sqm"] - so) + x["loss"] - co
def summ(vals):
    return dict(n=len(vals), bias=round(statistics.mean(vals), 3), rmse=round(math.sqrt(statistics.mean(v*v for v in vals)), 3),
                within1=round(statistics.mean(abs(v) <= 1 for v in vals), 3))
def boot(sub, so, co, B=2000, seed=1):
    rnd = random.Random(seed); cells = {}
    for x in sub: cells.setdefault(x["cell"], []).append(err(x, so, co))
    keys = list(cells); out = []
    for _ in range(B):
        v = [e for k in (rnd.choice(keys) for _ in keys) for e in cells[k]]
        out.append(statistics.mean(v))
    out.sort(); return round(out[int(.025*B)], 3), round(out[int(.975*B)], 3)

so, co = fit(data); print("\nin-sample offsets", round(so,3), round(co,3), "| baseline", summ([x["e"] for x in data]), "| adjusted", summ([err(x,so,co) for x in data]))
cut = "2025-01-01T"
tr = [x for x in data if x["utc"] < cut]; te = [x for x in data if x["utc"] >= cut]
so_t, co_t = fit(tr)
print("\nTIME SPLIT fit<2025 n=%d test>=2025 n=%d offsets %.3f %.3f" % (len(tr), len(te), so_t, co_t))
print(" test baseline", summ([x["e"] for x in te])); print(" test adjusted", summ([err(x,so_t,co_t) for x in te]), "cell-bootstrap 95% CI of bias", boot(te, so_t, co_t))
print("\nLEAVE-ONE-REGION-OUT (regions with >=60 rows)")
byreg = {}
for x in data: byreg.setdefault(x["region"], []).append(x)
for reg, sub in sorted(byreg.items(), key=lambda kv: -len(kv[1])):
    if len(sub) < 60: continue
    rest = [x for x in data if x["region"] != reg]; s2, c2 = fit(rest)
    print(" %-14s n=%4d baseline %+.3f -> adjusted %+.3f (offsets from rest %.3f %.3f)" % (reg, len(sub), statistics.mean(x["e"] for x in sub), statistics.mean(err(x,s2,c2) for x in sub), s2, c2))
print("\nBY ZONE BAND, in-sample offsets")
for b in ("1-3","4-6","7-9"):
    sub=[x for x in data if x["band"]==b]; print(" ",b, summ([x["e"] for x in sub]), "->", summ([err(x,so,co) for x in sub]))
# slope check: does the SQM error depend on how dark the predicted sky is?
xs=[x["pred_sqm"] for x in data]; ys=[x["sqm_error"] for x in data]; mx,my=statistics.mean(xs),statistics.mean(ys)
slope=sum((a-mx)*(b-my) for a,b in zip(xs,ys))/sum((a-mx)**2 for a in xs)
print("\nSQM error vs predicted SQM: slope %.3f (0 means a constant offset is adequate), predicted SQM range %.2f-%.2f" % (slope, min(xs), max(xs)))

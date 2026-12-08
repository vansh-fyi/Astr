#!/usr/bin/env python3
"""Self-test of 261108-kji-guards.py against guards-fixtures/ and a scratch git repo (--head, --classify)."""
import os
import re
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
G = os.path.join(HERE, "261108-kji-guards.py")
FX = os.path.join(HERE, "guards-fixtures")
SCRATCH = sys.argv[1]
fails = []


def g(*a, cwd=None):
    return subprocess.run([sys.executable, G, *a], capture_output=True, text=True, cwd=cwd)


def expect(name, cond, detail=""):
    print(("PASS " if cond else "FAIL ") + name + (" :: " + detail if (detail and not cond) else ""))
    if not cond:
        fails.append(name)


def f(n):
    return os.path.join(FX, n)


def findings(r):
    return [l for l in r.stdout.splitlines() if re.match(r".+:\d+: \[[a-z-]+\] ", l) and "allowed (" not in l]


def allowed(r):
    return [l for l in r.stdout.splitlines() if "allowed (" in l]


# ---------------------------------------------------------------- css-motion
r = g("css-motion", f("css-motion-good.css"))
expect("css-motion good file passes (comments with bad values are ignored)", r.returncode == 0, r.stdout)
expect("css-motion reports every marked exception with its reason",
       len(allowed(r)) == 3 and "reduced-motion reset" in r.stdout and "legacy page demo" in r.stdout and "marked exception(s)" in r.stdout, r.stdout)
r = g("css-motion", f("css-motion-bad.css"))
fl = findings(r)
expect("css-motion bad file fails", r.returncode == 1, r.stdout)
expect("css-motion finds all 13 violations (the comment-only rescue changes nothing)", len(fl) == 13, "%d: %s" % (len(fl), r.stdout))
txt = r.stdout
for what in ["time literal 200ms", "plain keyword ease-in", "time literal 1.5s", "hand-written bezier", "plain keyword ease ",
             "step function", "calc() that is not", "var() that is not", "linear() easing list", "time literal 0.3s",
             "time literal 0s", "time literal 90ms", "plain keyword ease-out"]:
    expect("css-motion names: " + what, what in txt, txt)
expect("css-motion reports the continuation line of a multi-line value", re.search(r"css-motion-bad.css:12: \[css-motion\] time literal 0.3s", txt) is not None, txt)
expect("css-motion ignores a marker without a reason (and says so)", "without a reason" in txt and "time literal 90ms" in txt)
expect("css-motion lets var(--time-f13) in a comment rescue nothing", "css-motion-bad.css:2:" in txt)
r = g("css-motion", f("css-motion-selectors.css"), "--selectors", ".app-mine")
fl = findings(r)
expect("css-motion --selectors checks only the named rule (including its media copy)", r.returncode == 1 and len(fl) == 1 and "1s" in fl[0], r.stdout)
r = g("css-motion", f("css-motion-selectors.css"), "--selectors", ".app-theirs")
expect("css-motion --selectors .app-theirs finds its own two violations", len(findings(r)) == 2, r.stdout)
r = g("css-motion", "/x/website/src/app/scale.css")
expect("css-motion refuses the token home scale.css", r.returncode == 2 and "REFUSED" in r.stderr, r.stderr)

# --head / --classify in a scratch repo
repo = os.path.join(SCRATCH, "guards-repo")
assert "/scratchpad/" in repo
if os.path.exists(repo):
    shutil.rmtree(repo)
os.makedirs(repo)


def sh(*a):
    return subprocess.run(a, cwd=repo, capture_output=True, text=True, check=True)


sh("git", "init", "-q")
sh("git", "config", "user.email", "t@example.com")
sh("git", "config", "user.name", "t")
sh("git", "config", "commit.gpgsign", "false")
head_css = ".a { transition: opacity 200ms var(--ease-orbit-out); }\n.b { color: red; }\n"
with open(os.path.join(repo, "x.css"), "w") as fh:
    fh.write(head_css)
sh("git", "add", "x.css")
sh("git", "commit", "-q", "-m", "init")
with open(os.path.join(repo, "x.css"), "w") as fh:
    fh.write(head_css + ".c { transition: opacity 90ms; }\n")
r = g("css-motion", "x.css", cwd=repo)
expect("css-motion on the working tree finds both", r.returncode == 1 and len(findings(r)) == 2, r.stdout)
r = g("css-motion", "x.css", "--head", cwd=repo)
expect("css-motion --head reads the HEAD blob only", r.returncode == 1 and len(findings(r)) == 1 and "200ms" in r.stdout, r.stdout)
r = g("css-motion", "x.css", "--classify", cwd=repo)
expect("css-motion --classify reports HEAD-LINE and OWNER-LINE and exits 0",
       r.returncode == 0 and "HEAD-LINE 1, OWNER-LINE 1" in r.stdout and "[HEAD-LINE]" in r.stdout and "[OWNER-LINE]" in r.stdout, r.stdout)
with open(os.path.join(repo, "y.css"), "w") as fh:
    fh.write(".a { transition: opacity 200ms ease; }\n")
r = g("css-motion", "y.css", "--classify", cwd=repo)
expect("css-motion --classify calls every finding of an untracked file OWNER-LINE", "HEAD-LINE 0, OWNER-LINE 2" in r.stdout and r.returncode == 0, r.stdout)

# ---------------------------------------------------------------- dart-motion
r = g("dart-motion", f("dart-motion-good.dart"))
expect("dart-motion good file passes (comments and strings ignored, Duration.zero allowed, marker reported)",
       r.returncode == 0 and len(allowed(r)) == 2 and "network timeout" in r.stdout, r.stdout)
r = g("dart-motion", f("dart-motion-bad.dart"))
fl = findings(r)
expect("dart-motion bad file fails", r.returncode == 1, r.stdout)
expect("dart-motion names a raw duration, a raw curve, a cubic and a numeric milliseconds argument",
       all(k in r.stdout for k in ["raw Duration constructor", "raw Curves constant", "cubic constructor", "numeric milliseconds"]), r.stdout)
expect("dart-motion counts 8 findings", len(fl) == 8, "%d: %s" % (len(fl), r.stdout))
r = g("dart-motion", f("dart-home/astr_time.dart"))
expect("dart-motion exempts astr_time.dart", r.returncode == 0, r.stdout)
r = g("dart-motion", f("dart-not-home-astr_time.dart"))
expect("dart-motion does not exempt another file with the same body", r.returncode == 1, r.stdout)

# ---------------------------------------------------------------- tsx-motion
r = g("tsx-motion", f("tsx-motion-good.tsx"))
expect("tsx-motion good file passes (comments ignored, TIME.f* delay allowed, marker reported)",
       r.returncode == 0 and len(allowed(r)) == 1 and "poll interval" in r.stdout, r.stdout)
r = g("tsx-motion", f("tsx-motion-bad.tsx"))
fl = findings(r)
expect("tsx-motion bad file fails", r.returncode == 1, r.stdout)
expect("tsx-motion finds the inline time literals, the bezier and both timers", len(fl) == 7, "%d: %s" % (len(fl), r.stdout))
expect("tsx-motion names the timers", "setTimeout with a numeric literal delay 400" in r.stdout and "setInterval with a numeric literal delay 1000" in r.stdout, r.stdout)
expect("tsx-motion finds a time literal in a CSS-in-string value", "0.3s" in r.stdout and "tsx-motion-bad.tsx:5" in r.stdout, r.stdout)

# ---------------------------------------------------------------- css-braces
r = g("css-braces", f("css-braces-good.css"))
expect("css-braces good file passes (braces in comments and strings ignored)", r.returncode == 0, r.stdout)
r = g("css-braces", f("css-braces-extra-close.css"))
expect("css-braces fails when a block closes before it opens and prints its line", r.returncode == 1 and "css-braces-extra-close.css:2:" in r.stdout, r.stdout)
r = g("css-braces", f("css-braces-unclosed.css"))
expect("css-braces fails when a brace is unclosed and prints the first line", r.returncode == 1 and "css-braces-unclosed.css:2:" in r.stdout, r.stdout)

# ---------------------------------------------------------------- page-timing
r = g("page-timing", f("page-timing-good.mdx"))
expect("page-timing good page passes", r.returncode == 0, r.stdout)
r = g("page-timing", f("page-timing-no-meta.mdx"))
expect("page-timing fails without the meta entry", r.returncode == 1 and "meta section list" in r.stdout, r.stdout)
r = g("page-timing", f("page-timing-no-section.mdx"))
expect("page-timing fails without the DocSection", r.returncode == 1 and "no <DocSection" in r.stdout, r.stdout)
r = g("page-timing", f("page-timing-no-tag.mdx"))
expect("page-timing fails without the DocTiming tag (fenced and commented mentions do not count)", r.returncode == 1 and "holds no <DocTiming>" in r.stdout, r.stdout)

print("\nGUARDS SELF-TEST " + ("FAILED: %s" % fails if fails else "PASSED"))
sys.exit(1 if fails else 0)

#!/usr/bin/env python3
"""Self-test of 261108-fvd-stage-mine.py in a scratch git repo (never touches the real repo or index)."""
import json
import os
import shutil
import subprocess
import sys

SCRATCH = sys.argv[1]
HELPER_SRC = os.path.join(os.path.dirname(os.path.abspath(__file__)), "261108-fvd-stage-mine.py")
REPO = os.path.join(SCRATCH, "selftest-repo")
if os.path.exists(REPO):
    # scratch dir only; refuse to delete anything that is not clearly the self-test repo
    assert REPO.endswith("selftest-repo") and "/scratchpad/" in REPO
    shutil.rmtree(REPO)
os.makedirs(os.path.join(REPO, "T"))
HELPER = os.path.join(REPO, "T", "stage-mine.py")
shutil.copy(HELPER_SRC, HELPER)

fails = []


def sh(*a, cwd=REPO, check=True):
    r = subprocess.run(a, cwd=cwd, capture_output=True, text=True)
    if check and r.returncode != 0:
        raise RuntimeError("%s failed: %s %s" % (a, r.stdout, r.stderr))
    return r


def h(*a):
    return subprocess.run([sys.executable, HELPER, *a], cwd=REPO, capture_output=True, text=True)


def write(p, s):
    full = os.path.join(REPO, p)
    os.makedirs(os.path.dirname(full), exist_ok=True)
    with open(full, "w") as f:
        f.write(s)


def read(p):
    with open(os.path.join(REPO, p)) as f:
        return f.read()


def edits(task, path, recs):
    d = os.path.join(REPO, "T", "edits")
    os.makedirs(d, exist_ok=True)
    with open(os.path.join(d, "%s__%s.json" % (task, path.replace("/", "__"))), "w") as f:
        json.dump(recs, f)


def expect(name, cond, detail=""):
    print(("PASS " if cond else "FAIL ") + name + (" :: " + detail if (detail and not cond) else ""))
    if not cond:
        fails.append(name)


def cached():
    return sh("git", "diff", "--cached", "--name-only").stdout.strip()


sh("git", "init", "-q")
sh("git", "config", "user.email", "t@example.com")
sh("git", "config", "user.name", "t")
head_lines = ["const A = 1;\n", "const LIST = [\"a\", \"b\", \"c\"];\n", "\n"] + ["line %d\n" % i for i in range(1, 21)] + ["export const LAST = 1;\n"]
write("web/checks.mjs", "".join(head_lines))
write("web/tok.ts", "export const X = 1;\nexport const Y = 2;\n")
write("lib/x.dart", "x\n")
write("website/content/flutter/a.dart", "a\n")
write("AGENTS.md", "rules\n")
write(".planning/q.md", "q\n")
sh("git", "add", "-A")
sh("git", "commit", "-q", "-m", "init")

# Owner changes (dirty before the plan began): list changed, a line added near the middle.
owner = "".join(head_lines).replace('["a", "b", "c"]', '["a", "b", "c", "owner"]').replace("line 10\n", "line 10\nowner line\n")
write("web/checks.mjs", owner)
write("web/tok.ts", "export const X = 1;\nexport const OWNER = 3;\nexport const Y = 2;\n")

# --- 0. forbidden paths
for fp in ["lib/x.dart", "website/content/flutter/a.dart", "AGENTS.md", ".planning/q.md", "web/AGENTS.md"]:
    r = h("original", fp)
    expect("original refuses forbidden path " + fp, r.returncode != 0 and "forbidden" in r.stderr)
    r = h("stage", "t1", fp)
    expect("stage refuses forbidden path " + fp, r.returncode != 0 and "forbidden" in r.stderr)
expect("index untouched after forbidden attempts", cached() == "")

# --- 1. originals and snapshots
expect("original ok", h("original", "web/checks.mjs").returncode == 0 and h("original", "web/tok.ts").returncode == 0)
expect("original refuses overwrite", h("original", "web/checks.mjs").returncode != 0)
r = h("snapshot", "t1", "web/checks.mjs")
expect("snapshot ok", r.returncode == 0, r.stderr)
expect("snapshot refuses a second time", h("snapshot", "t1", "web/checks.mjs").returncode != 0)
expect("snapshot is read only", not os.access(os.path.join(REPO, "T/owner/t1__web__checks.mjs"), os.W_OK))
expect("snapshot t1 tok ok", h("snapshot", "t1", "web/tok.ts").returncode == 0)

# --- 2. positive: insertion in the middle (owner lines around it) and an append
mine = owner.replace("line 3\n", "line 3\nmine inserted A\nmine inserted B\n") + "export const MINE = 2;\n"
write("web/checks.mjs", mine)
edits("t1", "web/checks.mjs", [
    {"old": "", "new": "mine inserted A\nmine inserted B\n"},
    {"old": "", "new": "export const MINE = 2;\n"},
])
# --- 2a. abort on an unrecorded added line (a stray extra line)
write("web/checks.mjs", mine.replace("line 5\n", "line 5\nSTRAY UNRECORDED\n"))
r = h("stage", "t1", "web/checks.mjs")
expect("abort on unrecorded added line", r.returncode != 0 and "UNRECORDED ADDED" in r.stderr, r.stderr)
expect("index untouched after unrecorded added line", cached() == "")
# --- 2b. abort on an owner line added after the snapshot
write("web/checks.mjs", mine.replace("line 15\n", "line 15\nowner line added after the snapshot\n"))
r = h("stage", "t1", "web/checks.mjs")
expect("abort on owner line added after snapshot", r.returncode != 0 and "UNRECORDED ADDED" in r.stderr, r.stderr)
expect("index untouched after owner line", cached() == "")
# --- 2c. abort on an unrecorded removed line
write("web/checks.mjs", mine.replace("line 7\n", ""))
r = h("stage", "t1", "web/checks.mjs")
expect("abort on unrecorded removed line", r.returncode != 0 and "UNRECORDED REMOVED" in r.stderr, r.stderr)
expect("index untouched after removed line", cached() == "")
# --- 2d. an added generic line count above what was recorded is refused (multiset)
write("web/checks.mjs", mine + "export const MINE = 2;\n")
r = h("stage", "t1", "web/checks.mjs")
expect("abort when a recorded line appears more often than recorded", r.returncode != 0, r.stderr)
expect("index untouched after multiset case", cached() == "")
# --- 2e. positive stage
write("web/checks.mjs", mine)
r = h("stage", "t1", "web/checks.mjs")
expect("stage ok", r.returncode == 0, r.stderr + r.stdout)
expect("staged file only", cached() == "web/checks.mjs")
diff = sh("git", "diff", "--cached", "-U0", "--", "web/checks.mjs").stdout
adds = [l for l in diff.splitlines() if l.startswith("+") and not l.startswith("+++")]
expect("staged adds exactly the three recorded lines", adds == ["+mine inserted A", "+mine inserted B", "+export const MINE = 2;"], str(adds))
expect("staged blob holds no owner line", "owner" not in sh("git", "show", ":web/checks.mjs").stdout)
expect("working tree untouched by stage", read("web/checks.mjs") == mine)
sh("git", "commit", "-q", "-m", "t1")
sh("git", "rev-parse", "HEAD")
c1 = sh("git", "rev-parse", "HEAD").stdout.strip()
expect("committed ok", h("committed", "t1", c1).returncode == 0)
r = h("audit", "t1", "web/checks.mjs")
expect("audit ok", r.returncode == 0, r.stderr)
expect("audit refuses tampered edit record", (edits("t1", "web/checks.mjs", [{"old": "", "new": "something else\n"}]) or h("audit", "t1", "web/checks.mjs").returncode != 0))
edits("t1", "web/checks.mjs", [{"old": "", "new": "mine inserted A\nmine inserted B\n"}, {"old": "", "new": "export const MINE = 2;\n"}])
expect("audit ok again", h("audit", "t1", "web/checks.mjs").returncode == 0)

# --- 3. afterSha guard: owner changes the working file between tasks
write("web/checks.mjs", read("web/checks.mjs") + "owner appended between tasks\n")
r = h("snapshot", "t2", "web/checks.mjs")
expect("snapshot refuses when the working sha moved", r.returncode != 0 and "differs" in r.stderr, r.stderr)
r = h("snapshot", "t2", "web/checks.mjs", "--accept-owner-changes")
expect("snapshot accepts with the explicit flag", r.returncode == 0, r.stderr)

# --- 4. replay: owner and plan changed the same line
write("web/checks.mjs", read("web/checks.mjs") + "")
HEADLINE = 'const LIST = ["a", "b", "c"];\n'
OWNERLINE = 'const LIST = ["a", "b", "c", "owner"];\n'
write("web/checks.mjs", read("web/checks.mjs").replace(OWNERLINE, 'const LIST = ["a", "b", "c", "owner", "TIME"];\n'))
edits("t2", "web/checks.mjs", [{"old": OWNERLINE, "new": 'const LIST = ["a", "b", "c", "owner", "TIME"];\n',
                                "head_old": HEADLINE, "head_new": 'const LIST = ["a", "b", "c", "TIME"];\n'}])
r = h("stage", "t2", "web/checks.mjs")
expect("replay edits need --replay", r.returncode != 0, r.stderr)
expect("index untouched (replay missing flag)", cached() == "")
r = h("stage", "t2", "web/checks.mjs", "--replay")
expect("replay stage ok", r.returncode == 0, r.stderr + r.stdout)
blob = sh("git", "show", ":web/checks.mjs").stdout
expect("replayed line equals HEAD plus only the token", 'const LIST = ["a", "b", "c", "TIME"];' in blob and "owner" not in blob.replace("mine", ""), blob)
sh("git", "reset", "-q", "--", "web/checks.mjs")
# replay with a mismatched token on the HEAD side must abort
edits("t2", "web/checks.mjs", [{"old": OWNERLINE, "new": 'const LIST = ["a", "b", "c", "owner", "TIME"];\n',
                                "head_old": HEADLINE, "head_new": 'const LIST = ["a", "b", "c", "OTHER"];\n'}])
r = h("stage", "t2", "web/checks.mjs", "--replay")
expect("replay aborts when tokens differ across sides", r.returncode != 0 and "different tokens" in r.stderr, r.stderr)
expect("index untouched (replay token mismatch)", cached() == "")

# --- 5. no unstaged damage
expect("owner line still in the working tree", "owner appended between tasks" in read("web/checks.mjs") and "owner line" in read("web/checks.mjs"))

print("\nSELF-TEST " + ("FAILED: %s" % fails if fails else "PASSED"))
sys.exit(1 if fails else 0)

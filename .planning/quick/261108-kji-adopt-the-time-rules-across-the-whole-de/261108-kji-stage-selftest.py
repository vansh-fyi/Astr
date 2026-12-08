#!/usr/bin/env python3
"""Self-test of 261108-kji-stage-mine.py in a scratch git repo (never touches the real repo or index)."""
import json
import os
import shutil
import subprocess
import sys

SCRATCH = sys.argv[1]
HELPER_SRC = os.path.join(os.path.dirname(os.path.abspath(__file__)), "261108-kji-stage-mine.py")
REPO = HELPER = None


def new_repo(name):
    """A fresh scratch repo with its own copy of the helper (the helper's task dir is the repo's T/)."""
    global REPO, HELPER
    REPO = os.path.join(SCRATCH, name)
    # scratch dir only; refuse to delete anything that is not clearly a self-test repo
    assert os.path.basename(REPO).startswith("selftest-repo")
    assert "/scratchpad/" in REPO
    if os.path.exists(REPO):
        shutil.rmtree(REPO)
    os.makedirs(os.path.join(REPO, ".planning", "T"))
    HELPER = os.path.join(REPO, ".planning", "T", "stage-mine.py")
    shutil.copy(HELPER_SRC, HELPER)


new_repo("selftest-repo")

fails = []


def sh(*a, cwd=None, check=True):
    r = subprocess.run(a, cwd=cwd or REPO, capture_output=True, text=True)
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
    d = os.path.join(REPO, ".planning", "T", "edits")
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
sh("git", "config", "commit.gpgsign", "false")
sh("git", "config", "user.email", "t@example.com")
sh("git", "config", "user.name", "t")
head_lines = ["const A = 1;\n", "const LIST = [\"a\", \"b\", \"c\"];\n", "\n"] + ["line %d\n" % i for i in range(1, 21)] + ["export const LAST = 1;\n"]
write("web/checks.mjs", "".join(head_lines))
write("web/tok.ts", "export const X = 1;\nexport const Y = 2;\n")
write("lib/x.dart", "x\n")
write("website/content/flutter/a.dart", "a\n")
write("AGENTS.md", "rules\n")
write("web/CLAUDE.md", "rules\n")
write(".planning/q.md", "q\n")
sh("git", "add", "-A")
sh("git", "commit", "-q", "-m", "init")

# Owner changes (dirty before the plan began): list changed, a line added near the middle.
owner = "".join(head_lines).replace('["a", "b", "c"]', '["a", "b", "c", "owner"]').replace("line 10\n", "line 10\nowner line\n")
write("web/checks.mjs", owner)
write("web/tok.ts", "export const X = 1;\nexport const OWNER = 3;\nexport const Y = 2;\n")

# --- 0. forbidden paths
for fp in ["AGENTS.md", ".planning/q.md", "web/AGENTS.md", "web/CLAUDE.md"]:
    r = h("original", fp)
    expect("original refuses forbidden path " + fp, r.returncode != 0 and "forbidden" in r.stderr)
    r = h("stage", "t1", fp)
    expect("stage refuses forbidden path " + fp, r.returncode != 0 and "forbidden" in r.stderr)
expect("index untouched after forbidden attempts", cached() == "")
for fp in ["lib/x.dart", "website/content/flutter/a.dart"]:
    r = h("original", fp)
    expect("original now accepts the Flutter path " + fp, r.returncode == 0, r.stderr)

# --- 1. originals and snapshots
expect("original ok", h("original", "web/checks.mjs").returncode == 0 and h("original", "web/tok.ts").returncode == 0)
expect("original refuses overwrite", h("original", "web/checks.mjs").returncode != 0)
r = h("snapshot", "t1", "web/checks.mjs")
expect("snapshot ok", r.returncode == 0, r.stderr)
expect("snapshot refuses a second time", h("snapshot", "t1", "web/checks.mjs").returncode != 0)
expect("snapshot is read only", not os.access(os.path.join(REPO, ".planning/T/owner/t1__web__checks.mjs"), os.W_OK))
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

# ======================================================================================
# Section B: the extensions for 261108-kji (untracked guard, owner-check, owner-line, wip, classify)
# ======================================================================================
print("\n--- section B: extensions ---")


def cur(p):
    return read(p)


def run_json(path):
    with open(os.path.join(REPO, path)) as f:
        return json.load(f)


# classify / original-all in their own repo (the Flutter paths are allowed and recorded)
new_repo("selftest-repo-c")
sh("git", "init", "-q")
sh("git", "config", "user.email", "t@example.com")
sh("git", "config", "user.name", "t")
sh("git", "config", "commit.gpgsign", "false")
write("lib/f.dart", "f\n")
write("test/f_test.dart", "t\n")
write("website/src/a.ts", "a\n")
write("website/src/clean.ts", "c\n")
write("website/content/source/s.json", "{}\n")
write("website/content/flutter/m.dart", "m\n")
sh("git", "add", "-A")
sh("git", "commit", "-q", "-m", "init")
write("lib/f.dart", "f\nowner\n")
write("test/f_test.dart", "t\nowner\n")
write("website/src/a.ts", "a\nowner\n")
write("website/content/source/s.json", "{ }\n")
write("loose-untracked.txt", "u\n")
r = h("classify", "website/src/a.ts")
expect("classify fails for an owner-dirty file without an ORIGINAL", r.returncode != 0 and "NO ORIGINAL" in r.stdout, r.stdout)
r = h("classify", "website/src/clean.ts")
expect("classify says clean", r.returncode == 0 and "clean" in r.stdout and "owner-dirty" not in r.stdout, r.stdout)
r = h("classify", "loose-untracked.txt")
expect("classify says untracked", r.returncode == 0 and "untracked" in r.stdout, r.stdout)
r = h("snapshot", "t1", "website/src/a.ts")
expect("snapshot refuses an owner-dirty file without an ORIGINAL", r.returncode != 0 and "no ORIGINAL" in r.stderr, r.stderr)
r = h("original-all")
expect("original-all ok", r.returncode == 0, r.stderr)
st = h("status").stdout
expect("original-all recorded lib, test, website but not website/content/source",
       "lib/f.dart" in st and "test/f_test.dart" in st and "website/src/a.ts" in st and "content/source" not in st
       and "clean.ts" not in st, st)
expect("original-all again records nothing new", "0 recorded, 3 already recorded" in h("original-all").stdout)
r = h("classify", "website/src/a.ts", "lib/f.dart")
expect("classify says owner-dirty with ORIGINAL", r.returncode == 0 and "ORIGINAL recorded" in r.stdout, r.stdout)

# --- the main extension repo
new_repo("selftest-repo-b")
sh("git", "init", "-q")
sh("git", "config", "user.email", "t@example.com")
sh("git", "config", "user.name", "t")
sh("git", "config", "commit.gpgsign", "false")
head_a = ["export const A = 1;\n", 'export const T1 = "head one";\n', "export const B = 2;\n"] + \
         ["export const f%d = %d;\n" % (i, i) for i in range(1, 16)] + \
         ['export const T2 = "head two";\n', "export const Z = 9;\n"]
write("website/src/a.tsx", "".join(head_a))
write("website/src/b.tsx", "b1\nb2\n")
write("website/src/c.ts", "c1\nc2\n")
write("website/content/source/s.json", "{}\n")
write("lib/f.dart", "f\n")
write("test/f_test.dart", "t\n")
write("website/content/flutter/m.dart", "m\n")
write("website/content/components/page.mdx", "page\n")
write(".gitignore", "ignored.log\n")
write(".planning/q.md", "q\n")
sh("git", "add", "-A")
sh("git", "commit", "-q", "-m", "init")
OWNER_LINE = 'export const OWNERONLY = "owner 400ms";\n'
owner_a = "".join(head_a).replace("export const B = 2;\n", "export const B = 2;\n" + OWNER_LINE)
write("website/src/a.tsx", owner_a)
write("website/src/b.tsx", "b1\nowner b\nb2\n")
write("website/content/source/s.json", "{ }\n")
write("website/content/components/own.mdx", "owner page\n")
write("website/content/components/own2.mdx", "owner page two\n")
write("loose.txt", "loose\n")
write("ignored.log", "x\n")
write(".planning/untracked.md", "z\n")

r = h("owner-check")
expect("owner-check fails before the untracked baseline", r.returncode != 0 and "no untracked baseline" in r.stderr, r.stderr)
expect("original-all (B)", h("original-all").returncode == 0)
expect("baseline-untracked ok", h("baseline-untracked").returncode == 0)
bl = read(".planning/T/baseline/untracked-owner.sha256")
expect("baseline lists the owner files but not .planning, ignored or tracked files",
       "website/content/components/own.mdx" in bl and "loose.txt" in bl and ".planning" not in bl
       and "ignored.log" not in bl and "a.tsx" not in bl, bl)
r = sh("shasum", "-a", "256", "-c", ".planning/T/baseline/untracked-owner.sha256", check=False)
expect("baseline is in shasum -c format and verifies", r.returncode == 0, r.stdout + r.stderr)
expect("baseline-untracked refuses to overwrite", h("baseline-untracked").returncode != 0)
r = h("owner-check", "--flutter-clean")
expect("owner-check --flutter-clean passes on the untouched tree", r.returncode == 0, r.stderr)

# a staged file at owner-check
write("website/src/c.ts", "c1\nc2\nmine\n")
sh("git", "add", "website/src/c.ts")
r = h("owner-check")
expect("owner-check fails with a staged file", r.returncode != 0 and "index is not empty" in r.stderr, r.stderr)
sh("git", "reset", "-q", "--", "website/src/c.ts")
sh("git", "checkout", "--", "website/src/c.ts")
expect("owner-check passes again once unstaged", h("owner-check").returncode == 0)

# an unrecorded edit to an untracked owner file
write("website/content/components/own.mdx", "owner page\nedited\n")
r = h("owner-check")
expect("owner-check fails for an unrecorded edit to an untracked owner file",
       r.returncode != 0 and "own.mdx" in r.stderr and "allowed-edit" in r.stderr, r.stderr)
write("website/content/components/own.mdx", "owner page\n")
expect("owner-check passes once restored", h("owner-check").returncode == 0)
# untracked-snapshot guards
r = h("untracked-snapshot", "t5", "website/src/c.ts")
expect("untracked-snapshot refuses a tracked path", r.returncode != 0 and "tracked" in r.stderr, r.stderr)
r = h("untracked-snapshot", "t5", "website/content/components/nope.mdx")
expect("untracked-snapshot refuses a missing path", r.returncode != 0)
r = h("untracked-snapshot", "t5", "ignored.log")
expect("untracked-snapshot refuses an ignored path", r.returncode != 0)
r = h("untracked-snapshot", "t5", "website/content/components/own.mdx")
expect("untracked-snapshot ok", r.returncode == 0, r.stderr)
expect("untracked snapshot is read only", not os.access(os.path.join(REPO, ".planning/T/owner/UNTRACKED__t5__website__content__components__own.mdx"), os.W_OK))
r = h("untracked-snapshot", "t5", "website/content/components/own.mdx")
expect("untracked-snapshot refuses a second snapshot for the same task", r.returncode != 0, r.stderr)
r = h("untracked-snapshot", "t5", "website/content/components/own2.mdx")
expect("untracked-snapshot of a second file for the same task is allowed", r.returncode == 0, r.stderr)
write("website/content/components/own.mdx", "owner page\n\n## Timing\nstep f21\n")
r = h("owner-check")
expect("owner-check allows an edit to an allowed-edit untracked file", r.returncode == 0, r.stderr)
r = h("untracked-report")
expect("untracked-report prints the diff from the first snapshot", r.returncode == 0 and "+## Timing" in r.stdout and "own2.mdx" in r.stdout, r.stdout)
write("loose.txt", "loose changed\n")
r = h("owner-check")
expect("owner-check fails for an edited untracked file that is not allowed-edit", r.returncode != 0 and "loose.txt" in r.stderr, r.stderr)
write("loose.txt", "loose\n")
os.remove(os.path.join(REPO, "loose.txt"))
r = h("owner-check")
expect("owner-check fails when an untracked owner file is gone", r.returncode != 0 and "gone" in r.stderr, r.stderr)
write("loose.txt", "loose\n")

# new untracked file under a watched prefix must be recorded as created
write("website/content/components/newpage.mdx", "new\n")
r = h("owner-check")
expect("owner-check fails for an unrecorded new component page", r.returncode != 0 and "newpage.mdx" in r.stderr, r.stderr)
expect("created ok", h("created", "website/content/components/newpage.mdx").returncode == 0)
expect("created refuses a missing file", h("created", "website/content/components/ghost.mdx").returncode != 0)
expect("created refuses .planning", h("created", ".planning/untracked.md").returncode != 0)
expect("owner-check passes once the new page is recorded", h("owner-check").returncode == 0)
write("lib/new.dart", "n\n")
r = h("owner-check")
expect("owner-check fails for an unrecorded new file under lib/", r.returncode != 0 and "lib/new.dart" in r.stderr, r.stderr)
os.remove(os.path.join(REPO, "lib/new.dart"))

# the clean Flutter tree
write("lib/f.dart", "f\nedited\n")
r = h("owner-check", "--flutter-clean")
expect("owner-check --flutter-clean fails for a dirty Flutter path", r.returncode != 0 and "Flutter tree is not clean" in r.stderr, r.stderr)
expect("plain owner-check does not look at the Flutter tree", h("owner-check").returncode == 0)
sh("git", "checkout", "--", "lib/f.dart")
expect("owner-check --flutter-clean passes after restoring", h("owner-check", "--flutter-clean").returncode == 0)

# tracked owner file changed without an attributable edit
write("website/src/b.tsx", "b1\nowner b\nb2\nstray\n")
r = h("owner-check")
expect("owner-check fails for an unattributable change to a tracked owner file", r.returncode != 0 and "b.tsx" in r.stderr, r.stderr)
write("website/src/b.tsx", "b1\nowner b\nb2\n")
expect("owner-check passes after restoring", h("owner-check").returncode == 0)

# clean-check
r = h("clean-check", "website/src/c.ts", "lib/f.dart")
expect("clean-check passes on clean paths", r.returncode == 0, r.stdout)
r = h("clean-check", "website/src/c.ts", "website/src/a.tsx")
expect("clean-check fails on a dirty path", r.returncode != 0, r.stdout)
# task id format and the dirty-without-ORIGINAL rule
r = h("snapshot", "7", "website/src/c.ts")
expect("task id must be t<integer>", r.returncode != 0 and "task id" in r.stderr, r.stderr)
r = h("snapshot", "t9", "website/content/source/s.json")
expect("snapshot refuses an owner-dirty file without an ORIGINAL", r.returncode != 0 and "no ORIGINAL" in r.stderr, r.stderr)

# --- owner-line flow on a.tsx
r = h("snapshot", "t20", "website/src/a.tsx")
expect("snapshot t20 ok", r.returncode == 0, r.stderr)
work20 = owner_a.replace(OWNER_LINE, 'export const OWNERONLY = "owner TIME";\n').replace(
    'export const T2 = "head two";\n', 'export const T2 = "head two TIME";\n')
write("website/src/a.tsx", work20)
edits("t20", "website/src/a.tsx", [
    {"old": OWNER_LINE, "new": 'export const OWNERONLY = "owner TIME";\n', "owner_line": True,
     "reason": "owner line holds a raw 400 ms"},
    {"old": 'export const T2 = "head two";\n', "new": 'export const T2 = "head two TIME";\n'},
])
r = h("owner-line-edit", "t20", "website/src/a.tsx")
expect("owner-line-edit registers the owner-line record", r.returncode == 0, r.stderr)
expect("OWNER_LINES.json holds the record", any(x["new"].strip().endswith('"owner TIME";') and x["kind"] == "owner-line"
                                               for x in run_json(".planning/T/owner/OWNER_LINES.json")))
r = h("owner-line-report")
expect("owner-line-report lists reason and present text", "owner line holds a raw 400 ms" in r.stdout and "present" in r.stdout, r.stdout)
r = h("stage", "t20", "website/src/a.tsx")
expect("stage skips the owner-line record and stages the HEAD-line record", r.returncode == 0 and "SKIPPED (owner-line" in r.stdout, r.stdout + r.stderr)
expect("only the file is staged", cached() == "website/src/a.tsx")
diff = sh("git", "diff", "--cached", "-U0", "--", "website/src/a.tsx").stdout
adds = [l for l in diff.splitlines() if l.startswith("+") and not l.startswith("+++")]
rems = [l for l in diff.splitlines() if l.startswith("-") and not l.startswith("---")]
expect("staged diff holds exactly the HEAD-line edit", adds == ['+export const T2 = "head two TIME";'] and rems == ['-export const T2 = "head two";'], diff)
blob = sh("git", "show", ":website/src/a.tsx").stdout
expect("staged blob holds no owner-line text", "OWNERONLY" not in blob and "owner TIME" not in blob and "400ms" not in blob)
expect("working tree keeps the owner-line edit", cur("website/src/a.tsx") == work20)
sh("git", "commit", "-q", "-m", "t20")
c20 = sh("git", "rev-parse", "HEAD").stdout.strip()
expect("committed t20", h("committed", "t20", c20).returncode == 0)
expect("audit t20 ok (the owner-line record is not part of the commit)", h("audit", "t20", "website/src/a.tsx").returncode == 0)
expect("HEAD blob after commit holds no owner line", "OWNERONLY" not in sh("git", "show", "HEAD:website/src/a.tsx").stdout)
r = h("owner-check")
expect("owner-check passes after the commit", r.returncode == 0, r.stderr)

# an owner-line entry whose old text is in HEAD is refused; a staged entry whose old is not in HEAD aborts
r = h("snapshot", "t21", "website/src/a.tsx")
expect("snapshot t21 ok", r.returncode == 0, r.stderr)
edits("t21", "website/src/a.tsx", [{"old": 'export const T1 = "head one";\n', "new": 'export const T1 = "head one TIME";\n', "owner_line": True}])
r = h("owner-line-edit", "t21", "website/src/a.tsx")
expect("owner-line-edit refuses an owner-line entry whose old text is in HEAD", r.returncode != 0 and "OWNER-LINE" in r.stderr, r.stderr)
edits("t21", "website/src/a.tsx", [{"old": 'export const OWNERONLY = "owner TIME";\n', "new": 'export const OWNERONLY = "owner TIME2";\n'}])
before = cached()
r = h("stage", "t21", "website/src/a.tsx")
expect("stage aborts when a HEAD-line entry's old text is not in the HEAD blob (message says OWNER-LINE)",
       r.returncode != 0 and "OWNER-LINE" in r.stderr, r.stderr)
expect("index untouched after the OWNER-LINE abort", cached() == before == "")
edits("t21", "website/src/a.tsx", [{"old": "", "new": "x\n", "owner_line": True}])
r = h("owner-line-edit", "t21", "website/src/a.tsx")
expect("owner-line-edit refuses a new text that is not in the working file", r.returncode != 0, r.stderr)

# held record
r = h("snapshot", "t22", "website/src/a.tsx", "--accept-owner-changes")
expect("snapshot t22 ok", r.returncode == 0, r.stderr)
work22 = work20.replace('export const OWNERONLY = "owner TIME";\n', 'export const OWNERONLY = "owner TIME";\nexport const HELDUSE = OWNERONLY;\n').replace(
    "export const Z = 9;\n", "export const Z = 10;\n")
write("website/src/a.tsx", work22)
edits("t22", "website/src/a.tsx", [
    {"old": "", "new": "export const HELDUSE = OWNERONLY;\n", "hold": "calls the owner line"},
    {"old": "export const Z = 9;\n", "new": "export const Z = 10;\n"},
])
expect("owner-line-edit registers a held record", h("owner-line-edit", "t22", "website/src/a.tsx").returncode == 0)
r = h("stage", "t22", "website/src/a.tsx")
expect("stage skips the held record", r.returncode == 0 and "SKIPPED (held" in r.stdout, r.stdout + r.stderr)
blob = sh("git", "show", ":website/src/a.tsx").stdout
expect("staged blob holds Z = 10 and no held line", "Z = 10" in blob and "HELDUSE" not in blob and "OWNERONLY" not in blob)
sh("git", "commit", "-q", "-m", "t22")
c22 = sh("git", "rev-parse", "HEAD").stdout.strip()
expect("committed t22", h("committed", "t22", c22).returncode == 0)
expect("audit t22 ok", h("audit", "t22", "website/src/a.tsx").returncode == 0)
expect("owner-check passes with a held record present", h("owner-check").returncode == 0)
st = h("status").stdout
expect("status shows ORIGINAL, baseline, owner-line records", "ORIGINAL" in st and "untracked baseline:" in st and "[held]" in st and "[owner-line]" in st, st)
# owner-line text gone missing
write("website/src/a.tsx", work22.replace('export const OWNERONLY = "owner TIME";\n', ""))
r = h("owner-check")
expect("owner-check fails when owner-line text has gone missing", r.returncode != 0 and "owner-line text has gone missing" in r.stderr, r.stderr)
write("website/src/a.tsx", work22)
expect("owner-check passes once restored", h("owner-check").returncode == 0)

# --- wip
write("website/src/c.ts", "c1\nc2\nwip work\n")
r = h("wip-save", "t30", "website/src/c.ts")
expect("wip-save ok", r.returncode == 0, r.stderr)
expect("wip patch and sha256 written", os.path.exists(os.path.join(REPO, ".planning/T/wip/t30.patch")) and os.path.exists(os.path.join(REPO, ".planning/T/wip/t30.sha256"))
       and "+wip work" in read(".planning/T/wip/t30.patch"))
expect("wip-status OK", "OK" in h("wip-status").stdout and "CHANGED" not in h("wip-status").stdout)
expect("wip-verify ok", h("wip-verify", "t30").returncode == 0)
write("website/src/c.ts", "c1\nc2\nwip work\nmore\n")
r = h("wip-verify", "t30")
expect("wip-verify fails after a working file changed", r.returncode != 0 and "CHANGED" in r.stdout, r.stdout)
expect("wip-status shows CHANGED", "CHANGED" in h("wip-status").stdout)
os.remove(os.path.join(REPO, "website/src/c.ts"))
expect("wip-status shows MISSING", "MISSING" in h("wip-status").stdout)
write("website/src/c.ts", "c1\nc2\nwip work\n")
expect("wip-verify ok again", h("wip-verify", "t30").returncode == 0)
expect("wip-verify fails for a task without wip", h("wip-verify", "t31").returncode != 0)
r = h("snapshot", "t32", "website/src/c.ts")
expect("snapshot of a wip file (clean at plan time, dirty from wip) is allowed", r.returncode == 0, r.stderr)
sh("git", "checkout", "--", "website/src/c.ts")

# --- the real record of what the helper refused never reached the index
expect("index is empty at the end of section B", cached() == "")

print("\nSELF-TEST " + ("FAILED: %s" % fails if fails else "PASSED"))
sys.exit(1 if fails else 0)

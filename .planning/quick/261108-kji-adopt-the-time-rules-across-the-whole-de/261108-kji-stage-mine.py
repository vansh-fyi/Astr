#!/usr/bin/env python3
"""Planning-only staging helper for quick task 261108-kji (never committed).

Derived from the proven 261108-fvd helper. It stages ONLY the hunks a task authored into files that were
already dirty (owner changes) before the work began, guards the owner's untracked files, accepts Flutter
paths (the Flutter tree is clean, plain `git add` is used there), and proves owner hunks intact. The
recorded edit list is the single definition of "lines this task wrote". The task dir is the directory of
this file: owner snapshots in owner/, edit records in edits/, wip backups in wip/, baselines in baseline/.

Task ids are `t` followed by an integer (t031, t131 ...); they are compared as integers.

  original <path>                         record the pre-plan owner copy of a tracked dirty file (once)
  original-all                            run `original` for every modified tracked file under website/
                                          (outside website/content/source), lib/ and test/
  classify <path>...                      clean | owner-dirty (ORIGINAL recorded / NO ORIGINAL) | untracked;
                                          fails for an owner-dirty file without an ORIGINAL
  snapshot <task> <path> [--accept-owner-changes] [--from-reconstruction FILE]
  stage <task> <path> [--replay]          stage HEAD blob + the task's HEAD-line edits only; owner-line and
                                          held records are skipped and printed
  committed <task> <commit>
  audit <task> <path> [--allow-removed-prefix TEXT ...]
  created <path>                          register a file the plans add (so owner-check accepts it)
  baseline-untracked                      record sha256 of every untracked file outside .planning/ (once)
  untracked-snapshot <task> <path>        read-only copy of an untracked owner file + allowed-edit mark
  untracked-report                        diff first snapshot -> working for every allowed-edit file
  clean-check <path>...                   fail unless `git status --porcelain -- <path>` is empty
  owner-check [--flutter-clean]           index empty; untracked owner files intact; no unrecorded new
                                          file; tracked owner hunks intact; owner-line text still present
  owner-line-edit <task> <path>           register the task's owner_line / hold records for the file
  owner-line-report                       every owner-line and held record with reason and working text
  wip-save <task> <path>...               patch + sha256 backup of uncommitted work
  wip-status                              OK / CHANGED / MISSING for every saved wip file
  wip-verify <task>                       non-zero unless every file of the saved wip still matches
  status

Edit record: <T>/edits/<task>__<flat>.json, a JSON array of objects:
  old, new           exact text replaced / written in the WORKING file ("" old = pure insertion)
  head_old, head_new optional; the equivalent text against the HEAD blob, used with --replay when
                     the owner and this plan changed the same line. The inserted token(s) must be
                     identical on both sides (checked), so the staged line equals HEAD's line plus
                     only this plan's tokens.
  owner_line: true   the edit is to text that exists only in the owner's working tree (not in HEAD): it is
                     registered as working-tree only and `stage` never stages it
  hold: "<reason>"   the edit depends on an owner-line edit and is held with it: never staged
  reason             free text for the hand-off
"""
import difflib
import hashlib
import json
import os
import re
import shutil
import stat
import subprocess
import sys
from collections import Counter

TASK_DIR = os.path.dirname(os.path.abspath(__file__))
OWNER_DIR = os.path.join(TASK_DIR, "owner")
EDITS_DIR = os.path.join(TASK_DIR, "edits")
WIP_DIR = os.path.join(TASK_DIR, "wip")
BASELINE_DIR = os.path.join(TASK_DIR, "baseline")
MANIFEST = os.path.join(OWNER_DIR, "MANIFEST.json")
OWNER_LINES = os.path.join(OWNER_DIR, "OWNER_LINES.json")
UNTRACKED_SHA_FILE = os.path.join(BASELINE_DIR, "untracked-owner.sha256")

# Only the planning folder and the rule files are refused. The Flutter paths are allowed: the Flutter tree is
# clean, so plain `git add` is used there and the helper only records and checks it.
FORBIDDEN_PREFIXES = (".planning/",)
FORBIDDEN_BASENAMES = ("AGENTS.md", "CLAUDE.md")
# New untracked files under these must be recorded as created by a plan.
NEW_FILE_PREFIXES = ("website/content/components/", "lib/", "test/")
TASK_RE = re.compile(r"^t(\d+)$")


def die(msg, code=2):
    print("ABORT: " + msg, file=sys.stderr)
    sys.exit(code)


def git(*args, input_bytes=None, check=True):
    r = subprocess.run(["git", *args], cwd=REPO, input=input_bytes, capture_output=True)
    if check and r.returncode != 0:
        die("git %s failed: %s" % (" ".join(args), r.stderr.decode("utf-8", "replace")))
    return r


REPO = subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True).stdout.strip()
if not REPO:
    die("not inside a git repository")


def flat(path):
    return path.replace("/", "__")


def sha_bytes(b):
    return hashlib.sha256(b).hexdigest()


def sha_file(p):
    with open(p, "rb") as f:
        return sha_bytes(f.read())


def norm_path(path):
    p = os.path.normpath(path)
    if os.path.isabs(p):
        p = os.path.relpath(p, REPO)
    if p.startswith(".."):
        die("path outside the repository: " + path)
    return p


def check_allowed(path):
    p = norm_path(path)
    if p.startswith(FORBIDDEN_PREFIXES) or os.path.basename(p) in FORBIDDEN_BASENAMES:
        die("forbidden path (this helper never touches it): " + p)
    return p


def check_task(task):
    if not TASK_RE.match(task):
        die("task id must be `t` followed by an integer, got %r" % task)
    return task


def task_num(task):
    return int(task[1:])


def load_manifest():
    if os.path.exists(MANIFEST):
        with open(MANIFEST) as f:
            return json.load(f)
    return {"files": {}, "commits": {}}


def save_manifest(m):
    os.makedirs(OWNER_DIR, exist_ok=True)
    with open(MANIFEST, "w") as f:
        json.dump(m, f, indent=2, sort_keys=True)
        f.write("\n")


def load_owner_lines():
    if os.path.exists(OWNER_LINES):
        with open(OWNER_LINES) as f:
            return json.load(f)
    return []


def save_owner_lines(recs):
    os.makedirs(OWNER_DIR, exist_ok=True)
    with open(OWNER_LINES, "w") as f:
        json.dump(recs, f, indent=2, sort_keys=True)
        f.write("\n")


def work_path(p):
    return os.path.join(REPO, p)


def head_blob_id(p):
    r = git("rev-parse", "HEAD:" + p, check=False)
    return r.stdout.decode().strip() if r.returncode == 0 else None


def read_lines(path):
    with open(path, "rb") as f:
        return f.read().decode("utf-8").splitlines(keepends=True)


def read_text(path):
    with open(path, "rb") as f:
        return f.read().decode("utf-8", "replace")


def strip_nl(s):
    return s[:-1] if s.endswith("\n") else s


def ro_copy(src, dst):
    if os.path.exists(dst):
        die("refusing to overwrite " + dst)
    shutil.copyfile(src, dst)
    os.chmod(dst, stat.S_IRUSR | stat.S_IRGRP | stat.S_IROTH)


def untracked_files():
    """Untracked, not ignored files outside .planning/ (one entry per file)."""
    r = git("ls-files", "--others", "--exclude-standard", "-z")
    out = [x for x in r.stdout.decode("utf-8", "replace").split("\0") if x]
    return sorted(x for x in out if not x.startswith(".planning/"))


def is_tracked(p):
    return git("ls-files", "--error-unmatch", "--", p, check=False).returncode == 0


def porcelain(p):
    return git("status", "--porcelain", "--", p).stdout.decode("utf-8", "replace").strip()


def wip_entries():
    """{task: [(sha, path), ...]} from wip/<task>.sha256 (shasum format)."""
    out = {}
    if os.path.isdir(WIP_DIR):
        for f in sorted(os.listdir(WIP_DIR)):
            if not f.endswith(".sha256"):
                continue
            rows = []
            with open(os.path.join(WIP_DIR, f)) as fh:
                for line in fh:
                    line = line.rstrip("\n")
                    if line:
                        sha, path = line.split("  ", 1)
                        rows.append((sha, path))
            out[f[:-len(".sha256")]] = rows
    return out


def in_wip(p):
    return any(path == p for rows in wip_entries().values() for _, path in rows)


def is_skipped(e):
    return bool(e.get("owner_line")) or bool(e.get("hold"))


def skip_kind(e):
    return "owner-line" if e.get("owner_line") else "held"


# ---------------------------------------------------------------- commands

def cmd_original(args):
    if len(args) != 1:
        die("usage: original <path>")
    p = check_allowed(args[0])
    m = load_manifest()
    ent = m["files"].setdefault(p, {})
    if "original" in ent:
        die("original already recorded for " + p)
    if not os.path.isfile(work_path(p)):
        die("no such file: " + p)
    os.makedirs(OWNER_DIR, exist_ok=True)
    dst = os.path.join(OWNER_DIR, "ORIGINAL__" + flat(p))
    ro_copy(work_path(p), dst)
    ent["original"] = {"file": os.path.basename(dst), "sha256": sha_file(dst), "head_blob": head_blob_id(p)}
    save_manifest(m)
    print("original recorded: %s sha256=%s head_blob=%s" % (p, ent["original"]["sha256"], ent["original"]["head_blob"]))


def modified_tracked_in_scope():
    r = git("status", "--porcelain", "-uno", "-z")
    toks = r.stdout.decode("utf-8", "replace").split("\0")
    out, skip_next, notes = [], False, []
    for t in toks:
        if skip_next:
            skip_next = False
            continue
        if len(t) < 4:
            continue
        xy, path = t[:2], t[3:]
        if xy[0] in "RC":
            skip_next = True
        in_scope = (path.startswith("website/") and not path.startswith("website/content/source/")) \
            or path.startswith("lib/") or path.startswith("test/")
        if not in_scope:
            continue
        if "D" in xy:
            notes.append("deleted in the working tree, not recorded: " + path)
            continue
        if "M" in xy or "A" in xy:
            out.append(path)
    return sorted(set(out)), notes


def cmd_original_all(args):
    if args:
        die("usage: original-all")
    paths, notes = modified_tracked_in_scope()
    m = load_manifest()
    done, skipped = [], []
    for p in paths:
        if "original" in m["files"].get(p, {}):
            skipped.append(p)
            continue
        cmd_original([p])
        m = load_manifest()
        done.append(p)
    for n in notes:
        print("NOTE: " + n)
    print("original-all: %d recorded, %d already recorded" % (len(done), len(skipped)))
    for p in paths:
        print("  " + p)


def cmd_classify(args):
    if not args:
        die("usage: classify <path>...")
    m = load_manifest()
    bad = 0
    for a in args:
        p = norm_path(a)
        if not os.path.exists(work_path(p)) and not is_tracked(p):
            print("%s: missing" % p)
            bad += 1
            continue
        if not is_tracked(p):
            print("%s: untracked" % p)
            continue
        if not porcelain(p):
            print("%s: clean" % p)
            continue
        if "original" in m["files"].get(p, {}):
            print("%s: owner-dirty (ORIGINAL recorded)" % p)
        else:
            print("%s: owner-dirty (NO ORIGINAL recorded)" % p)
            bad += 1
    sys.exit(1 if bad else 0)


def expected_prior_sha(ent):
    """sha the working file should have at this point: latest committed afterSha, else ORIGINAL."""
    best = None
    for task, c in ent.get("committed", {}).items():
        if best is None or task_num(task) > task_num(best[0]):
            best = (task, c["afterSha"])
    if best:
        return best[1], "afterSha of " + best[0]
    if "original" in ent:
        return ent["original"]["sha256"], "ORIGINAL"
    return None, None


def extra_ok_shas(p, ent):
    """Working shas that are known and explained: owner-line registrations and saved wip."""
    s = set(ent.get("ol_shas", []))
    for rows in wip_entries().values():
        for sha, path in rows:
            if path == p:
                s.add(sha)
    return s


def cmd_snapshot(args):
    accept = "--accept-owner-changes" in args
    recon = None
    rest = []
    i = 0
    while i < len(args):
        if args[i] == "--accept-owner-changes":
            pass
        elif args[i] == "--from-reconstruction":
            recon = args[i + 1]
            i += 1
        else:
            rest.append(args[i])
        i += 1
    if len(rest) != 2:
        die("usage: snapshot <task> <path> [--accept-owner-changes] [--from-reconstruction FILE]")
    task, p = check_task(rest[0]), check_allowed(rest[1])
    if not is_tracked(p):
        die("%s is untracked: use untracked-snapshot" % p)
    m = load_manifest()
    ent = m["files"].setdefault(p, {})
    if task in ent.get("snapshots", {}):
        die("snapshot %s for %s already exists (immutable; never re-snapshot after editing began)" % (task, p))
    if porcelain(p) and "original" not in ent and not in_wip(p):
        die("%s is owner-dirty and has no ORIGINAL recorded (run original/original-all before any edit)" % p)
    dst = os.path.join(OWNER_DIR, "%s__%s" % (task, flat(p)))
    if os.path.exists(dst):
        die("snapshot file exists: " + dst)
    src = recon or work_path(p)
    if recon is None:
        want, what = expected_prior_sha(ent)
        have = sha_file(src)
        if want and have != want and have not in extra_ok_shas(p, ent) and not accept:
            print("working sha %s" % have, file=sys.stderr)
            print("expected   %s (%s)" % (want, what), file=sys.stderr)
            die("working copy differs from what this plan last saw; read the diff, confirm it holds no line this "
                "plan wrote, then re-run with --accept-owner-changes")
    os.makedirs(OWNER_DIR, exist_ok=True)
    ro_copy(src, dst)
    ent.setdefault("snapshots", {})[task] = {"file": os.path.basename(dst), "sha256": sha_file(dst),
                                             "reconstructed": recon is not None}
    save_manifest(m)
    print("snapshot %s recorded: %s sha256=%s" % (task, p, ent["snapshots"][task]["sha256"]))


def load_edits(task, p):
    f = os.path.join(EDITS_DIR, "%s__%s.json" % (task, flat(p)))
    if not os.path.exists(f):
        die("no edit record: " + f)
    with open(f) as fh:
        edits = json.load(fh)
    if not isinstance(edits, list) or not edits:
        die("edit record empty or not an array: " + f)
    for e in edits:
        if "old" not in e or "new" not in e:
            die("every edit needs old and new")
        if e.get("hold") is not None and not (isinstance(e["hold"], str) and e["hold"].strip()):
            die("a hold entry needs a non-empty reason string")
    return edits


def lines_of(text):
    return [strip_nl(l) for l in text.splitlines(keepends=True)] if text else []


def inserted_token(a, b):
    """The text inserted between the common prefix and common suffix of a and b."""
    i = 0
    while i < len(a) and i < len(b) and a[i] == b[i]:
        i += 1
    j = 0
    while j < len(a) - i and j < len(b) - i and a[len(a) - 1 - j] == b[len(b) - 1 - j]:
        j += 1
    return a[i:len(a) - j], b[i:len(b) - j]


def make_hunks(snap, work, ctx=3):
    sm = difflib.SequenceMatcher(None, snap, work, autojunk=False)
    hunks = []
    for group in sm.get_grouped_opcodes(ctx):
        i1, i2 = group[0][1], group[-1][2]
        j1, j2 = group[0][3], group[-1][4]
        removed, added = [], []
        for tag, a1, a2, b1, b2 in group:
            if tag in ("replace", "delete"):
                removed += snap[a1:a2]
            if tag in ("replace", "insert"):
                added += work[b1:b2]
        # first/last change positions inside the group
        first = next(op for op in group if op[0] != "equal")
        last = [op for op in group if op[0] != "equal"][-1]
        hunks.append({
            "snap_start": first[1], "snap_end": last[2],
            "work_start": first[3], "work_end": last[4],
            "ctx_before": snap[max(i1, 0):first[1]] if group[0][0] == "equal" else [],
            "ctx_after": snap[last[2]:i2] if group[-1][0] == "equal" else [],
            "snap_block": snap[first[1]:last[2]],
            "work_block": work[first[3]:last[4]],
            "removed": [strip_nl(x) for x in removed], "added": [strip_nl(x) for x in added],
        })
    return hunks


def find_positions(head, before, block, after):
    seq = before + block + after
    n = len(seq)
    out = []
    if n == 0:
        return out
    for pos in range(0, len(head) - n + 1):
        if head[pos:pos + n] == seq:
            out.append(pos + len(before))
    return out


def locate(head, h):
    """Return the index in head where h['snap_block'] sits, trying contexts of decreasing size."""
    nb, na = len(h["ctx_before"]), len(h["ctx_after"])
    for k in range(max(nb, na), -1, -1):
        before = h["ctx_before"][max(nb - k, 0):]
        after = h["ctx_after"][:k]
        pos = find_positions(head, before, h["snap_block"], after)
        if len(pos) == 1:
            return pos[0], k
        if len(pos) > 1:
            best = sorted(pos, key=lambda x: abs(x - h["snap_start"]))
            if abs(best[0] - h["snap_start"]) < abs(best[1] - h["snap_start"]):
                return best[0], k
    return None, None


def index_entry(p):
    r = git("ls-files", "-s", "--", p)
    line = r.stdout.decode().strip()
    if not line:
        die("path is not in the index: " + p)
    meta, _ = line.split("\t", 1)
    mode, sha, stg = meta.split()
    return mode, sha


def cached_diff_lines(p):
    r = git("diff", "--cached", "-U0", "--", p)
    add, rem = [], []
    for l in r.stdout.decode("utf-8", "replace").splitlines():
        if l.startswith("+++") or l.startswith("---"):
            continue
        if l.startswith("+"):
            add.append(l[1:])
        elif l.startswith("-"):
            rem.append(l[1:])
    n = git("diff", "--cached", "--numstat", "--", p).stdout.decode().split()
    return add, rem, (n[0], n[1]) if len(n) >= 2 else ("0", "0")


def effective_work(snap, work_raw, skipped):
    """The working file with every skipped (owner-line / held) change reverted to the snapshot text.

    Changes are matched at opcode level against the skipped records (exact removed and added lines), so
    insertions, replacements and deletions all work; a change that does not match any skipped record is
    kept (and then judged by the staged-edit gate)."""
    pool = [(lines_of(e["old"]), lines_of(e["new"]), e) for e in skipped]
    sm = difflib.SequenceMatcher(None, snap, work_raw, autojunk=False)
    out = []
    for tag, a1, a2, b1, b2 in sm.get_opcodes():
        if tag == "equal":
            out += work_raw[b1:b2]
            continue
        rem = [strip_nl(x) for x in snap[a1:a2]]
        add = [strip_nl(x) for x in work_raw[b1:b2]]
        hit = next((i for i, (o, n, _) in enumerate(pool) if o == rem and n == add), None)
        if hit is not None:
            pool.pop(hit)
            out += snap[a1:a2]
        else:
            out += work_raw[b1:b2]
    if pool:
        for _, _, e in pool:
            print("NOT FOUND AS A SEPARATE CHANGE: " + (e["new"] or e["old"])[:160], file=sys.stderr)
        die("an owner-line or held record is not present as a separate change between the snapshot and the "
            "working file (adjacent to another edit, or not made yet); index untouched")
    return out


def cmd_stage(args):
    replay = "--replay" in args
    rest = [a for a in args if a != "--replay"]
    if len(rest) != 2:
        die("usage: stage <task> <path> [--replay]")
    task, p = check_task(rest[0]), check_allowed(rest[1])
    m = load_manifest()
    ent = m["files"].get(p)
    if not ent or task not in ent.get("snapshots", {}):
        die("no snapshot %s for %s" % (task, p))
    snapf = os.path.join(OWNER_DIR, ent["snapshots"][task]["file"])
    if sha_file(snapf) != ent["snapshots"][task]["sha256"]:
        die("snapshot sha mismatch for " + snapf)
    hr = git("show", "HEAD:" + p, check=False)
    if hr.returncode != 0:
        die("not tracked at HEAD (use git add on an explicit path instead): " + p)
    if "original" not in ent and git("hash-object", snapf).stdout.decode().strip() != head_blob_id(p) \
            and not in_wip(p):
        die("%s was owner-dirty at snapshot time and has no ORIGINAL recorded" % p)
    all_edits = load_edits(task, p)
    skipped = [e for e in all_edits if is_skipped(e)]
    edits = [e for e in all_edits if not is_skipped(e)]
    for e in skipped:
        print("SKIPPED (%s, working tree only): %s" % (skip_kind(e), e.get("hold") or e.get("reason") or
                                                        (e["new"] or e["old"]).strip()[:100]))
    if not edits:
        die("every record of %s for %s is owner-line or held; nothing to stage" % (task, p))
    snap = read_lines(snapf)
    work_raw = read_lines(work_path(p))
    head = hr.stdout.decode("utf-8").splitlines(keepends=True)
    head_text = "".join(head)

    # A HEAD-line edit must be to text that is in the HEAD blob.
    for e in edits:
        is_replay = e.get("head_old") is not None and e.get("head_new") is not None
        if not is_replay and e["old"] and e["old"] not in head_text:
            die("OWNER-LINE: the old text of a staged edit is not in the HEAD blob (it is an owner line; mark the "
                "record owner_line): " + e["old"].strip()[:140])

    work = effective_work(snap, work_raw, skipped) if skipped else work_raw

    # What the recorded edits allow.
    allow_add = Counter()
    allow_rem = Counter()
    replay_edits = [e for e in edits if e.get("head_old") is not None and e.get("head_new") is not None]
    for e in edits:
        for l in lines_of(e["new"]):
            allow_add[l] += 1
        for l in lines_of(e["old"]):
            allow_rem[l] += 1
    if replay_edits and not replay:
        die("edit record has replay edits (head_old/head_new); re-run with --replay")
    if replay:
        for e in replay_edits:
            a, b = inserted_token(e["old"], e["new"])
            c, d = inserted_token(e["head_old"], e["head_new"])
            if (a, b) != (c, d) or not b:
                die("replay edit inserts different tokens on the working side %r and the HEAD side %r" % ((a, b), (c, d)))
            if a != "":
                die("replay edits must be pure token insertions into the line; got a replaced span %r" % a)
            if head_text_count(head, e["head_old"]) != 1:
                die("replay: head_old must occur exactly once in the HEAD blob")

    hunks = make_hunks(snap, work)
    if not hunks:
        die("no difference between the snapshot and the working file (owner-line and held changes excluded); "
            "nothing to stage")

    # Classify hunks, enforce the edit list as a multiset.
    rep_old = Counter()
    rep_new = Counter()
    for e in (replay_edits if replay else []):
        for l in lines_of(e["old"]):
            rep_old[l] += 1
        for l in lines_of(e["new"]):
            rep_new[l] += 1
    normal, replay_h = [], []
    for h in hunks:
        if replay and h["removed"] and Counter(h["removed"]) <= rep_old and Counter(h["added"]) <= rep_new:
            replay_h.append(h)
        else:
            normal.append(h)
    got_add = Counter()
    got_rem = Counter()
    for h in hunks:
        got_add.update(h["added"])
        got_rem.update(h["removed"])
    bad_add = [l for l in got_add if got_add[l] > allow_add[l]]
    bad_rem = [l for l in got_rem if got_rem[l] > allow_rem[l]]
    if bad_add or bad_rem:
        for l in bad_add:
            print("UNRECORDED ADDED LINE : " + l[:200], file=sys.stderr)
        for l in bad_rem:
            print("UNRECORDED REMOVED LINE: " + l[:200], file=sys.stderr)
        die("the snapshot-to-working diff holds lines that no recorded edit authored (index untouched)")
    if replay:
        for e in replay_edits:
            found = any(Counter(lines_of(e["old"])) <= Counter(h["removed"]) for h in replay_h)
            if not found:
                die("replay edit not found as a removed line in the diff: " + e["old"][:80])

    # Print the patch (review).
    print("=== PATCH %s %s (snapshot -> working; %d hunk(s), %d replay, %d skipped record(s)) ===" % (
        task, p, len(hunks), len(replay_h), len(skipped)))
    for h in hunks:
        print("@@ snapshot line %d @@%s" % (h["snap_start"] + 1, "  [replay]" if h in replay_h else ""))
        for l in h["removed"]:
            print("-" + l)
        for l in h["added"]:
            print("+" + l)

    # Build the target text from the HEAD blob.
    placed = []
    for h in normal:
        pos, k = locate(head, h)
        if pos is None:
            die("cannot place a hunk against the HEAD blob (context differs); index untouched. Snapshot line %d" % (h["snap_start"] + 1))
        placed.append((pos, h, k))
    placed.sort(key=lambda x: x[0], reverse=True)
    target = list(head)
    exp_add, exp_rem = [], []
    for pos, h, k in placed:
        n = len(h["snap_block"])
        target[pos:pos + n] = h["work_block"]
    target_text = "".join(target)
    for pos, h, k in sorted(placed, key=lambda x: x[0]):
        exp_add += h["added"]
        exp_rem += h["removed"]
        print("placed hunk (snapshot line %d) at HEAD line %d with context %d" % (h["snap_start"] + 1, pos + 1, k))
    if replay:
        for e in replay_edits:
            if target_text.count(e["head_old"]) != 1:
                die("replay: head_old not unique in the target")
            target_text = target_text.replace(e["head_old"], e["head_new"], 1)
            exp_rem += lines_of(e["head_old"])
            exp_add += lines_of(e["head_new"])
            print("replayed on HEAD: +%d chars" % (len(e["head_new"]) - len(e["head_old"])))

    # Write blob, set index, verify, roll back on any difference.
    prev_mode, prev_sha = index_entry(p)
    new_sha = git("hash-object", "-w", "--stdin", input_bytes=target_text.encode("utf-8")).stdout.decode().strip()
    git("update-index", "--cacheinfo", "%s,%s,%s" % (prev_mode, new_sha, p))
    add, rem, (na, nd) = cached_diff_lines(p)
    ok = Counter(add) == Counter(exp_add) and Counter(rem) == Counter(exp_rem) \
        and int(na) == len(exp_add) and int(nd) == len(exp_rem)
    if ok and skipped:
        # an owner-line or held text must never reach the index
        for e in skipped:
            for l in lines_of(e["new"]):
                if l.strip() and l in Counter(add) and l not in allow_add:
                    ok = False
    if not ok:
        git("update-index", "--cacheinfo", "%s,%s,%s" % (prev_mode, prev_sha, p))
        die("post-check mismatch between the cached diff and the printed patch; index restored. "
            "cached +%s -%s, expected +%d -%d" % (na, nd, len(exp_add), len(exp_rem)))
    print("=== STAGED %s: +%d -%d (numstat %s %s) matches the printed patch ===" % (p, len(add), len(rem), na, nd))
    r = git("diff", "--cached", "-U1", "--", p)
    print(r.stdout.decode("utf-8", "replace"))
    ent.setdefault("staged", {})[task] = {"blob": new_sha}
    save_manifest(m)


def head_text_count(head_lines, s):
    return "".join(head_lines).count(s)


def cmd_committed(args):
    if len(args) != 2:
        die("usage: committed <task> <commit>")
    task, commit = check_task(args[0]), args[1]
    full = git("rev-parse", commit).stdout.decode().strip()
    m = load_manifest()
    done = []
    for p, ent in m["files"].items():
        if task in ent.get("staged", {}) and task not in ent.get("committed", {}):
            ent.setdefault("committed", {})[task] = {"commit": full, "afterSha": sha_file(work_path(p))}
            done.append(p)
    m.setdefault("commits", {})[task] = full
    save_manifest(m)
    print("committed %s = %s; afterSha recorded for: %s" % (task, full, ", ".join(done) or "(no dirty files)"))


def cmd_audit(args):
    prefixes = []
    rest = []
    i = 0
    while i < len(args):
        if args[i] == "--allow-removed-prefix":
            prefixes.append(args[i + 1])
            i += 1
        else:
            rest.append(args[i])
        i += 1
    if len(rest) != 2:
        die("usage: audit <task> <path> [--allow-removed-prefix TEXT ...]")
    task, p = check_task(rest[0]), check_allowed(rest[1])
    commit = load_manifest().get("commits", {}).get(task)
    if not commit:
        die("task %s has no recorded commit (run committed first)" % task)
    edits = [e for e in load_edits(task, p) if not is_skipped(e)]
    r = git("diff", commit + "~1", commit, "-U0", "--", p)
    add, rem = [], []
    for l in r.stdout.decode("utf-8", "replace").splitlines():
        if l.startswith("+++") or l.startswith("---"):
            continue
        if l.startswith("+"):
            add.append(l[1:])
        elif l.startswith("-"):
            rem.append(l[1:])
    allow_add, allow_rem = Counter(), Counter()
    must = Counter()
    for e in edits:
        has_head = e.get("head_old") is not None and e.get("head_new") is not None
        new_t = e["head_new"] if has_head else e["new"]
        old_t = e["head_old"] if has_head else e["old"]
        for l in lines_of(new_t):
            allow_add[l] += 1
            if l.strip():
                must[l] += 1
        for l in lines_of(old_t):
            allow_rem[l] += 1
    fails = []
    ca = Counter(add)
    for l, c in ca.items():
        if c > allow_add[l]:
            fails.append("added line not in the edit record: " + l[:160])
    for l in rem:
        if allow_rem[l] > 0:
            allow_rem[l] -= 1
        elif not any(l.startswith(pf) for pf in prefixes):
            fails.append("removed line not in the edit record: " + l[:160])
    for l, c in must.items():
        if ca[l] < c:
            fails.append("recorded line missing from the commit: " + l[:160])
    if fails:
        for f in fails:
            print("AUDIT FAIL: " + f, file=sys.stderr)
        sys.exit(1)
    print("audit ok %s %s: +%d -%d" % (task, p, len(add), len(rem)))


def cmd_created(args):
    if len(args) != 1:
        die("usage: created <path>")
    p = check_allowed(args[0])
    if not os.path.isfile(work_path(p)):
        die("no such file: " + p)
    m = load_manifest()
    lst = m.setdefault("created", [])
    if p not in lst:
        lst.append(p)
        save_manifest(m)
    print("created recorded: " + p)


def cmd_baseline_untracked(args):
    if args:
        die("usage: baseline-untracked")
    m = load_manifest()
    if "untracked_baseline" in m or os.path.exists(UNTRACKED_SHA_FILE):
        die("untracked baseline already recorded (never overwritten)")
    base = {}
    for p in untracked_files():
        wp = work_path(p)
        if os.path.isfile(wp):
            base[p] = sha_file(wp)
    os.makedirs(BASELINE_DIR, exist_ok=True)
    with open(UNTRACKED_SHA_FILE, "w") as f:
        for p in sorted(base):
            f.write("%s  %s\n" % (base[p], p))
    m["untracked_baseline"] = base
    save_manifest(m)
    print("untracked baseline recorded: %d files -> %s" % (len(base), os.path.relpath(UNTRACKED_SHA_FILE, REPO)))


def cmd_untracked_snapshot(args):
    accept = "--accept-owner-changes" in args
    rest = [a for a in args if a != "--accept-owner-changes"]
    if len(rest) != 2:
        die("usage: untracked-snapshot <task> <path>")
    task, p = check_task(rest[0]), check_allowed(rest[1])
    if is_tracked(p):
        die("%s is tracked: use snapshot (untracked-snapshot is for untracked owner files only)" % p)
    if not os.path.isfile(work_path(p)):
        die("no such file: " + p)
    if p not in untracked_files():
        die("%s is not an untracked, non-ignored file" % p)
    m = load_manifest()
    ent = m["files"].setdefault(p, {})
    snaps = ent.setdefault("untracked_snapshots", {})
    if task in snaps:
        die("untracked snapshot %s for %s already exists" % (task, p))
    have = sha_file(work_path(p))
    base = m.get("untracked_baseline", {})
    if not snaps and p in base and base[p] != have and not accept:
        die("working sha differs from the untracked baseline; the owner edited it. Read the diff, then re-run with "
            "--accept-owner-changes")
    dst = os.path.join(OWNER_DIR, "UNTRACKED__%s__%s" % (task, flat(p)))
    os.makedirs(OWNER_DIR, exist_ok=True)
    ro_copy(work_path(p), dst)
    snaps[task] = {"file": os.path.basename(dst), "sha256": sha_file(dst)}
    ent["allowed_edit"] = True
    save_manifest(m)
    print("untracked snapshot %s recorded: %s sha256=%s (allowed-edit)" % (task, p, snaps[task]["sha256"]))


def cmd_untracked_report(args):
    m = load_manifest()
    n = 0
    for p, ent in sorted(m["files"].items()):
        if not ent.get("allowed_edit"):
            continue
        n += 1
        snaps = ent.get("untracked_snapshots", {})
        first = min(snaps, key=task_num)
        old = read_text(os.path.join(OWNER_DIR, snaps[first]["file"])).splitlines(keepends=True)
        new = read_text(work_path(p)).splitlines(keepends=True) if os.path.exists(work_path(p)) else []
        print("=== %s (first snapshot %s -> working tree) ===" % (p, first))
        d = list(difflib.unified_diff(old, new, "snapshot " + first, "working", n=2))
        sys.stdout.write("".join(d) if d else "(no change)\n")
    if not n:
        print("no allowed-edit untracked files")


def cmd_clean_check(args):
    if not args:
        die("usage: clean-check <path>...")
    bad = 0
    for a in args:
        p = norm_path(a)
        st = porcelain(p)
        if st:
            print("NOT CLEAN: " + st)
            bad += 1
        else:
            print("clean: " + p)
    sys.exit(1 if bad else 0)


def allowed_tracked_shas(p, ent):
    s = set()
    best = None
    for task, c in ent.get("committed", {}).items():
        if best is None or task_num(task) > task_num(best[0]):
            best = (task, c["afterSha"])
    if best:
        s.add(best[1])
    snaps = ent.get("snapshots", {})
    if snaps:
        s.add(snaps[max(snaps, key=task_num)]["sha256"])
    if "original" in ent:
        s.add(ent["original"]["sha256"])
    if ent.get("ol_shas"):
        s.add(ent["ol_shas"][-1])
    s |= extra_ok_shas(p, ent)
    return s


def cmd_owner_check(args):
    flutter = "--flutter-clean" in args
    if [a for a in args if a != "--flutter-clean"]:
        die("usage: owner-check [--flutter-clean]")
    m = load_manifest()
    fails = []
    cached = git("diff", "--cached", "--name-only").stdout.decode().strip()
    if cached:
        fails.append("the index is not empty: " + cached.replace("\n", ", "))
    base = m.get("untracked_baseline")
    n_unt = 0
    if base is None:
        fails.append("no untracked baseline recorded (run baseline-untracked)")
        base = {}
    for path, sha in sorted(base.items()):
        ent = m["files"].get(path, {})
        wp = work_path(path)
        n_unt += 1
        if not os.path.isfile(wp):
            fails.append("untracked owner file is gone: " + path)
        elif sha_file(wp) != sha and not ent.get("allowed_edit"):
            fails.append("untracked owner file changed without being recorded as allowed-edit: " + path)
    created = set(m.get("created", []))
    for path in untracked_files():
        if path.startswith(NEW_FILE_PREFIXES) and path not in base and path not in created:
            fails.append("new untracked file not recorded as created by a plan: " + path)
    n_trk = 0
    for p, ent in sorted(m["files"].items()):
        if ent.get("untracked_snapshots"):
            continue
        shas = allowed_tracked_shas(p, ent)
        if not shas:
            continue
        n_trk += 1
        wp = work_path(p)
        if not os.path.isfile(wp):
            fails.append("tracked file recorded in the manifest is gone: " + p)
        elif sha_file(wp) not in shas:
            fails.append("tracked file differs from every recorded state (latest afterSha, snapshot, ORIGINAL, "
                         "owner-line registration, wip): " + p)
    n_ol = 0
    for r in load_owner_lines():
        n_ol += 1
        wp = work_path(r["path"])
        if r["new"].strip() and (not os.path.isfile(wp) or r["new"] not in read_text(wp)):
            fails.append("owner-line text has gone missing from the working tree: %s (%s)" % (r["path"], r["new"].strip()[:80]))
    if flutter:
        st = git("status", "--porcelain", "--", "lib", "test", "website/content/flutter").stdout.decode().strip()
        if st:
            fails.append("the Flutter tree is not clean: " + st.replace("\n", ", "))
    if fails:
        for f in fails:
            print("OWNER-CHECK FAIL: " + f, file=sys.stderr)
        sys.exit(1)
    print("owner-check ok: index empty, %d untracked owner files intact, %d tracked files match a recorded state, "
          "%d owner-line record(s) present%s" % (n_unt, n_trk, n_ol, ", Flutter tree clean" if flutter else ""))


def cmd_owner_line_edit(args):
    if len(args) != 2:
        die("usage: owner-line-edit <task> <path>")
    task, p = check_task(args[0]), check_allowed(args[1])
    m = load_manifest()
    ent = m["files"].get(p)
    if not ent or task not in ent.get("snapshots", {}):
        die("no snapshot %s for %s (snapshot before the first edit)" % (task, p))
    snap_text = read_text(os.path.join(OWNER_DIR, ent["snapshots"][task]["file"]))
    if not os.path.isfile(work_path(p)):
        die("no such file: " + p)
    work_text = read_text(work_path(p))
    head = git("show", "HEAD:" + p, check=False)
    head_text = head.stdout.decode("utf-8", "replace") if head.returncode == 0 else ""
    recs = [e for e in load_edits(task, p) if is_skipped(e)]
    if not recs:
        die("the edit record has no owner_line or hold entry for %s %s" % (task, p))
    out = load_owner_lines()
    for e in recs:
        old, new = e["old"], e["new"]
        if old and old not in snap_text and old not in work_text:
            die("the old text is in neither the snapshot nor the working file: " + old.strip()[:120])
        if e.get("owner_line") and old and old in head_text:
            die("OWNER-LINE entry whose old text is in the HEAD blob (it is a HEAD line; do not mark it owner_line): "
                + old.strip()[:120])
        if new.strip() and new not in work_text:
            die("the new text is not in the working file (make the edit first): " + new.strip()[:120])
        rec = {"task": task, "path": p, "kind": skip_kind(e), "old": old, "new": new,
               "reason": e.get("hold") or e.get("reason") or ""}
        out = [r for r in out if not (r["task"] == task and r["path"] == p and r["old"] == old and r["new"] == new)]
        out.append(rec)
        print("owner-line registered (%s): %s %s" % (rec["kind"], p, (new or old).strip()[:80]))
    save_owner_lines(out)
    sha = sha_file(work_path(p))
    ols = ent.setdefault("ol_shas", [])
    if not ols or ols[-1] != sha:
        ols.append(sha)
    save_manifest(m)


def cmd_owner_line_report(args):
    recs = load_owner_lines()
    if not recs:
        print("no owner-line or held records")
        return
    for r in recs:
        wp = work_path(r["path"])
        present = os.path.isfile(wp) and (not r["new"].strip() or r["new"] in read_text(wp))
        print("[%s] %s %s" % (r["kind"].upper(), r["task"], r["path"]))
        print("  reason: %s" % (r["reason"] or "(none)"))
        print("  working-tree text: %s" % ("present" if present else "MISSING"))
        for l in (r["new"] or "").splitlines():
            print("    | " + l)
    print("%d record(s)" % len(recs))


def cmd_wip_save(args):
    if len(args) < 2:
        die("usage: wip-save <task> <path>...")
    task = check_task(args[0])
    paths = [norm_path(a) for a in args[1:]]
    os.makedirs(WIP_DIR, exist_ok=True)
    patch, rows = [], []
    for p in paths:
        if p.startswith(FORBIDDEN_PREFIXES):
            die("forbidden path: " + p)
        if not os.path.isfile(work_path(p)):
            die("no such file: " + p)
        if is_tracked(p):
            patch.append(git("diff", "HEAD", "--", p).stdout.decode("utf-8", "replace"))
        else:
            r = git("diff", "--no-index", "--", "/dev/null", p, check=False)
            patch.append(r.stdout.decode("utf-8", "replace"))
        rows.append((sha_file(work_path(p)), p))
    with open(os.path.join(WIP_DIR, task + ".patch"), "w") as f:
        f.write("".join(patch))
    with open(os.path.join(WIP_DIR, task + ".sha256"), "w") as f:
        for sha, p in rows:
            f.write("%s  %s\n" % (sha, p))
    print("wip saved for %s: %d file(s)" % (task, len(rows)))
    for sha, p in rows:
        print("  %s  %s" % (sha[:12], p))


def wip_state(sha, path):
    wp = work_path(path)
    if not os.path.isfile(wp):
        return "MISSING"
    return "OK" if sha_file(wp) == sha else "CHANGED"


def cmd_wip_status(args):
    ent = wip_entries()
    if not ent:
        print("no wip saved")
        return
    for task, rows in sorted(ent.items(), key=lambda kv: task_num(kv[0])):
        print(task)
        for sha, path in rows:
            print("  %-8s %s" % (wip_state(sha, path), path))


def cmd_wip_verify(args):
    if len(args) != 1:
        die("usage: wip-verify <task>")
    task = check_task(args[0])
    rows = wip_entries().get(task)
    if not rows:
        die("no wip saved for " + task, code=1)
    bad = 0
    for sha, path in rows:
        st = wip_state(sha, path)
        print("%-8s %s" % (st, path))
        if st != "OK":
            bad += 1
    sys.exit(1 if bad else 0)


def cmd_status(args):
    m = load_manifest()
    for p, ent in sorted(m["files"].items()):
        print(p)
        cur = sha_file(work_path(p)) if os.path.exists(work_path(p)) else None
        o = ent.get("original")
        print("  original: %s" % (("present sha_ok=%s" % (sha_file(os.path.join(OWNER_DIR, o["file"])) == o["sha256"])) if o else "none"))
        for task, s in sorted(ent.get("snapshots", {}).items(), key=lambda kv: task_num(kv[0])):
            fp = os.path.join(OWNER_DIR, s["file"])
            ok = os.path.exists(fp) and sha_file(fp) == s["sha256"]
            ef = os.path.join(EDITS_DIR, "%s__%s.json" % (task, flat(p)))
            print("  %s: snapshot present sha_ok=%s edit_record=%s staged=%s committed=%s" % (
                task, ok, os.path.exists(ef), task in ent.get("staged", {}),
                ent.get("committed", {}).get(task, {}).get("commit", "no")[:10] if task in ent.get("committed", {}) else "no"))
        for task, s in sorted(ent.get("untracked_snapshots", {}).items(), key=lambda kv: task_num(kv[0])):
            fp = os.path.join(OWNER_DIR, s["file"])
            print("  %s: untracked snapshot present sha_ok=%s (allowed-edit)" % (
                task, os.path.exists(fp) and sha_file(fp) == s["sha256"]))
        for task, c in sorted(ent.get("committed", {}).items(), key=lambda kv: task_num(kv[0])):
            print("  %s afterSha vs working: %s" % (task, "equal" if c["afterSha"] == cur else "DIFFERENT"))
        if o and not ent.get("committed"):
            print("  working vs ORIGINAL: %s" % ("equal" if o["sha256"] == cur else "DIFFERENT"))
    base = m.get("untracked_baseline")
    print("untracked baseline: %s" % (("%d files" % len(base)) if base is not None else "not recorded"))
    print("created by plans: %s" % (", ".join(m.get("created", [])) or "(none)"))
    recs = load_owner_lines()
    print("owner-line / held records: %d" % len(recs))
    for r in recs:
        print("  [%s] %s %s %s" % (r["kind"], r["task"], r["path"], r["reason"]))
    wips = wip_entries()
    print("wip saved: %s" % (", ".join(sorted(wips, key=task_num)) or "(none)"))
    print("commits:", json.dumps(m.get("commits", {}), indent=1))


COMMANDS = {"original": cmd_original, "original-all": cmd_original_all, "classify": cmd_classify,
            "snapshot": cmd_snapshot, "stage": cmd_stage, "committed": cmd_committed, "audit": cmd_audit,
            "created": cmd_created, "baseline-untracked": cmd_baseline_untracked,
            "untracked-snapshot": cmd_untracked_snapshot, "untracked-report": cmd_untracked_report,
            "clean-check": cmd_clean_check, "owner-check": cmd_owner_check,
            "owner-line-edit": cmd_owner_line_edit, "owner-line-report": cmd_owner_line_report,
            "wip-save": cmd_wip_save, "wip-status": cmd_wip_status, "wip-verify": cmd_wip_verify,
            "status": cmd_status}

if __name__ == "__main__":
    if len(sys.argv) < 2 or sys.argv[1] not in COMMANDS:
        print(__doc__)
        sys.exit(2)
    COMMANDS[sys.argv[1]](sys.argv[2:])

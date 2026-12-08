#!/usr/bin/env python3
"""Planning-only staging helper for quick task 261108-fvd (never committed).

Stages ONLY the hunks this plan authored into files that were already dirty
(owner changes) before the plan began. The recorded edit list is the single
definition of "lines this plan wrote".

Usage (cwd anywhere inside the repo; the task dir is the directory of this file):
  original <path>
  snapshot <task> <path> [--accept-owner-changes] [--from-reconstruction FILE]
  stage <task> <path> [--replay]
  committed <task> <commit>
  audit <task> <path> [--allow-removed-prefix TEXT ...]
  status

Edit record: <T>/edits/<task>__<flat>.json, a JSON array of objects:
  old, new           exact text replaced / written in the WORKING file ("" old = pure insertion)
  head_old, head_new optional; the equivalent text against the HEAD blob, used with --replay when
                     the owner and this plan changed the same line. The inserted token(s) must be
                     identical on both sides (checked), so the staged line equals HEAD's line plus
                     only this plan's tokens.
"""
import difflib
import hashlib
import json
import os
import shutil
import stat
import subprocess
import sys
from collections import Counter

TASK_DIR = os.path.dirname(os.path.abspath(__file__))
OWNER_DIR = os.path.join(TASK_DIR, "owner")
EDITS_DIR = os.path.join(TASK_DIR, "edits")
MANIFEST = os.path.join(OWNER_DIR, "MANIFEST.json")

FORBIDDEN_PREFIXES = ("lib/", "test/", "website/content/flutter/", ".planning/")
FORBIDDEN_BASENAMES = ("AGENTS.md", "CLAUDE.md")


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


def work_path(p):
    return os.path.join(REPO, p)


def head_blob_id(p):
    r = git("rev-parse", "HEAD:" + p, check=False)
    return r.stdout.decode().strip() if r.returncode == 0 else None


def read_lines(path):
    with open(path, "rb") as f:
        return f.read().decode("utf-8").splitlines(keepends=True)


def strip_nl(s):
    return s[:-1] if s.endswith("\n") else s


def ro_copy(src, dst):
    if os.path.exists(dst):
        die("refusing to overwrite " + dst)
    shutil.copyfile(src, dst)
    os.chmod(dst, stat.S_IRUSR | stat.S_IRGRP | stat.S_IROTH)


# ---------------------------------------------------------------- commands

def cmd_original(args):
    if len(args) != 1:
        die("usage: original <path>")
    p = check_allowed(args[0])
    m = load_manifest()
    ent = m["files"].setdefault(p, {})
    if "original" in ent:
        die("original already recorded for " + p)
    os.makedirs(OWNER_DIR, exist_ok=True)
    dst = os.path.join(OWNER_DIR, "ORIGINAL__" + flat(p))
    ro_copy(work_path(p), dst)
    ent["original"] = {"file": os.path.basename(dst), "sha256": sha_file(dst), "head_blob": head_blob_id(p)}
    save_manifest(m)
    print("original recorded: %s sha256=%s head_blob=%s" % (p, ent["original"]["sha256"], ent["original"]["head_blob"]))


def expected_prior_sha(ent):
    """sha the working file should have at this point: latest committed afterSha, else ORIGINAL."""
    best = None
    for task, c in ent.get("committed", {}).items():
        if best is None or int(task[1:]) > int(best[0][1:]):
            best = (task, c["afterSha"])
    if best:
        return best[1], "afterSha of " + best[0]
    if "original" in ent:
        return ent["original"]["sha256"], "ORIGINAL"
    return None, None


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
    task, p = rest[0], check_allowed(rest[1])
    m = load_manifest()
    ent = m["files"].setdefault(p, {})
    if task in ent.get("snapshots", {}):
        die("snapshot %s for %s already exists (immutable; never re-snapshot after editing began)" % (task, p))
    dst = os.path.join(OWNER_DIR, "%s__%s" % (task, flat(p)))
    if os.path.exists(dst):
        die("snapshot file exists: " + dst)
    src = recon or work_path(p)
    if recon is None:
        want, what = expected_prior_sha(ent)
        have = sha_file(src)
        if want and have != want and not accept:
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


def cmd_stage(args):
    replay = "--replay" in args
    rest = [a for a in args if a != "--replay"]
    if len(rest) != 2:
        die("usage: stage <task> <path> [--replay]")
    task, p = rest[0], check_allowed(rest[1])
    m = load_manifest()
    ent = m["files"].get(p)
    if not ent or task not in ent.get("snapshots", {}):
        die("no snapshot %s for %s" % (task, p))
    snapf = os.path.join(OWNER_DIR, ent["snapshots"][task]["file"])
    if sha_file(snapf) != ent["snapshots"][task]["sha256"]:
        die("snapshot sha mismatch for " + snapf)
    edits = load_edits(task, p)
    snap = read_lines(snapf)
    work = read_lines(work_path(p))
    hr = git("show", "HEAD:" + p, check=False)
    if hr.returncode != 0:
        die("not tracked at HEAD (use git add on an explicit path instead): " + p)
    head = hr.stdout.decode("utf-8").splitlines(keepends=True)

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
        die("no difference between the snapshot and the working file; nothing to stage")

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
    print("=== PATCH %s %s (snapshot -> working; %d hunk(s), %d replay) ===" % (task, p, len(hunks), len(replay_h)))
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
    task, commit = args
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
    task, p = rest[0], check_allowed(rest[1])
    commit = load_manifest().get("commits", {}).get(task)
    if not commit:
        die("task %s has no recorded commit (run committed first)" % task)
    edits = load_edits(task, p)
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


def cmd_status(args):
    m = load_manifest()
    for p, ent in sorted(m["files"].items()):
        print(p)
        cur = sha_file(work_path(p)) if os.path.exists(work_path(p)) else None
        o = ent.get("original")
        print("  original: %s" % (("present sha_ok=%s" % (sha_file(os.path.join(OWNER_DIR, o["file"])) == o["sha256"])) if o else "none"))
        for task, s in sorted(ent.get("snapshots", {}).items()):
            fp = os.path.join(OWNER_DIR, s["file"])
            ok = os.path.exists(fp) and sha_file(fp) == s["sha256"]
            ef = os.path.join(EDITS_DIR, "%s__%s.json" % (task, flat(p)))
            print("  %s: snapshot present sha_ok=%s edit_record=%s staged=%s committed=%s" % (
                task, ok, os.path.exists(ef), task in ent.get("staged", {}),
                ent.get("committed", {}).get(task, {}).get("commit", "no")[:10] if task in ent.get("committed", {}) else "no"))
        for task, c in sorted(ent.get("committed", {}).items()):
            print("  %s afterSha vs working: %s" % (task, "equal" if c["afterSha"] == cur else "DIFFERENT"))
        if o and not ent.get("committed"):
            print("  working vs ORIGINAL: %s" % ("equal" if o["sha256"] == cur else "DIFFERENT"))
    print("commits:", json.dumps(m.get("commits", {}), indent=1))


COMMANDS = {"original": cmd_original, "snapshot": cmd_snapshot, "stage": cmd_stage,
            "committed": cmd_committed, "audit": cmd_audit, "status": cmd_status}

if __name__ == "__main__":
    if len(sys.argv) < 2 or sys.argv[1] not in COMMANDS:
        print(__doc__)
        sys.exit(2)
    COMMANDS[sys.argv[1]](sys.argv[2:])

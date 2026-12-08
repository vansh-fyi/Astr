#!/usr/bin/env python3
"""Motion and stylesheet guards for quick task 261108-kji (planning only, never committed).

Every subcommand strips comments before matching, so prose in a header can neither fail nor satisfy a gate.
A deliberate exception is the visible marker `motion-allow: <reason>` in a comment on the same line as the
finding or on the line before; the guard lists every used exception with its reason so it can be audited.

  css-motion  <css>... [--selectors a,b,c] [--head] [--classify]
  dart-motion <dart>...
  tsx-motion  <tsx>...
  css-braces  <css>...
  page-timing <mdx>...

Exit 1 and `file:line: [guard] message` lines on a finding; exit 0 and the count of marked exceptions otherwise.
`css-motion --classify` reports every finding as HEAD-LINE (its source line is a line of the HEAD blob) or
OWNER-LINE (it is not), prints a count per class and exits 0.
"""
import bisect
import os
import re
import subprocess
import sys

MARK_RE = re.compile(r"motion-allow:[ \t]*(\S[^\n]*?)[ \t]*$", re.M)
CLOSER_RE = re.compile(r"[ \t]*(\*/|-->)[ \t]*$")


# ------------------------------------------------------------------ comment-aware scanner

class Scanned:
    def __init__(self, text, clean, comments, qmap):
        self.text = text
        self.clean = clean          # comments (and, optionally, string interiors) blanked, same length
        self.comments = comments    # [(start_line, end_line, text)]
        self.qmap = qmap            # per char: quote char if inside a string literal, else ""
        self.starts = [0]
        for m in re.finditer("\n", text):
            self.starts.append(m.end())

    def line_of(self, idx):
        return bisect.bisect_right(self.starts, idx)

    def line_text(self, line):
        a = self.starts[line - 1]
        b = self.text.find("\n", a)
        return self.text[a:] if b == -1 else self.text[a:b]


def _ident(c):
    return c.isalnum() or c == "_" or c == "$"


def scan(text, lang, blank_strings=False):
    """lang: css | dart | tsx. Returns Scanned."""
    n = len(text)
    out = list(text)
    qmap = [""] * n
    comments = []
    starts = [0] + [m.end() for m in re.finditer("\n", text)]

    def lno(i):
        return bisect.bisect_right(starts, i)

    def blank(a, b):
        for k in range(a, min(b, n)):
            if out[k] != "\n":
                out[k] = " "

    def string(i):
        q = text[i]
        triple = lang == "dart" and text.startswith(q * 3, i)
        raw = lang == "dart" and i > 0 and text[i - 1] == "r" and not (i >= 2 and _ident(text[i - 2]))
        template = lang == "tsx" and q == "`"
        interp = (lang == "dart" and not raw) or template
        closing = q * 3 if triple else q
        start = i
        terminated = False
        i += 3 if triple else 1
        while i < n:
            c = text[i]
            if c == "\\" and not raw:
                i += 2
                continue
            if text.startswith(closing, i):
                i += len(closing)
                terminated = True
                break
            if not triple and not template and c == "\n":
                break
            if interp and text.startswith("${", i):
                j = code(i + 2, True)
                i = j + 1
                continue
            i += 1
        end = min(i, n)
        for k in range(start, end):
            qmap[k] = q
        if blank_strings:
            blank(start + len(closing), end - (len(closing) if terminated else 0))
        return end

    def code(i, until_brace):
        depth = 0
        while i < n:
            c = text[i]
            if c == "/" and i + 1 < n:
                d = text[i + 1]
                if d == "/" and lang != "css":
                    j = text.find("\n", i)
                    j = n if j == -1 else j
                    comments.append((lno(i), lno(j - 1 if j > i else i), text[i:j]))
                    blank(i, j)
                    i = j
                    continue
                if d == "*":
                    j = text.find("*/", i + 2)
                    end = n if j == -1 else j + 2
                    comments.append((lno(i), lno(end - 1), text[i:end]))
                    blank(i, end)
                    i = end
                    continue
            if c == '"' or c == "'" or (c == "`" and lang == "tsx"):
                i = string(i)
                continue
            if until_brace:
                if c == "{":
                    depth += 1
                elif c == "}":
                    if depth == 0:
                        return i
                    depth -= 1
            i += 1
        return i

    code(0, False)
    return Scanned(text, "".join(out), comments, qmap)


def markers(sc):
    """[(start_line, end_line, reason)] for comments that carry a non-empty motion-allow reason, plus bare ones."""
    out, bare = [], []
    for s, e, t in sc.comments:
        t = CLOSER_RE.sub("", t.rstrip())
        m = MARK_RE.search(t)
        if m and m.group(1).strip():
            out.append((s, e, m.group(1).strip()))
        elif "motion-allow:" in t:
            bare.append((s, e))
    return out, bare


def marker_for(mk, *lines):
    for s, e, reason in mk:
        for ln in lines:
            if s <= ln <= e + 1:
                return (s, reason)
    return None


class Report:
    def __init__(self, guard):
        self.guard = guard
        self.findings = []     # (path, line, msg, src_line)
        self.allowed = []      # (path, line, reason, msg)
        self.notes = []

    def add(self, path, line, msg, src=""):
        self.findings.append((path, line, msg, src))

    def allow(self, path, line, reason, msg):
        self.allowed.append((path, line, reason, msg))


def read_path(path):
    with open(path, "rb") as f:
        return f.read().decode("utf-8", "replace")


def repo_root(start):
    r = subprocess.run(["git", "rev-parse", "--show-toplevel"], cwd=start, capture_output=True, text=True)
    return r.stdout.strip() if r.returncode == 0 else None


def head_text(path):
    """Content of the file at HEAD, or None if it is not tracked there."""
    ap = os.path.abspath(path)
    d = os.path.dirname(ap)
    root = repo_root(d if os.path.isdir(d) else ".")
    if not root:
        return None
    rel = os.path.relpath(os.path.realpath(ap), os.path.realpath(root))
    r = subprocess.run(["git", "show", "HEAD:" + rel], cwd=root, capture_output=True)
    return r.stdout.decode("utf-8", "replace") if r.returncode == 0 else None


# ------------------------------------------------------------------ css-motion

TIME_LIT = re.compile(r"^[+-]?(\d+\.?\d*|\.\d+)(ms|s)$", re.I)
EASE_KEYWORDS = {"ease", "ease-in", "ease-out", "ease-in-out"}
VAR_OK = re.compile(r"^var\(\s*(--time-f\d+|--ease-[\w-]+)\s*\)$")
CALC_OK = [
    re.compile(r"^calc\(\s*var\(\s*--time-f\d+\s*\)\s*\*\s*\d+(\.\d+)?\s*\)$"),
    re.compile(r"^calc\(\s*\d+(\.\d+)?\s*\*\s*var\(\s*--time-f\d+\s*\)\s*\)$"),
]
MOTION_PROP = re.compile(
    r"^(-webkit-|-moz-)?(transition|animation)(-(duration|delay|timing-function|iteration-count))?$", re.I)
INNER_TIME = re.compile(r"(?<![\w.-])[+-]?(\d+\.?\d*|\.\d+)(ms|s)\b", re.I)


def split_value(val):
    """[(token, offset)] split at top-level whitespace and commas."""
    toks, depth, start = [], 0, None
    for i, c in enumerate(val):
        if c == "(":
            depth += 1
        elif c == ")":
            depth = max(0, depth - 1)
        sep = depth == 0 and (c.isspace() or c == ",")
        if sep:
            if start is not None:
                toks.append((val[start:i], start))
                start = None
        elif start is None:
            start = i
    if start is not None:
        toks.append((val[start:], start))
    return toks


def check_motion_value(val):
    """[(offset, token, message)] findings for one transition/animation value."""
    val = re.sub(r"!\s*important\s*$", "", val.strip(), flags=re.I)
    out = []
    for tok, off in split_value(val):
        low = tok.lower()
        if TIME_LIT.match(low):
            out.append((off, tok, "time literal %s (use a --time-f* token)" % tok))
        elif low.startswith("cubic-bezier("):
            out.append((off, tok, "hand-written bezier (use a --ease-* token)"))
        elif low.startswith("linear("):
            out.append((off, tok, "linear() easing list (use a --ease-* token)"))
        elif low.startswith("steps(") or low in ("step-start", "step-end"):
            out.append((off, tok, "step function (use a --ease-* token)"))
        elif low in EASE_KEYWORDS:
            out.append((off, tok, "plain keyword %s (use a --ease-* token)" % tok))
        elif low.startswith("var("):
            if not VAR_OK.match(tok):
                out.append((off, tok, "var() that is not a --time-f* or --ease-* token: " + tok))
        elif low.startswith("calc("):
            if not any(p.match(tok) for p in CALC_OK):
                out.append((off, tok, "calc() that is not calc(var(--time-f*) * N): " + tok))
        elif "(" in low:
            if INNER_TIME.search(tok):
                out.append((off, tok, "time literal inside %s" % tok))
    return out


def css_declarations(clean):
    """[(prop, value, value_offset, selector_chain)] from a comment-stripped stylesheet."""
    n = len(clean)
    stack, decls = [], []
    buf = 0
    paren = 0
    i = 0

    def flush(end):
        txt = clean[buf:end]
        if not stack or ":" not in txt:
            return
        if txt.lstrip().startswith("@"):
            return
        k = txt.index(":")
        prop = txt[:k].strip()
        decls.append((prop, txt[k + 1:], buf + k + 1, " ".join(s for s in stack if s)))

    while i < n:
        c = clean[i]
        if c == '"' or c == "'":
            j = i + 1
            while j < n and clean[j] != c and clean[j] != "\n":
                j += 2 if clean[j] == "\\" else 1
            i = j + 1
            continue
        if c == "(":
            paren += 1
        elif c == ")":
            paren = max(0, paren - 1)
        elif paren == 0:
            if c == "{":
                stack.append(clean[buf:i].strip())
                buf = i + 1
            elif c == "}":
                flush(i)
                if stack:
                    stack.pop()
                buf = i + 1
            elif c == ";":
                flush(i)
                buf = i + 1
        i += 1
    return decls


def run_css_motion(path, report, selectors, use_head):
    text = head_text(path) if use_head else read_path(path)
    if text is None:
        report.notes.append("%s: not tracked at HEAD, nothing to check" % path)
        return
    sc = scan(text, "css")
    mk, bare = markers(sc)
    used = set()
    for prop, val, voff, sel in css_declarations(sc.clean):
        if not MOTION_PROP.match(prop):
            continue
        if selectors and not any(s in sel for s in selectors):
            continue
        dline = sc.line_of(voff)
        for off, tok, msg in check_motion_value(val):
            line = sc.line_of(voff + off)
            src = sc.line_text(line)
            hit = marker_for(mk, line, dline)
            if hit:
                report.allow(path, line, hit[1], msg)
                used.add(hit[0])
            else:
                report.add(path, line, "%s  [%s: %s]" % (msg, sel[-60:], prop), src)
    for s, e in bare:
        report.notes.append("%s:%d: motion-allow marker without a reason is ignored" % (path, s))
    for s, e, reason in mk:
        if s not in used:
            report.notes.append("%s:%d: unused motion-allow marker (%s)" % (path, s, reason))


# ------------------------------------------------------------------ dart-motion

DART_PATTERNS = [
    (re.compile(r"(?<![\w.])(?:const\s+)?Duration\s*\("), "raw Duration constructor (use AstrTime)"),
    (re.compile(r"(?<![\w.])Curves\s*\.\s*\w+"), "raw Curves constant (use AstrCurves)"),
    (re.compile(r"(?<![\w.])Cubic\s*\("), "cubic constructor (use AstrCurves)"),
    (re.compile(r"\b(?:milliseconds|seconds)\s*:\s*[-+]?\.?\d"), "numeric milliseconds:/seconds: argument (use AstrTime)"),
]


def run_dart_motion(path, report):
    if os.path.basename(path) == "astr_time.dart":
        report.notes.append("%s: the token home, exempt" % path)
        return
    sc = scan(read_path(path), "dart", blank_strings=True)
    mk, bare = markers(sc)
    used = set()
    for pat, msg in DART_PATTERNS:
        for m in pat.finditer(sc.clean):
            line = sc.line_of(m.start())
            hit = marker_for(mk, line)
            if hit:
                report.allow(path, line, hit[1], msg)
                used.add(hit[0])
            else:
                report.add(path, line, msg + ": " + sc.line_text(line).strip()[:100], sc.line_text(line))
    for s, e in bare:
        report.notes.append("%s:%d: motion-allow marker without a reason is ignored" % (path, s))


# ------------------------------------------------------------------ tsx-motion

TSX_KEY = re.compile(
    r"(?<![\w$.-])[\"']?(?:transition|animation)(?:-duration|-delay|-timing-function|Duration|Delay|TimingFunction)?[\"']?\s*:")
TSX_TIME = re.compile(r"(?<![\w.$-])(\d+\.?\d*|\.\d+)\s*(ms|s)(?![\w])", re.I)
TIMER = re.compile(r"(?<![\w$.])(setTimeout|setInterval)\s*\(")
TIME_TOKEN = re.compile(r"\bTIME\.f\d+\b")
# A bare 0 is the immediate (reduced-motion) delay, not a duration; every other numeric literal is a finding.
NUM_LIT = re.compile(r"(?<![\w.$])(?!0(?![\d.]))\d+(\.\d+)?(?![\w.])")


def value_end(sc, i, in_quote):
    """Index where the value that starts at i ends."""
    clean = sc.clean
    n = len(clean)
    depth = 0
    j = i
    limit = min(n, i + 600)
    while j < limit:
        c = clean[j]
        if in_quote:
            if c == in_quote or c == ";":
                return j
            j += 1
            continue
        if c in "([{":
            depth += 1
        elif c in ")]}":
            if depth == 0:
                return j
            depth -= 1
        elif c in ",;" and depth == 0:
            return j
        elif c in "\"'`":
            k = j + 1
            while k < limit and clean[k] != c:
                k += 2 if clean[k] == "\\" else 1
            j = k
        j += 1
    return j


def split_args(s):
    args, depth, cur, i, n = [], 0, [], 0, len(s)
    while i < n:
        c = s[i]
        if c in "\"'`":
            k = i + 1
            while k < n and s[k] != c:
                k += 2 if s[k] == "\\" else 1
            cur.append(s[i:k + 1])
            i = k + 1
            continue
        if c in "([{":
            depth += 1
        elif c in ")]}":
            if depth == 0:
                break
            depth -= 1
        if c == "," and depth == 0:
            args.append("".join(cur))
            cur = []
        else:
            cur.append(c)
        i += 1
    if "".join(cur).strip():
        args.append("".join(cur))
    return args


def run_tsx_motion(path, report):
    sc = scan(read_path(path), "tsx")
    mk, bare = markers(sc)
    used = set()

    def flag(line, msg):
        hit = marker_for(mk, line)
        if hit:
            report.allow(path, line, hit[1], msg)
            used.add(hit[0])
        else:
            report.add(path, line, msg + ": " + sc.line_text(line).strip()[:100], sc.line_text(line))

    for m in TSX_KEY.finditer(sc.clean):
        q = sc.qmap[m.start()] if m.start() < len(sc.qmap) else ""
        end = value_end(sc, m.end(), q)
        val = sc.clean[m.end():end]
        for t in TSX_TIME.finditer(val):
            flag(sc.line_of(m.end() + t.start()), "inline style time literal %s%s (use TIME.f*)" % (t.group(1), t.group(2)))
        for b in re.finditer(r"cubic-bezier\s*\(|linear\s*\(|steps\s*\(", val):
            flag(sc.line_of(m.end() + b.start()), "inline style hand-written easing (use an --ease-* token)")
    for m in TIMER.finditer(sc.clean):
        args = split_args(sc.clean[m.end():m.end() + 2000])
        if len(args) >= 2:
            delay = args[1]
            if NUM_LIT.search(delay) and not TIME_TOKEN.search(delay):
                flag(sc.line_of(m.start()), "%s with a numeric literal delay %s (use TIME.f*)" % (m.group(1), delay.strip()))
    for s, e in bare:
        report.notes.append("%s:%d: motion-allow marker without a reason is ignored" % (path, s))


# ------------------------------------------------------------------ css-braces

def run_css_braces(path, report):
    sc = scan(read_path(path), "css", blank_strings=True)
    stack = []
    for i, c in enumerate(sc.clean):
        if c == "{":
            stack.append(i)
        elif c == "}":
            if not stack:
                report.add(path, sc.line_of(i), "a block closes before it opens (unmatched `}`)")
                return
            stack.pop()
    if stack:
        report.add(path, sc.line_of(stack[0]),
                   "curly braces are not balanced: %d unclosed `{` (first unclosed on this line; others on lines %s)" % (
                       len(stack), ", ".join(str(sc.line_of(k)) for k in stack[1:6]) or "none"))


# ------------------------------------------------------------------ page-timing

def run_page_timing(path, report):
    t = read_path(path)
    t = re.sub(r"```.*?```", lambda m: re.sub(r"[^\n]", " ", m.group(0)), t, flags=re.S)
    t = re.sub(r"\{/\*.*?\*/\}", lambda m: re.sub(r"[^\n]", " ", m.group(0)), t, flags=re.S)
    t = re.sub(r"<!--.*?-->", lambda m: re.sub(r"[^\n]", " ", m.group(0)), t, flags=re.S)
    first_sec = re.search(r"<DocSection\b", t)
    meta_end = first_sec.start() if first_sec else len(t)
    meta = t[:meta_end]
    if not re.search(r"export\s+const\s+meta\b", meta) or not re.search(r"\{\s*id:\s*\"timing\"", meta):
        report.add(path, 1, "the meta section list has no entry with id \"timing\"")
    m = re.search(r"<DocSection\b[^>]*\bid=\"timing\"[^>]*>", t)
    if not m:
        report.add(path, 1, "no <DocSection id=\"timing\"> in the page")
        return
    end = t.find("</DocSection>", m.end())
    body = t[m.end():end if end != -1 else len(t)]
    if not re.search(r"<DocTiming(\s|/|>)", body):
        report.add(path, t.count("\n", 0, m.start()) + 1, "the timing section holds no <DocTiming> tag")


# ------------------------------------------------------------------ main

def main(argv):
    if len(argv) < 2 or argv[0] not in ("css-motion", "dart-motion", "tsx-motion", "css-braces", "page-timing"):
        print(__doc__)
        return 2
    guard, rest = argv[0], argv[1:]
    selectors, use_head, classify, paths = None, False, False, []
    i = 0
    while i < len(rest):
        a = rest[i]
        if a == "--selectors":
            selectors = [s for s in rest[i + 1].split(",") if s]
            i += 1
        elif a == "--head":
            use_head = True
        elif a == "--classify":
            classify = True
        elif a.startswith("--"):
            print("unknown option " + a, file=sys.stderr)
            return 2
        else:
            paths.append(a)
        i += 1
    if guard != "css-motion" and (selectors or use_head or classify):
        print("--selectors, --head and --classify belong to css-motion only", file=sys.stderr)
        return 2
    if not paths:
        print(__doc__)
        return 2
    rep = Report(guard)
    for p in paths:
        if guard == "css-motion" and p.replace("\\", "/").endswith("src/app/scale.css"):
            print("REFUSED: scale.css is the token home and is never passed to css-motion", file=sys.stderr)
            return 2
        if not os.path.exists(p) and not (guard == "css-motion" and use_head):
            print("no such file: " + p, file=sys.stderr)
            return 2
        if guard == "css-motion":
            run_css_motion(p, rep, selectors, use_head)
        elif guard == "dart-motion":
            run_dart_motion(p, rep)
        elif guard == "tsx-motion":
            run_tsx_motion(p, rep)
        elif guard == "css-braces":
            run_css_braces(p, rep)
        else:
            run_page_timing(p, rep)
    rep.findings.sort(key=lambda x: (x[0], x[1]))
    rep.allowed.sort(key=lambda x: (x[0], x[1]))
    if classify:
        counts = {"HEAD-LINE": 0, "OWNER-LINE": 0}
        for path, line, msg, src in rep.findings:
            ht = head_text(path)
            head_lines = {l.strip() for l in ht.splitlines()} if ht else set()
            cls = "HEAD-LINE" if src.strip() and src.strip() in head_lines else "OWNER-LINE"
            counts[cls] += 1
            print("%s:%d: [%s] [%s] %s" % (path, line, guard, cls, msg))
        for path, line, reason, msg in rep.allowed:
            print("%s:%d: [%s] allowed (%s): %s" % (path, line, guard, reason, msg))
        print("%s classify: HEAD-LINE %d, OWNER-LINE %d, marked exceptions %d" % (
            guard, counts["HEAD-LINE"], counts["OWNER-LINE"], len(rep.allowed)))
        return 0
    for path, line, msg, src in rep.findings:
        print("%s:%d: [%s] %s" % (path, line, guard, msg))
    for path, line, reason, msg in rep.allowed:
        print("%s:%d: [%s] allowed (%s): %s" % (path, line, guard, reason, msg))
    for n in rep.notes:
        print("note: " + n)
    if rep.findings:
        print("%s FAILED: %d finding(s), %d marked exception(s)" % (guard, len(rep.findings), len(rep.allowed)))
        return 1
    print("%s ok: %d marked exception(s)" % (guard, len(rep.allowed)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

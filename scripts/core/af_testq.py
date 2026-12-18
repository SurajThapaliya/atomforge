"""af_testq.py: the test-quality floor (P1-5). Standard library only.

check(root, uid) → [(level, message)], level ∈ FAIL | WARN | PASS | SKIP:

  integrity   test files changed since the unit's `af.py begin`:
              Python via `ast` (test functions removed, skip/xfail added, tests with no
              assertion: `assert`, `self.assert*`, `pytest.raises`, `*.assert_called*`, `expect`);
              JS/TS via a bracket-matching scan of `it(` / `test(` blocks (no `expect(` /
              `assert` / `.should` inside = no assertion; `.skip` / `.only` / `xit` added).
  coverage    changed source lines covered by tests, from `coverage.xml` (Cobertura) or
              `lcov.info` (`testQuality.coverageReport` to point elsewhere). Floor:
              `testQuality.changedLineCoverage` (default 80). No report → WARN, or FAIL with
              `testQuality.requireCoverage`.
  mutation    `testQuality.mutationCommand` (argv, `{files}` = changed source files) runs only for
              Risk: high units; a non-zero exit fails.
"""
import ast
import re
import shlex
import subprocess
from pathlib import Path

import af_lib as L

TEST_FILE = re.compile(
    r"(^|/)(tests?|__tests__|spec)/|[._-](test|spec)\.[A-Za-z]+$|(^|/)test_[^/]+\.py$|_test\.(go|py)$")
CODE_EXT = (".py", ".ts", ".tsx", ".js", ".jsx", ".mjs", ".cjs", ".java", ".kt", ".go", ".php", ".rb", ".cs")
JS_EXT = (".ts", ".tsx", ".js", ".jsx", ".mjs", ".cjs")
DEFAULT_FLOOR = 80


def changed_files(root, base):
    root = Path(root)
    names = set(L.git(root, "diff", "--name-only", base).split()) if base else set()
    names |= set(L.git(root, "ls-files", "--others", "--exclude-standard").split())
    return sorted(n for n in names if not n.startswith((".atomforge/", "docs/", ".claude/")))


def old_text(root, base, rel):
    return L.git(root, "show", f"{base}:{rel}") if base else ""


# ---------------------------------------------------------------- python (ast)
def _is_assertion(node):
    if isinstance(node, ast.Assert):
        return True
    if isinstance(node, ast.Call):
        f = node.func
        name = f.attr if isinstance(f, ast.Attribute) else (f.id if isinstance(f, ast.Name) else "")
        return name.startswith("assert") or name in ("raises", "expect", "fail", "warns") or \
            name.startswith("assert_")
    return False


def _skip_decorated(fn):
    for d in fn.decorator_list:
        src = ast.dump(d)
        if re.search(r"'(skip|skipIf|skipUnless|xfail)'", src):
            return True
    return False


def py_tests(text):
    """{qualified test name: {"asserts": n, "skip": bool}} or None when unparsable."""
    try:
        tree = ast.parse(text or "")
    except SyntaxError:
        return None
    out = {}

    def visit(body, prefix=""):
        for n in body:
            if isinstance(n, ast.ClassDef):
                visit(n.body, f"{prefix}{n.name}.")
            elif isinstance(n, (ast.FunctionDef, ast.AsyncFunctionDef)) and n.name.startswith("test"):
                out[prefix + n.name] = {"asserts": sum(1 for x in ast.walk(n) if _is_assertion(x)),
                                        "skip": _skip_decorated(n)}
    visit(tree.body)
    return out


# ---------------------------------------------------------------- js / ts (scan)
JS_START = re.compile(r"(?m)^\s*(it|test|xit|xtest)(\.(skip|only|todo))?\s*\(\s*(['\"`])(.*?)\4")
JS_INNER = re.compile(r"\b(it|test|xit|xtest)(\.\w+)?\s*\(\s*(['\"`])(.*?)\3")
JS_GROUP_SKIP = re.compile(r"(?m)^\s*(xdescribe|describe\.(skip|only)|context\.(skip|only))\s*\(")
JS_ASSERT = re.compile(r"\bexpect\s*\(|\bassert[\w.]*\s*\(|\.should\b|\bexpectTypeOf\s*\(")


def _block_end(text, i):
    """Index after the parenthesis that closes the call opening at/after i (strings skipped)."""
    depth, j, q = 0, text.index("(", i), None
    while j < len(text):
        c = text[j]
        if q:
            if c == "\\":
                j += 2
                continue
            if c == q:
                q = None
        elif c in "'\"`":
            q = c
        elif c == "(":
            depth += 1
        elif c == ")":
            depth -= 1
            if depth == 0:
                return j + 1
        j += 1
    return len(text)


def js_tests(text):
    out = {}
    for m in JS_START.finditer(text or ""):
        body = text[m.start():_block_end(text, m.start())]
        out[m.group(5)] = {"asserts": len(JS_ASSERT.findall(body)),
                           "skip": m.group(1) in ("xit", "xtest") or m.group(3) in ("skip", "only")}
    for m in JS_GROUP_SKIP.finditer(text or ""):        # a skipped group skips every test in it
        end = _block_end(text, m.start())
        for t in JS_INNER.finditer(text, m.end(), end):
            out.setdefault(t.group(4), {"asserts": 1})["skip"] = True
    return out


def integrity(root, base, files):
    res = []
    for rel in files:
        if not TEST_FILE.search(rel):
            continue
        if not (Path(root) / rel).is_file():
            if old_text(root, base, rel):
                res.append(("FAIL", f"{rel}: test file deleted"))
            continue
        new_t = (Path(root) / rel).read_text(encoding="utf-8", errors="replace")
        old_t = old_text(root, base, rel)
        if rel.endswith(".py"):
            new, old = py_tests(new_t), py_tests(old_t) or {}
            if new is None:
                res.append(("WARN", f"{rel}: does not parse; integrity not checked"))
                continue
        elif rel.endswith(JS_EXT):
            new, old = js_tests(new_t), js_tests(old_t)
        else:
            continue
        for name in sorted(set(old) - set(new)):
            res.append(("FAIL", f"{rel}: test {name} removed"))
        for name, t in sorted(new.items()):
            if t["skip"] and not (old.get(name) or {}).get("skip"):
                res.append(("FAIL", f"{rel}: test {name} has a skip/only/xfail marker added"))
            if t["asserts"] == 0 and not t["skip"]:
                res.append(("FAIL", f"{rel}: test {name} has no assertion"))
    return res


# ---------------------------------------------------------------- coverage
HUNK = re.compile(r"^@@ -\d+(?:,\d+)? \+(\d+)(?:,(\d+))? @@", re.M)


def changed_lines(root, base, rel):
    in_base = bool(base) and subprocess.run(["git", "-C", str(root), "cat-file", "-e", f"{base}:{rel}"],
                                            capture_output=True).returncode == 0
    if in_base:
        out = set()
        for m in HUNK.finditer(L.git(root, "diff", "-U0", base, "--", rel)):
            start, n = int(m.group(1)), int(m.group(2) or 1)
            out |= set(range(start, start + n))
        return out
    text = (Path(root) / rel).read_text(encoding="utf-8", errors="replace").splitlines()
    return {i + 1 for i, l in enumerate(text) if l.strip()}


def read_coverage(root, path=None):
    """→ ({file: {line: hits}}, report path) or (None, None)."""
    root = Path(root)
    cands = [path] if path else ["coverage.xml", "coverage/cobertura-coverage.xml", "lcov.info",
                                 "coverage/lcov.info"]
    for c in cands:
        p = root / c
        if not p.is_file():
            continue
        text = p.read_text(encoding="utf-8", errors="replace")
        cov = {}
        if text.lstrip().startswith("<"):
            import xml.etree.ElementTree as ET
            try:
                tree = ET.fromstring(text)
            except ET.ParseError:
                continue
            for cls in tree.iter("class"):
                f = cls.get("filename", "")
                lines = cov.setdefault(f, {})
                for ln in cls.iter("line"):
                    lines[int(ln.get("number", 0))] = max(lines.get(int(ln.get("number", 0)), 0),
                                                          int(float(ln.get("hits", 0))))
        else:
            cur = None
            for line in text.splitlines():
                if line.startswith("SF:"):
                    cur = cov.setdefault(line[3:].strip(), {})
                elif line.startswith("DA:") and cur is not None:
                    n, _, h = line[3:].partition(",")
                    cur[int(n)] = max(cur.get(int(n), 0), int(h.split(",")[0] or 0))
        return cov, c
    return None, None


def _match(cov, rel):
    for f, lines in cov.items():
        fp = f.replace("\\", "/")
        if fp == rel or fp.endswith("/" + rel) or rel.endswith("/" + fp.lstrip("./")) or fp.lstrip("./") == rel:
            return lines
    return None


def _ranges(nums):
    out, nums = [], sorted(nums)
    for n in nums:
        if out and n == out[-1][1] + 1:
            out[-1][1] = n
        else:
            out.append([n, n])
    return ",".join(f"{a}" if a == b else f"{a}-{b}" for a, b in out)


def coverage(root, base, src, tq):
    floor = tq.get("changedLineCoverage", DEFAULT_FLOOR)
    cov, rep = read_coverage(root, tq.get("coverageReport"))
    if cov is None:
        lvl = "FAIL" if tq.get("requireCoverage") else "WARN"
        return [(lvl, "no coverage report (coverage.xml or lcov.info) — changed-line coverage not "
                      "measured; configure the test runner to write one")]
    total, hit, missing = 0, 0, {}
    for rel in src:
        lines = changed_lines(root, base, rel)
        rep_lines = _match(cov, rel)
        if rep_lines is None:
            measured = lines
            cov_hit = set()
        else:
            measured = {n for n in lines if n in rep_lines}
            cov_hit = {n for n in measured if rep_lines[n] > 0}
        total += len(measured)
        hit += len(cov_hit)
        if measured - cov_hit:
            missing[rel] = measured - cov_hit
    if total == 0:
        return [("PASS", f"changed-line coverage: no executable changed lines ({rep})")]
    pct = int(100 * hit / total)
    where = "; ".join(f"{r}:{_ranges(n)}" for r, n in sorted(missing.items()))
    lvl = "PASS" if pct >= floor else "FAIL"
    return [(lvl, f"changed-line coverage {pct}% (floor {floor}%, {hit}/{total} lines, {rep})"
             + (f"; uncovered: {where}" if where else ""))]


# ---------------------------------------------------------------- mutation
def mutation(root, entry, src, tq):
    cmd = tq.get("mutationCommand")
    if not cmd:
        return []
    level, _ = L.risk(root, entry)
    if level != "high":
        return [("SKIP", "mutation testing: runs only for Risk: high units")]
    argv = []
    for part in shlex.split(cmd):
        argv += src if part == "{files}" else [part.replace("{files}", " ".join(src))]
    try:
        r = subprocess.run(argv, cwd=str(root), capture_output=True, text=True,
                           timeout=int(tq.get("mutationTimeout", 1800)))
    except (OSError, subprocess.TimeoutExpired) as e:
        return [("FAIL", f"mutation testing could not run: {e}")]
    return [("PASS" if r.returncode == 0 else "FAIL",
             f"mutation testing: `{cmd}` exit {r.returncode}")]


def check(root, uid):
    import af_security as SEC
    state = L.load_state(root)
    _, key, entry = L.find_unit(state, uid)
    tq = state.get("testQuality") or {}
    base = SEC.unit_base(root, L.unit_id(key) if key else uid)
    files = changed_files(root, base)
    src = [f for f in files if f.endswith(CODE_EXT) and not TEST_FILE.search(f) and (Path(root) / f).is_file()]
    res = integrity(root, base, files)
    if not any(l == "FAIL" for l, _ in res):
        res.append(("PASS", f"test integrity: {sum(1 for f in files if TEST_FILE.search(f))} test file(s) checked"))
    res += coverage(root, base, src, tq) if src else [("PASS", "changed-line coverage: no source changes")]
    res += mutation(root, entry or {}, src, tq)
    return res

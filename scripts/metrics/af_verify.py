#!/usr/bin/env python3
"""af_verify.py — check agent CLAIMS (events.jsonl) against EVIDENCE (scripts, hook, git).

Writes .atomforge/metrics/verify.json. With --ci, exits 1 if any check FAILs.
Read-only toward application code. Stores no file contents, only paths/ids/verdicts.

What a local PASS means: the files are internally consistent. It does NOT prove they were not
rewritten: any process running as the user can edit evidence and recompute the integrity
chain. The verifier of record is CI on a clean checkout (.atomforge/ci/atomforge-verify.yml).

Coverage: every unit that reached COMMITTED (state.json, or a `[unit]` commit after metrics
was enabled) must have an `implement` event with a snapshot; atoms also need a `review` event
and a `validate` PASS event before the commit. A missing event is a FAIL (`missing-claim`).
"""
import argparse, datetime as dt, hashlib, json, re, subprocess, sys
from pathlib import Path

TEST_FILE = re.compile(
    r"(^|/)(tests?|__tests__|spec)/|[._-](test|spec)\.[A-Za-z]+$|(^|/)test_[^/]+\.py$|_test\.(go|py)$")
SKIP_MARKERS = re.compile(
    r"\b(pytest\.mark\.skip|pytest\.mark\.xfail|@Disabled|\[Ignore\]|it\.skip|describe\.skip|"
    r"test\.skip|xit\(|xdescribe\(|\.only\()")
WEAK_ASSERT = re.compile(r"assert\s+True\b|expect\(true\)\.toBe\(true\)|assertTrue\(true\)")
TEST_DEF = re.compile(r"^\s*(def test_|async def test_|it\(|test\(|@Test\b|\[Fact\]|\[Test\])")
ALWAYS_IN_SCOPE = ("docs/", ".atomforge/", ".claude/", "CLAUDE.md")  # framework-managed


def git(root, *args):
    return subprocess.run(["git", "-C", str(root), *args], capture_output=True, text=True).stdout


def T(s):
    """Parse ISO-8601 UTC with or without milliseconds (agents often write whole seconds)."""
    return dt.datetime.fromisoformat(s.replace("Z", "+00:00")) if s else dt.datetime.min.replace(
        tzinfo=dt.timezone.utc)


def load_jsonl(path):
    if not path.exists():
        return []
    return [json.loads(l) for l in path.read_text(encoding="utf-8").splitlines() if l.strip()]


UNIT = re.compile(r"(atom|finding)-\d+")


def uid(s):
    m = UNIT.match(s or "")
    return m.group(0) if m else None


def coverage(root, events, state):
    """missing-claim checks for every committed unit (see module docstring)."""
    out = []
    m = state.get("metrics") or {}
    since = T(m.get("enabledAt")) if m.get("enabledAt") else (
        min((T(e["ts"]) for e in events), default=None))
    commits = {}  # unit -> commit time
    for line in git(root, "log", "--format=%cI%x09%s").splitlines():
        ts, _, subj = line.partition("\t")
        for u in re.findall(r"\[((?:atom|finding)-\d+)\]", subj):
            t = T(ts)
            if since is None or t >= since:
                commits[u] = min(commits.get(u, t), t)
    for kind in ("atoms", "findings"):
        for key, e in (state.get(kind) or {}).items():
            if (e or {}).get("status") == "COMMITTED" and uid(key) and uid(key) not in commits:
                commits[uid(key)] = None
    for ev in events:
        if ev.get("cmd") == "commit" and uid(ev.get("unit")):
            u = uid(ev["unit"])
            if u in commits and commits[u] is None:
                commits[u] = T(ev["ts"])
            elif u not in commits:
                commits[u] = T(ev["ts"])
    for u, cts in sorted(commits.items()):
        if since is None and cts is None:
            continue
        mine = [e for e in events if uid(e.get("unit")) == u and (cts is None or T(e["ts"]) <= cts)]
        missing = []
        if not any(e.get("cmd") == "implement" and e.get("snapshot") for e in mine):
            missing.append("implement event with snapshot")
        if u.startswith("atom-"):
            if not any(e.get("cmd") == "review" for e in mine):
                missing.append("review event")
            if not any(e.get("cmd") == "validate" and str(e.get("result", "")).upper() == "PASS" for e in mine):
                missing.append("validate PASS event")
        out.append(result(u, 0, "missing-claim", "FAIL" if missing else "PASS",
                          ("no " + ", no ".join(missing) + " before commit") if missing else ""))
    return out


def check_chain(records_path):
    """Each evidence line stores the hash of the previous line; an edit breaks the chain."""
    lines = records_path.read_bytes().splitlines() if records_path.exists() else []
    for i in range(1, len(lines)):
        want = hashlib.sha256(lines[i - 1]).hexdigest()[:16]
        if json.loads(lines[i]).get("prev") != want:
            return f"chain broken at line {i + 1}"
    return None


def parse_patch(text):
    """Return {path: {"added": [...], "removed": [...]}} from a unified diff."""
    files, cur = {}, None
    for line in text.splitlines():
        if line.startswith("diff --git "):
            cur = line.split(" b/", 1)[1]
            files[cur] = {"added": [], "removed": []}
        elif cur and line.startswith("+") and not line.startswith("+++"):
            files[cur]["added"].append(line[1:])
        elif cur and line.startswith("-") and not line.startswith("---"):
            files[cur]["removed"].append(line[1:])
    return files


def result(unit, run, check, status, detail=""):
    return {"unit": unit, "run": run, "check": check, "status": status, "detail": detail}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", default=".")
    ap.add_argument("--ci", action="store_true")
    a = ap.parse_args()
    root = Path(git(a.root, "rev-parse", "--show-toplevel").strip() or a.root)
    mdir = root / ".atomforge" / "metrics"
    evd = mdir / "evidence"
    events = load_jsonl(mdir / "events.jsonl")
    testruns = load_jsonl(evd / "testruns.jsonl")
    toolcalls = load_jsonl(evd / "toolcalls.jsonl")
    # snapshots deleted by `af.py prune` (retention) are reported SKIP, not FAIL
    pruned = {p["evidencePath"]: f"{p.get('ts', '')} by {p.get('by', '?')}"
              for p in load_jsonl(mdir / "pruned.jsonl") if p.get("evidencePath")}
    out = []

    err = check_chain(evd / "testruns.jsonl")
    out.append(result("-", 0, "evidence-integrity", "FAIL" if err else "PASS",
                      (err + " (edited or corrupted; integrity check, not tamper-proofing)") if err else ""))
    try:
        state = json.loads((root / ".atomforge" / "state.json").read_text(encoding="utf-8-sig"))
    except (OSError, json.JSONDecodeError):
        state = {}
    out += coverage(root, events, state)

    prev_ts = {}  # unit -> ts of that unit's previous event (window start)
    for ev in sorted(events, key=lambda e: T(e["ts"])):
        unit, run, ts = ev.get("unit"), ev.get("run", 0), T(ev["ts"])
        start = prev_ts.get(unit, T(""))
        prev_ts[unit] = ts

        if ev["cmd"] == "implement":
            # Runs tagged with a unit (af-test.sh reads .atomforge/active.json) count only for
            # that unit; untagged runs (older evidence) fall back to time-window attribution.
            window = [t for t in testruns if start < T(t["ts"]) <= ts
                      and uid(t.get("unit")) in (None, uid(unit))]
            # 1. Suite green claim: the LAST recorded run in the window must be exit 0.
            if ev.get("claimSuiteGreen"):
                if not window:
                    out.append(result(unit, run, "suite-green", "FAIL", "no recorded test run"))
                else:
                    last = window[-1]
                    out.append(result(unit, run, "suite-green",
                                      "PASS" if last["exit"] == 0 else "FAIL",
                                      f"last recorded exit={last['exit']}"))
            # 2. TDD red-first: a failing run before the first non-test source write.
            if ev.get("mode") == "tdd":
                writes = [c for c in toolcalls
                          if start < T(c["ts"]) <= ts and c.get("tool") in ("Edit", "Write", "MultiEdit")
                          and c.get("file")]
                def rel(f):
                    # Absolute hook paths → repo-relative; paths outside the repo stay as-is.
                    if not Path(f).is_absolute():
                        return f
                    try:
                        return str(Path(f).resolve().relative_to(root.resolve()))
                    except ValueError:
                        return f
                src_writes = [c for c in writes
                              if not TEST_FILE.search(rel(c["file"]))
                              and not rel(c["file"]).startswith(ALWAYS_IN_SCOPE)]
                if not src_writes:
                    out.append(result(unit, run, "tdd-red-first", "SKIP", "no source writes recorded"))
                else:
                    first = T(src_writes[0]["ts"])
                    red = [t for t in window if T(t["ts"]) < first and t["exit"] != 0]
                    green_after = [t for t in window if T(t["ts"]) > first and t["exit"] == 0]
                    ok = bool(red) and bool(green_after)
                    out.append(result(unit, run, "tdd-red-first", "PASS" if ok else "FAIL",
                                      f"red_before={len(red)} green_after={len(green_after)}"))
            # 3. Scope + 4. test integrity — from the SCRIPT-written snapshot, not the claim.
            snap = evd / (ev.get("snapshot") or "")
            if ev.get("snapshot") and snap.exists():
                files = parse_patch(snap.read_text(encoding="utf-8", errors="replace"))
                planned = set(ev.get("filesPlanned", []))
                extra = sorted(f for f in files if f not in planned and not f.startswith(ALWAYS_IN_SCOPE))
                out.append(result(unit, run, "scope", "FAIL" if extra else "PASS", ", ".join(extra)))
                breaches = []
                for f, d in files.items():
                    if not TEST_FILE.search(f):
                        continue
                    removed_defs = sum(bool(TEST_DEF.search(l)) for l in d["removed"])
                    added_defs = sum(bool(TEST_DEF.search(l)) for l in d["added"])
                    if removed_defs > added_defs:
                        breaches.append(f"{f}: {removed_defs - added_defs} test(s) removed")
                    if any(SKIP_MARKERS.search(l) for l in d["added"]):
                        breaches.append(f"{f}: skip/only marker added")
                    if any(WEAK_ASSERT.search(l) for l in d["added"]):
                        breaches.append(f"{f}: trivial assertion added")
                out.append(result(unit, run, "test-integrity", "FAIL" if breaches else "PASS",
                                  "; ".join(breaches)))
            elif ev.get("snapshot") in pruned:
                out.append(result(unit, run, "snapshot", "SKIP",
                                  f"pruned by retention ({pruned[ev['snapshot']]})"))
            else:
                out.append(result(unit, run, "snapshot", "FAIL", "claimed snapshot missing"))

        elif ev["cmd"] == "commit":
            sha = ev.get("sha", "")
            exists = subprocess.run(["git", "-C", str(root), "cat-file", "-e", f"{sha}^{{commit}}"],
                                    capture_output=True).returncode == 0
            msg = git(root, "log", "-1", "--format=%s", sha) if exists else ""
            ok = exists and f"[{unit}]" in msg
            out.append(result(unit, run, "commit-exists", "PASS" if ok else "FAIL",
                              msg.strip() or "commit not found"))
            # Last recorded test run before the commit must be green.
            before = [t for t in testruns if T(t["ts"]) <= ts]
            out.append(result(unit, run, "green-before-commit",
                              "PASS" if before and before[-1]["exit"] == 0 else "FAIL",
                              f"last exit={before[-1]['exit']}" if before else "no runs"))

    (mdir / "verify.json").write_text(json.dumps(out, indent=2), encoding="utf-8")
    fails = [r for r in out if r["status"] == "FAIL"]
    for r in fails:
        print(f"VERIFY FAIL {r['unit']} run {r['run']} {r['check']}: {r['detail']}")
    if not a.ci:
        print("note: local evidence is advisory (anything running as you can rewrite it); "
              "CI on a clean checkout is the verifier of record")
    print(f"{len(out)} checks, {len(fails)} failed → {mdir / 'verify.json'}")
    sys.exit(1 if (a.ci and fails) else 0)


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""af_metrics.py — compute reviewer/implementer metrics and AI share; write a markdown report.

Inputs : .atomforge/metrics/events.jsonl, evidence/snapshots/, verify.json, git history.
Output : docs/metrics/report-<DATE>.md  (and prints the headline table)
Every percentage is shown with its n, e.g. "75.0% (90/120)".
"""
import argparse, datetime as dt, json, re, statistics, subprocess
from collections import Counter, defaultdict
from pathlib import Path

EXCLUDE = re.compile(r"(^|/)(docs/|\.atomforge/|\.claude/|vendor/|node_modules/|dist/|build/)|^CLAUDE\.md$|\.bak\.|"
                     r"(package-lock\.json|yarn\.lock|pnpm-lock\.yaml|poetry\.lock|go\.sum|\.snap)$")
UNIT_TAG = re.compile(r"\[((?:atom|finding)-\d+)\]")


def git(root, *args):
    return subprocess.run(["git", "-C", str(root), *args], capture_output=True, text=True).stdout


def load_jsonl(p):
    return [json.loads(l) for l in p.read_text().splitlines() if l.strip()] if p.exists() else []


def pct(n, d):
    return f"{100 * n / d:.1f}% ({n}/{d})" if d else "n/a (0)"


def added_lines(patch_text):
    """Multiset of meaningful added lines, excluding docs/lockfiles/generated paths."""
    lines, path = Counter(), None
    for l in patch_text.splitlines():
        if l.startswith("diff --git "):
            path = l.split(" b/", 1)[1]
        elif path and l.startswith("+") and not l.startswith("+++") and not EXCLUDE.search(path):
            s = l[1:].strip()
            if s and s not in ("{", "}", ")", "];", "});"):   # ignore pure punctuation lines
                lines[s] += 1
    return lines


def parse_ts(s):
    return dt.datetime.fromisoformat(s.replace("Z", "+00:00"))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", default=".")
    ap.add_argument("--since", default="30 days ago", help="git --since value for AI share")
    a = ap.parse_args()
    root = Path(git(a.root, "rev-parse", "--show-toplevel").strip() or a.root)
    mdir = root / ".atomforge" / "metrics"
    evd = mdir / "evidence"
    ev = sorted(load_jsonl(mdir / "events.jsonl"), key=lambda e: parse_ts(e["ts"]))
    verify = json.loads((mdir / "verify.json").read_text()) if (mdir / "verify.json").exists() else []
    cap = 3
    state = root / ".atomforge" / "state.json"
    if state.exists():
        cap = json.loads(state.read_text()).get("metrics", {}).get("iterationCap", 3)

    by = defaultdict(list)
    for e in ev:
        by[e["cmd"]].append(e)

    # ---------- Reviewer ----------
    decisions = {d["finding"]: d for d in by["review-decision"]}
    tp = sum(d["label"] == "TP" for d in decisions.values())
    fp = sum(d["label"] == "FP" for d in decisions.values())
    fn_validate = sum(len(e.get("newFindings", [])) for e in by["validate"])
    # review-change catches that review missed: hygiene, out-of-scope files, test-integrity.
    fn_change = sum(len(e.get("hygiene", [])) + len(e.get("outOfScope", []))
                    + len(e.get("testIntegrity", [])) for e in by["review-change"])
    committed = {e["unit"]: e["ts"] for e in by["commit"]}
    post_bugs = [e for e in by["create-plan"]
                 if e.get("kind") == "bug" and e.get("relatedAtom") in committed
                 and parse_ts(e["ts"]) > parse_ts(committed[e["relatedAtom"]])]
    fn = fn_validate + fn_change + len(post_bugs)
    sev_ok = sum(d["label"] == "TP" and d.get("severityFinal") in (None, d["severityAgent"])
                 for d in decisions.values())
    p = tp / (tp + fp) if tp + fp else 0
    r = tp / (tp + fn) if tp + fn else 0
    f1 = 2 * p * r / (p + r) if p + r else 0

    # ---------- Implementer ----------
    impl_runs = Counter(e["unit"] for e in by["implement"])
    first_review = {}
    for e in by["review"]:
        first_review.setdefault(e["unit"], e)

    def high_after_label(f):
        d = decisions.get(f["id"])
        if d is None:                       # not yet labeled → use agent severity
            return f["severity"] == "HIGH"
        return d["label"] == "TP" and (d.get("severityFinal") or d["severityAgent"]) == "HIGH"

    first_pass = sum(not any(high_after_label(f) for f in e.get("findings", []))
                     for e in first_review.values())
    escalated = sum(n > cap for n in impl_runs.values())
    v = defaultdict(lambda: Counter())
    for x in verify:
        v[x["check"]][x["status"]] += 1

    # Code survival: last implement snapshot (cumulative) vs the unit's commit.
    surv_num = surv_den = 0
    last_snap = {}
    for e in by["implement"]:
        if e.get("snapshot"):
            last_snap[e["unit"]] = evd / e["snapshot"]
    for c in by["commit"]:
        snap = last_snap.get(c["unit"])
        if not snap or not snap.exists():
            continue
        impl = added_lines(snap.read_text())
        final = added_lines(git(root, "show", "--format=", "--unified=0", c["sha"]))
        surv_num += sum((impl & final).values())
        surv_den += sum(impl.values())

    # AI share over git history: lines in unit commits that came from the implement snapshot
    # ÷ all meaningful added lines in all commits since --since.
    ai_num = total = 0
    for sha in git(root, "log", f"--since={a.since}", "--format=%H", "--no-merges").split():
        final = added_lines(git(root, "show", "--format=", "--unified=0", sha))
        total += sum(final.values())
        m = UNIT_TAG.search(git(root, "log", "-1", "--format=%s", sha))
        snap = last_snap.get(m.group(1)) if m else None
        if snap and snap.exists():
            ai_num += sum((added_lines(snap.read_text()) & final).values())

    # Cycle time: unit's first event → commit, hours.
    first_ts = {}
    for e in ev:
        first_ts.setdefault(e["unit"], e["ts"])
    cycle = [(parse_ts(t) - parse_ts(first_ts[u])).total_seconds() / 3600
             for u, t in committed.items() if u in first_ts]
    post_units = {e["relatedAtom"] for e in post_bugs}

    rows = [
        ("Reviewer", "Precision", pct(tp, tp + fp)),
        ("Reviewer", "Recall", pct(tp, tp + fn)),
        ("Reviewer", "Escape rate", pct(fn, tp + fn)),
        ("Reviewer", "F1", f"{100 * f1:.1f}%"),
        ("Reviewer", "Severity accuracy", pct(sev_ok, tp)),
        ("Reviewer", "Escapes by stage", f"validate {fn_validate}, review-change {fn_change}, "
                                         f"post-commit {len(post_bugs)}"),
        ("Implementer", "First-pass acceptance", pct(first_pass, len(first_review))),
        ("Implementer", "Avg implement runs",
         f"{statistics.mean(impl_runs.values()):.2f} (n={len(impl_runs)})" if impl_runs else "n/a"),
        ("Implementer", f"Escalation rate (> {cap} runs)", pct(escalated, len(impl_runs))),
        ("Implementer", "TDD compliance (verified)",
         pct(v["tdd-red-first"]["PASS"], v["tdd-red-first"]["PASS"] + v["tdd-red-first"]["FAIL"])),
        ("Implementer", "Scope clean (verified)",
         pct(v["scope"]["PASS"], v["scope"]["PASS"] + v["scope"]["FAIL"])),
        ("Implementer", "Test integrity clean (verified)",
         pct(v["test-integrity"]["PASS"], v["test-integrity"]["PASS"] + v["test-integrity"]["FAIL"])),
        ("Implementer", "Code survival", pct(surv_num, surv_den)),
        ("Implementer", "Post-commit defect rate", pct(len(post_units), len(committed))),
        ("Implementer", "Median cycle time (h)",
         f"{statistics.median(cycle):.1f} (n={len(cycle)})" if cycle else "n/a"),
        ("Both", f"AI share of merged lines (since {a.since})", pct(ai_num, total)),
        ("Both", "Verify failures", str(sum(c["FAIL"] for c in v.values()))),
    ]

    today = dt.date.today().isoformat()
    md = [f"# Agent Metrics Report — {today}", "",
          f"Events: {len(ev)} · Units committed: {len(committed)} · Iteration cap: {cap}", "",
          "| Agent | Metric | Value |", "|---|---|---|"]
    md += [f"| {g} | {m} | {val} |" for g, m, val in rows]
    fails = [x for x in verify if x["status"] == "FAIL"]
    if fails:
        md += ["", "## Verify failures (claims not backed by evidence)", "",
               "| Unit | Run | Check | Detail |", "|---|---|---|---|"]
        md += [f"| {x['unit']} | {x['run']} | {x['check']} | {x['detail']} |" for x in fails]
    out = root / "docs" / "metrics" / f"report-{today}.md"
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text("\n".join(md) + "\n")
    print("\n".join(md))
    print(f"\n→ {out}")


if __name__ == "__main__":
    main()

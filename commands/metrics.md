# Command: metrics

Trigger: "metrics", "show agent metrics", "how are the agents doing", "metrics since 2026-11-01".
Gate: `state.json.metrics.enabled` is `true` (setup with `--metrics`). Repeatable. Read-only
toward application code — it only writes `.atomforge/metrics/verify.json` and a report under
`docs/metrics/`.

## Steps

1. Read `.atomforge/state.json`. If `metrics` is absent or `enabled` is not `true`, name the
   gate ("re-run setup with `--metrics`") and stop.
2. Run `python3 .atomforge/scripts/af_verify.py` → writes `.atomforge/metrics/verify.json`.
   It checks the agent's CLAIMS (`events.jsonl`) against EVIDENCE (recorded test runs, the
   tool-call hook log, implement snapshots, git).
3. Run `python3 .atomforge/scripts/af_metrics.py --since "<window>"` (default `30 days ago`;
   use the user's window if they gave one) → writes `docs/metrics/report-<DATE>.md`.
4. Report the headline table to the user, every percentage WITH its n:
   - Reviewer: precision, recall, escape rate, severity accuracy, escapes by stage.
   - Implementer: first-pass acceptance, avg implement runs, escalation rate, TDD compliance
     (verified), scope clean, test integrity clean, code survival, post-commit defect rate,
     median cycle time.
   - Both: AI share of merged lines, verify failure count.
   Say when n is too small to mean anything (n < 10) instead of quoting the percentage as a
   trend.
5. List every VERIFY FAIL (a claim not backed by evidence) by unit. These are findings, not
   footnotes. Never "explain away" a verify failure, and never edit anything under
   `.atomforge/metrics/evidence/` to make one pass.
6. Do NOT start any other command. Name the next step (e.g. `review atom-07`) and stop.

## Notes

- `evidence-integrity` FAIL means a line in `evidence/testruns.jsonl` was edited or
  corrupted after it was recorded; report it, the human decides. A PASS proves little: any
  process running as the user can rewrite evidence and recompute the chain. Local evidence is
  advisory; CI on a clean checkout is the verifier of record.
- `missing-claim` FAIL means a committed unit has no `implement` event with a snapshot (or,
  for an atom, no `review` / `validate` PASS event before its commit): the workflow was
  skipped or not recorded. Report it; never back-fill events.
- `tdd-red-first` SKIP means no tool-call evidence exists for that run (hook not installed,
  or a non-Claude harness). It is not a pass.
- `docs/metrics/report-*.md` is meant to be committed — it is the audit trail. Raw evidence is
  committed or git-ignored per team policy (see BOOTSTRAP.md §10).

## Example

> **User:** metrics
> **Agent:** verify → 14 checks, 1 FAIL (atom-07 run 1 `tdd-red-first`: red_before=0
> green_after=1 — claimed TDD red, but no failing recorded run before the first source
> write) → report written to `docs/metrics/report-2026-12-11.md` → "Precision 75.0% (9/12),
> recall 81.8% (9/11), first-pass 66.7% (4/6), avg implement runs 1.50 (n=6) — n is small,
> treat as indicative. atom-07 needs a look: `review atom-07`."

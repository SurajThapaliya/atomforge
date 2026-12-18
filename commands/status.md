# Command: status

Trigger: "status", "where are we", "what's next".
Gate: none. Read-only — this command never mutates anything.

## Steps

1. Run `python3 .atomforge/scripts/af.py status --json` (deterministic: statuses, units by
   status, active lock, units awaiting human approval, PROPOSED guardrails, unresolved HIGH
   rows) and `python3 .atomforge/scripts/af.py doctor` (state/doc mismatches, schema errors).
   Without python3, read `.atomforge/state.json` and scan `docs/` instead. Run
   `git log --oneline -5` if a repo exists.
2. Report, concisely:
   - SRS: status (NONE / IN-PROGRESS / READY)
   - Design guide: status (NONE / IN-PROGRESS / READY) — omit if absent/NONE
   - PRDs: each with its status (IN-PROGRESS / READY) — omit if none exist
   - DB schema: status (NONE / IN-PROGRESS / READY) — omit if absent/NONE
   - Guardrails: count of domain files present — omit if none exist
   - Stack & mode: `state.json.stack`, `state.json.mode`, `state.json.testRunner`
   - Phases: each plan with its status (IN-PROGRESS / READY)
   - Atoms: per phase — counts by status (DRAFT / READY / IMPLEMENTED / VALIDATED / COMMITTED)
     and the current in-flight atom if any
   - Review findings: any `OPEN` HIGH findings under `docs/atoms/reviews/` (these block
     validate/commit)
   - Findings (work items): counts by status (DRAFT / IMPLEMENTED / COMMITTED) under
     `docs/findings/` — omit if none exist
   - Metrics: `on` / `off` (`state.json.metrics.enabled`) and the date of the newest
     `docs/metrics/report-*.md` — omit if metrics is absent. Never run the verifier here.
   - Last commits
3. End with the single most sensible next command.

## Also: session recovery

Run this command's steps 1–2 silently at the start of ANY session (or after context
compaction) before acting on other requests — state on disk always beats memory.

## Example

> **User:** status
> **Agent:** "SRS READY · stack ts/express/postgres · mode normal · phase-01 READY
> (atom-01 ✓ COMMITTED, atom-02 ✓ COMMITTED, atom-03 DRAFT) · phase-02 IN-PROGRESS ·
> no OPEN HIGH review findings · findings: finding-01 COMMITTED, finding-02 DRAFT · last
> commit `a1b2c3d` · **next: `review-atom atom-03`**."

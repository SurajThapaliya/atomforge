# Command: review

Trigger: "review atom-03", "review finding-02", "review the code", "deep dive",
"review the payments area" (topic), "pre-review atom-04" (before implement).
Gate: post-implement: atom `IMPLEMENTED`/`VALIDATED`, finding `IMPLEMENTED`. Pre-implement
(`--pre`): atom `READY`/`REVIEWED`, finding `DRAFT`. Topic: any time. Repeatable.
Purpose: adversarial review by the **Review Agent in a fresh session**. You (the agent in this
conversation) do NOT review the code yourself: you already saw how it was written and share
its blind spots. Findings are RECORDED and PROPOSED, never auto-fixed.

## Steps

1. Start the review session (it runs a separate headless `claude -p` process with read-only
   tools in a throwaway worktree, and takes a few minutes; the Bash tool's 10-minute limit is
   enough):

   ```bash
   python3 .atomforge/scripts/af.py review-session atom-NN            # after implement
   python3 .atomforge/scripts/af.py review-session atom-NN --pre      # before implement
   python3 .atomforge/scripts/af.py review-session finding-NN [--pre] # bugs / small additions
   python3 .atomforge/scripts/af.py review-session --topic payments --paths 'src/payments/**'
   ```

   Optional: `--scan` (run installed dependency scanners), `--model <id>`, `--max-turns N`.
   - `af.py` builds the review package (unit doc without logs, the **recent changes** since
     the last review session, language skills, external/internal dependencies, upstream
     services, import graph, ACTIVE guardrails, prior findings, bottleneck checklist), runs
     the session, keeps only findings whose `file:line` is in scope, appends a
     `## Run NN` section to `docs/atoms/reviews/<unit-or-review-topic>.md`, links it both ways
     (unit doc `- Reviews:` + `## Review Log`, `state.json`, Related Atom for findings, every
     overlapping atom for topics) and prints a four-point summary.
   - If it fails (no `claude` CLI, timeout, no JSON), nothing is recorded: report the error.
     Do not write findings yourself instead, except under the fallback below.
2. Read the new run section. **Metrics** (only if `state.json.metrics.enabled`): append one
   `review` event listing every finding of this run with id, severity, file, line
   (master-instructions §8).
3. Report to the user: the four-point summary as printed, then the findings grouped by
   severity, then ask which to fix:
   - User approves (all, or specific ids) → set those rows `APPROVED`, `Label: TP`,
     `Final severity` = the agent's (or the user's correction), then hand off to `implement`
     (fix-cycle), which prints them at `af.py begin`, fixes them, and marks them `FIXED`.
     For a **pre-implement** run, APPROVED means "change the unit doc first": go to
     `review-atom` (a high-risk atom then needs re-approval because its doc changed).
   - User declines → ask once: "invalid, deferred, or accepted risk?" → set
     `WONT-FIX invalid: <reason>` (`Label: FP`, `Final severity: —`), or
     `WONT-FIX deferred: <reason>` / `WONT-FIX accepted-risk: <reason> expires YYYY-MM-DD`
     (`Label: TP`; an accepted risk always carries an end date, at most a year ahead).
   - **HIGH rows** (by Severity or Final severity) are different: deferring or accepting one
     carries the user's name. Do not write it; ask the user to run, in their own terminal,
     `python3 .atomforge/scripts/af.py accept-risk F-N --reason "…" --expires YYYY-MM-DD`
     (`--kind deferred` for a deferral). A HIGH **security** finding also needs
     `af.py second-approve F-N` by a different person; until then it still blocks
     validate/commit. The hook blocks the agent from writing these rows or any `[by …]`
     signature.
   - `NOTE` rows are guidance for the implementer; no decision needed.
   - You may change only Status, Label and Final severity of a row; the gate hook blocks
     any other change to rows already recorded.
   - **Metrics**: append one `review-decision` event per decided finding.
4. HIGH rows left `OPEN` or `APPROVED` block `validate` and `commit`; say so explicitly.

## Fallback: no headless CLI (selfReview)

Only when the harness has no `claude -p` (set `"review": {"headless": false}` in
state.json once): review inline with the checklist in `.claude/agents/atom-reviewer.md`
(or `.atomforge/agents/`), write the run section yourself, and mark its heading
`(selfReview)`. A selfReview does not satisfy `af.py check-reviewed` for atoms or for
risk-tagged findings: say so to the user.

## Example

> **User:** review atom-02
> **Agent:** runs `af.py review-session atom-02` → prints: "1. Session: New session started —
> id …, model …; 2. Checked: skills typescript, postgres …; 3. Bottlenecks: HIGH
> migrations/001:14 user_id FK unindexed, linear scan per request; 4. Report:
> docs/atoms/reviews/atom-02-db-schema-tasks.md#run-01 — links ✔" → "1 HIGH blocks commit.
> Fix which?" → user: "fix the HIGH; the LOW is deferred" → F-02.1 → APPROVED / TP, F-02.2 →
> `WONT-FIX deferred: docs pass in phase-03` / TP → hand-off to `implement`.

# Command: validate

Trigger: "validate", "validate implement", "check it's implemented properly".
Gate: atom status `IMPLEMENTED`. Repeatable.
Purpose: independent verification that the atom is FULLY and PROPERLY implemented.

## Steps

1. Re-read the atom document fresh, then verify each claim against reality:
   - Every file the atom says it creates/modifies actually contains the specified behavior.
   - Run `state.json.testRunner` — full suite green, and the atom's own tests exist and pass.
   - Every verification step listed in the atom executes successfully — actually run them.
   - Acceptance scenarios for the traced FRs hold.
   - No HIGH finding that is `OPEN` or `APPROVED`: `python3 .atomforge/scripts/af.py check-high`
     exits 0.
   - The code is what the Review Agent last saw: `python3 .atomforge/scripts/af.py
     check-reviewed atom-NN` exits 0. If it fails (no review session, or code changed since),
     run `review` (it starts `af.py review-session`) before validating.
   - Test quality floor: `python3 .atomforge/scripts/af.py test-quality atom-NN` exits 0:
     no test removed, no skip/only/xfail added, every test has an assertion (Python by AST,
     JS/TS by block scan), changed-line coverage at or above
     `state.json testQuality.changedLineCoverage` (default 80%) when a `coverage.xml` /
     `lcov.info` exists (run the suite with coverage on first), and, for Risk: high units, the
     `testQuality.mutationCommand` passes when one is configured.
2. Outcome:
   - **All pass** → `python3 .atomforge/scripts/af.py transition atom-NN VALIDATED` (it re-runs
     `af.py gate validate` and refuses if any check above fails; doc +
     state.json + transitions.jsonl); log the validation run
     (date, suite result, checks) in the atom's `## Implementation Log`. Next: `review-change`.
   - **Anything fails** → status stays `IMPLEMENTED`. Log each failure as a finding in the
     atom's review-findings file (severity per impact, `Found by: validate`), report to the
     user, and ASK how to proceed (fix now via `implement`, or accept-with-reason — recorded
     with a WONT-FIX category per master-instructions §5). Never quietly patch code from
     this command — validation only observes.
3. **Metrics** (only if `state.json.metrics.enabled`): append a `validate` event with
   `result` (`PASS`/`FAIL`) and `newFindings` (id + severity of every finding this run
   added). Each one is an issue `review` should have caught — a reviewer miss.

## Example

> **User:** validate atom-02
> **Agent:** re-runs every atom verification step → `npm test` green ✓ → atom's own tests
> exist ✓ → findings file has no OPEN HIGH ✓ → `VALIDATED`, run logged. "Next:
> `review-change`." (Had a check failed: finding logged, status stays IMPLEMENTED, user asked.)

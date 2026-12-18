# Command: review-change

Trigger: "review change", "review the changes", "check the diff".
Gate: atom status `VALIDATED` (recommended flow), or finding status `IMPLEMENTED` — also
runnable standalone anytime.
Purpose: final pre-commit inspection of the actual git diff.

## Steps

1. Run `git status` and `git diff` (plus `git diff --staged` if anything is staged).
2. Check the diff itself:
   - **Scope**: every changed file belongs to the current atom or finding. Unrelated
     drive-by changes are flagged — they go to their own atom/commit, not this one.
   - **Hygiene**: no debug prints, commented-out code, secrets/keys, stray formatting churn,
     accidental file-mode or lockfile changes.
   - **Completeness**: nothing the atom requires is missing from the diff (untracked files
     forgotten with `git add` are the classic).
   - **Consistency**: atom or finding doc, findings file, and logs were updated and are part
     of the change set if they live in the repo.
   - **Test integrity**: compare test files in the diff against `HEAD` — any test deleted,
     any skip/only/xfail/`@Disabled`/`it.skip` marker added, or any trivial assertion
     (`assert True`, `expect(true).toBe(true)`) added is a **HIGH** item. (Same rules as
     `af_verify.py`'s `test-integrity` check.)
   - **Security scans**: run `python3 .atomforge/scripts/af.py scan <unit>`. It runs whichever
     of gitleaks (secrets, `--redact`), semgrep (SAST), osv-scanner / npm audit / pip-audit
     (known-vulnerable dependencies) are installed on the unit's files, and appends each hit
     to the unit's review file as a row (`Found by: review-change`, tagged `security`; never
     the matched value). Exit 1 = a HIGH was recorded. Scanners that are not installed are
     listed: say so in the report (the CI template runs gitleaks on every PR) and do the
     manual checks of the `owasp` and `secrets` skills.
   - **Dependencies**: run `python3 .atomforge/scripts/af.py deps-check <unit>`. Every
     dependency added or changed since `af.py begin` must be pinned, have an allowed license
     and be approved by a human (`af.py approve-dep name@version`, their terminal). `commit`
     refuses until it passes (the `dependencies` skill has the steps).
3. Final check: run `state.json.testRunner` one last time on the exact working tree, then
   `python3 .atomforge/scripts/af.py check-high` (HIGH findings OPEN or APPROVED block
   `commit`).
4. Report: files changed, +/- lines, verdict per check, and any flagged items with a proposed
   resolution. If clean → tell the user `commit` is next. If not → list exactly what to fix
   first (usually a fix-cycle via `implement` or splitting the diff). Hygiene, scope,
   secrets or test-integrity issues not already recorded are added, with
   `Found by: review-change`, to the unit's own review file in `docs/atoms/reviews/`:
   - **atom** → `docs/atoms/reviews/atom-NN-<short-name>.md` (`state.json.atoms[...].reviews`).
   - For an independent review of the whole unit, use `review` instead: it starts the
     fresh-session Review Agent (`af.py review-session`) and writes the same files. A
     risk-tagged finding needs that review session before `commit` (`af.py check-reviewed`).
   - **finding (bug / small addition)** → `docs/atoms/reviews/finding-NN-<short-name>.md`.
     If it does not exist, create it from `.atomforge/blueprints/review-blueprint.md` with
     `- Finding:` and `- Related Atom:` header lines instead of `- Atom:`. Then link it both
     ways: the finding doc gets `- Reviews: docs/atoms/reviews/finding-NN-<short-name>.md`,
     and `state.json.findings[...].reviews` gets the same path.
   - **Finding with `Related Atom: atom-NN`** → also append to that atom's
     `## Related Findings` line: `— reviewed: docs/atoms/reviews/finding-NN-<short-name>.md`.
     Whoever works on the atom next then sees the bug's review.
   Record the run even when it is clean (a `## Run` section whose table says "no findings"),
   so a later commit can show the review happened.
5. **Metrics** (only if `state.json.metrics.enabled`): append a `review-change` event with
   `verdict` (`clean`/`issues`), `outOfScope` (changed files minus the unit's `## Files` and
   its docs — `docs/` and `.atomforge/` are always in scope), `hygiene` (one short
   `what at file:line` string per item), and `testIntegrity`.

## Example

> **User:** review change
> **Agent:** `git diff` → 4 files, +182/−3 → scope ✓ (all atom-02), hygiene ✗ (one
> `console.log` left in `db.ts:41`), completeness ✓, suite green ✓ → "Remove the debug line
> (quick `implement` fix-cycle), then `commit`."

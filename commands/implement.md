# Command: implement

Trigger: "implement atom-03", "implement finding-04", "implement", "write the code", "okay fix
it" (after a review).
Gate: atom `Status: READY` — refuse otherwise and point to `review-atom`. OR finding
`Status: DRAFT` (first pass) or `IMPLEMENTED` (fix-cycle after a user-approved finding from
optional review) — findings have no READY gate; `create-plan`'s Socratic questioning already
vetted it. A risk-tagged finding (`Risk: high` or any `Risk tags`) also needs a human approval
first (`af.py approve finding-NN`, run by the user in their own terminal). This is the ONLY
command that writes production code.

**Enforced, not just written down.** `af.py begin` checks this gate and opens a write lock
(`.atomforge/active.json`) scoped to the unit's `## Files`. With Claude Code, the PreToolUse
gate hook blocks every source write outside that lock and every file outside that list. If a
write is blocked, do not work around it (no `python -c`, no other path): report the block to
the user and fix the unit doc or the plan instead.

## Steps

0. **Open the lock:** `python3 .atomforge/scripts/af.py begin <unit>`. It prints
   `{"unit", "run", "startSha", "files", "reviewItems"}`. If it refuses, report its message and STOP: it
   names the unmet gate (wrong status, missing human approval, doc changed after approval,
   empty `## Files`, another unit already in implement).
1. Read `.atomforge/state.json`, the atom or finding document in full, and the relevant skill
   files for every stack it touches. Skill-file MUSTs are binding.
   - **Review items first:** `reviewItems` lists rows from the unit's review file and any
     overlapping topic review (`docs/atoms/reviews/`), written by the fresh-session Review
     Agent. Fix every `APPROVED` row (and only those) in this run and set it `FIXED` with the
     run number; follow every `NOTE` row; an `OPEN` HIGH row means the user has not decided
     yet: ask before coding around it.
   - **Metrics** (only if `state.json.metrics.enabled`): `startSha`, `run` and
     `filesPlanned` are the values `af.py begin` printed — use them, do not recompute.
     Run tests ONLY via `state.json.testRunner` as written — it records each run as evidence.
     If `git status --porcelain` shows changed/untracked files outside `docs/`,
     `.atomforge/`, `.claude/`, `CLAUDE.md` that are not this unit's own earlier work, tell
     the user first: they will land in the snapshot and count as scope violations (commit,
     stash, or `.gitignore` them — e.g. build caches).
2. Execute per `state.json.mode`:

   **tdd mode** — RED → GREEN → REFACTOR:
   a. Write the test exactly as the atom or finding specifies. Run `state.json.testRunner`.
   b. It MUST fail for the expected reason. Record in its `## Implementation Log` the failing
      test name(s) and a one-line assertion summary (e.g. "`creates task` — expected 201,
      got 404"). NEVER paste raw test output: it can contain secrets, connection strings or
      customer data (NPI). If it passes, STOP — the test is wrong or the feature exists.
   c. Write the minimal implementation. Run the suite: new test green, nothing else broken.
   d. Refactor only what this atom or finding dirtied; suite stays green.

   **normal mode**:
   a. Write the implementation as the atom or finding specifies.
   b. Write/extend the tests listed in it. Run `state.json.testRunner` — full suite green.

3. Fix-cycles (arriving from `review` / `validate` findings): implement ONLY the findings the
   user approved, reference the finding ids in the log, and update the findings file status
   (`APPROVED` → `FIXED`).
4. Log everything in its `## Implementation Log`: `<date> — files touched — tests run —
   result — deviations from the atom or finding (if any, with reason)`.
5. If reality forces a deviation from the atom or finding's code, UPDATE the document to match
   what was actually built (it stays truthful), and note the deviation in the log.
6. **Metrics** (only if enabled), before `af.py end`:
   a. `.atomforge/scripts/af-snapshot.sh <unit> <run> <startSha>` → prints
      `snapshots/<unit>-impl-<run>.patch` (the script writes it; never write it yourself).
   b. Append the `implement` event (master-instructions §8) via `af-event.sh`: `mode`,
      `startSha`, `filesPlanned`, `filesTouched`, `claimRedObserved` (tdd: you saw the
      expected failure), `claimSuiteGreen`, `fixedFindings`, `snapshot`, `escalated`.
   c. **Iteration cap**: if `run > state.json.metrics.iterationCap`, set `escalated: true`
      and say so plainly: "atom-NN has needed <run> implement runs (cap <cap>) — recommend a
      human takeover or splitting the atom." Do not block; the human decides.
7. **Close the lock:** `python3 .atomforge/scripts/af.py end <unit>`. It sets the unit
   `IMPLEMENTED` in `state.json` and the doc's `Status:` line, removes the lock, and warns
   about changed files outside `## Files` — report any such warning to the user. Never set
   `IMPLEMENTED` by hand (the gate hook refuses it). To give up without a status change:
   `af.py abort <unit>`. Do NOT commit — that is the `commit` command. For an atom,
   review/validate normally happen first; for a finding, they're optional (go straight to
   `commit` if the user is satisfied, unless it is risk-tagged — then `review-change` is
   required before `commit`).

## Recovery

- **Checkpoint:** `af.py begin` saves the unit's planned files as they were (and a git ref
  `refs/af/<unit>/run-N`). If an attempt goes wrong, `python3 .atomforge/scripts/af.py rollback
  <unit> --yes` restores those files, drops the lock and undoes that run's IMPLEMENTED; the
  broken attempt is kept as a `pre-rollback-*` checkpoint. Ask the user before rolling back
  work they may want to keep.
- **Iteration cap:** after `iterationCap` implement runs on one unit (default 5, set in
  state.json; with or without metrics) `af.py begin` refuses and sets the unit `BLOCKED`.
  Stop and tell the user what keeps failing; the unit doc or plan probably needs to change.
  Only a human clears it: `af.py unblock <unit> --reason ...`.
- **State/doc mismatch:** if `af.py doctor` reports one, do not guess. Ask the user, who runs
  `af.py repair <unit> --use doc|state --reason ...` in their own terminal.

## Example (tdd mode)

> **User:** implement atom-02
> **Agent:** `af.py begin atom-02` (lock on the 2 listed files) → writes
> `migrations/001-tasks.test.ts` → `npm test` → FAILS (logged: "`creates tasks table` —
> relation tasks does not exist") → writes the migration → suite green → no refactor needed →
> (metrics on: `af-snapshot.sh atom-02 1 a1b2c3d` + `implement` event) → `af.py end atom-02`
> → status `IMPLEMENTED`. "Not committed yet — next: `review atom-02` or
> `validate atom-02`."

## Example (finding, normal mode)

> **User:** implement finding-04
> **Agent:** `finding-04-export-null-check.md` is `DRAFT`, `Risk: low` → `af.py begin
> finding-04` → implements the null check
> directly (normal mode: implementation first) → writes the listed test → `npm test` green →
> `af.py end finding-04` → status `IMPLEMENTED`. "Not committed yet — `review`/`validate` optional here; next:
> `commit` when ready."

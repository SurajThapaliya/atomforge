# Command: create-plan

Trigger: "create plan", "create the plan", "plan the phases", "add a feature", "there's a bug
in X", "quick fix for Y".
Gate: SRS READY + `state.json.stack` and `state.json.mode` set (run `define-stack` first).
Usable at ANY point of development — later runs add/revise phases or findings, they never
silently rewrite READY ones. Output: either a phase plan in `docs/plans/`, or a work-item
finding in `docs/findings/`.

Note: Path 1 (step 4 below) can itself leave `srs.status` at `IN-PROGRESS` if it appended
FR/NFR ids to a previously-READY SRS. That's fine within the SAME invocation — the gate is
checked once, at the start, and the run completes normally. But if the user never re-locks the
SRS afterward, the NEXT `create-plan` invocation will find the gate unsatisfied — standard gate
failure applies: name it, point to `mark-ready srs`, stop.

## Steps

1. Read `.atomforge/state.json`, `docs/srs.md`, every installed `.atomforge/skills/*.md`
   relevant to the stack, any existing `docs/plans/*.md`, and every `docs/guardrails/*.md`
   present. If `state.json.design.status` is not `NONE`/absent, also read
   `docs/design/design-guide.md` — UI phases MUST reference it (tokens, components, page
   blueprints, asset paths). If `state.json.dbSchema.status` is not `NONE`/absent, also read
   `docs/db-schema.md` — phase items touching persistence MUST reference its table/column
   definitions by name (once it's READY).
2. **Triage, always asked first**: "Is this substantial enough for its own phase (multiple
   atoms), or a quick bug/small addition?" Never infer silently.

### Path 1 — Feature (phase plan)

3. If the request isn't already covered by existing FR/NFR ids, ask one question at a time —
   purpose, constraints, edge cases, trade-offs between 2-3 approaches — surfacing at least
   one alternative the user didn't mention, until scope is solid (same discipline as
   `initial-setup`'s Socratic mode).
4. If step 3 surfaced scope not already covered by an existing FR/NFR id, append new
   `FR-#`/`NFR-#` ids to `docs/srs.md`. If nothing new was surfaced, skip this step — proceed
   straight to splitting into phases using only existing ids. If `srs.status` is `READY`, warn
   the user it's locked and ask whether to reopen it — proceed only on explicit confirmation,
   same as `initial-setup`'s reopen mechanic. If the user declines to reopen, stop — there is no
   way to trace the new scope to an FR/NFR id, so this phase can't be created until either the
   SRS is reopened or the request is dropped. Once reopened (status back to `IN-PROGRESS`),
   append the new ids, flagging any affected READY plans/atoms.
5. Split the work into 2-6 phases. A phase is a shippable, testable slice ordered by
   dependency (foundation → features → hardening). Name format:
   `docs/plans/phase-NN-<short-name>.md` (NN zero-padded, sequential).
6. For each phase, instantiate `.atomforge/blueprints/plan-blueprint.md`. Every phase item MUST
   trace to FR/NFR ids; every FR MUST land in exactly one phase. Plans MUST comply with every
   MUST in the installed skill files AND every `ACTIVE` row in the `docs/guardrails/*.md`
   files covering an item's domain (`PROPOSED` rows are not binding). Persistence-touching items reference `docs/db-schema.md` by table/column name
   (once it's READY).
7. After writing or updating a phase plan's §4 Data & Schema Changes, merge those changes into
   the cumulative `docs/db-schema.md`: if it doesn't exist yet, instantiate it from
   `.atomforge/blueprints/db-schema-blueprint.md` and set `state.json.dbSchema.status =
   "IN-PROGRESS"`; add or update the relevant table definitions; then append a row to its
   Change Log (`<date> | phase-NN | <what changed>`). Skip this step if §4 is empty (no
   schema-touching work in that phase).
8. New plans get `Status: IN-PROGRESS`. Register each phase in `state.json.plans`
   (`"phase-01-foundation": "IN-PROGRESS"`).
9. Re-runs (plan revision): IN-PROGRESS phases may be edited freely; READY phases require the
   user to reopen before touching the file (propose the change + diff summary first); never
   renumber existing phases, new work appends new phases.
10. Present each phase plan for review. Remind: `mark-ready phase-NN` locks a phase;
    `create-atoms phase-NN` is next.

### Path 2 — Bug/small addition (finding)

3. Ask a lighter Socratic pass (typically 1-3 questions): what's broken/needed, where, how do
   we know it's fixed.
4. **Escalation check, ongoing during questioning**: if it becomes clear this needs multiple
   independently-testable pieces or spans many unrelated files, stop and ask: "This looks
   bigger than a quick finding — scope it as a phase instead?" On confirmation, switch to
   Path 1 (carry over anything already discussed); otherwise continue as a finding.
5. Instantiate `.atomforge/blueprints/finding-blueprint.md` →
   `docs/findings/finding-NN-<short-name>.md` (`NN` from `python3 .atomforge/scripts/af.py next-id finding`,
   which never reuses a number; formerly `state.json.nextFinding`, incremented
   and written back immediately). Contents: description, root cause/rationale, exact files
   touched, COMPLETE code (test + implementation, honoring `state.json.mode` exactly like an
   atom), verification steps. Code blocks are COMPLETE — no `...`, no "similar to above", no
   TODOs, same rule as atoms. Fill `Risk:` and `Risk tags:` (`auth, pii, money, migration,
   crypto, infra, external`) honestly. A risk-tagged finding needs a human approval
   (`af.py approve finding-NN`, run by the user) before `implement`, and `review-change`
   before `commit` — tell the user so when you present it.
6. **Related atom (optional)**: if this finding concerns existing atom work, add
   `Related Atom: atom-NN` to its header, and add a matching `finding-NN` line to that atom's
   own `## Related Findings` section (both directions, always).
7. Register in `state.json.findings`: `"finding-NN-<short-name>": { "status": "DRAFT",
   "file": "docs/findings/finding-NN-<short-name>.md" }` (plus `"relatedAtom": "atom-NN"` if
   applicable).
   - **Metrics** (only if `state.json.metrics.enabled`): if the finding is a BUG (not a small
     addition) with a `Related Atom` that is already `COMMITTED`, append a `create-plan`
     event `{"unit":"finding-NN","relatedAtom":"atom-NN","kind":"bug"}` — a post-commit
     defect for the implementer and an escape for the reviewer. Ask "bug or addition?" if
     it isn't clear; never guess.
8. Present the finding. Remind: `implement finding-NN` can start immediately — no
   `mark-ready` step for findings.

## Example

> **User:** create plan
> **Agent:** triage → "feature" → produces `docs/plans/phase-01-foundation.md` (FR-1, FR-2)
> and `docs/plans/phase-02-task-crud.md` (FR-3…FR-8) → user: "move FR-8 to a new phase" →
> agent appends `phase-03-recurrence.md`, updates phase-02 (IN-PROGRESS, so editable) →
> "Review and `mark-ready phase-01` when satisfied."

> **User:** create plan — the export button throws a null error when there are zero rows
> **Agent:** triage → "bug/small addition" → one question (which page?) → writes
> `docs/findings/finding-04-export-null-check.md` with the fix + a regression test →
> `nextFinding` = 5 → "Ready to `implement finding-04` directly — no mark-ready needed."

> **User:** create plan — bulk CSV import for tasks
> **Agent:** triage → user says "small addition" → while scoping (which formats? validation
> rules? partial-failure behavior?) it's clear this needs its own parser, a background job, and
> an error-report UI → "This looks bigger than a quick finding — scope it as a phase instead?"
> → user agrees → switches to Path 1, appends FR-20, writes `phase-04-bulk-import.md`.

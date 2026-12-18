# Command: initial-setup

Trigger: "initial-setup", "let's start requirements", "specify <source>" (alias), "brainstorm"
(alias, once an SRS already exists).
Input: a requirement source — `requirement.md`, any file the user points to, plain description
in chat, or a READY PRD (`docs/prd/prd-NN-*.md`, produced by `create-prd`). Gate: setup
complete. Output: `docs/srs.md`. Repeatable: unlimited rounds, before or after the SRS exists.

## Steps

1. Read `.atomforge/state.json` and, if it exists, `docs/srs.md` in full — every round starts
   from the document on disk, not from memory of earlier rounds.
2. If `srs.status` is `READY`: warn the user it's locked and ask whether to reopen (reopening
   sets status back to `IN-PROGRESS`; any READY plans/atoms affected by the change must be
   flagged for re-review). Proceed only on explicit confirmation.
3. If the source is design material (a design export, mocks, logo/CSS files, or purely visual
   requirements), point the user to `capture-design` — that content belongs in the design
   guide, not the SRS. The SRS stays WHAT/WHY; functional requirements extracted from a design
   ("the site MUST have a pricing page") still belong here.
4. **If the source is a PRD (`prd-NN-*`):**
   - If the named PRD is NOT `READY` (still `IN-PROGRESS`): stop — report the unmet gate
     (`prd-NN is not READY`) and name the command that satisfies it (`mark-ready prd-NN`). Do
     not draft or append anything from it.
   - No SRS exists yet → treat it as the requirement source for step 6's first draft.
   - SRS already exists → append new `FR-#`/`NFR-#` ids at the end (never renumber), noting
     `Source: prd-NN-<name> (appended <date>)` in the SRS header. Append a Merge Log row to
     the PRD: `<date> | docs/srs.md | FR-x…FR-y`.
5. Socratic mode: explore the requirement (or the new angle, on a later round) with ONE
   question at a time; prefer multiple-choice. Surface trade-offs and at least one alternative
   the user didn't mention. Do not draft until enough is understood — if the user already gave
   full detail, confirm scope back to them instead of re-asking.
6. Apply the result to `docs/srs.md`:
   - **No SRS yet**: instantiate `.atomforge/blueprints/srs-blueprint.md` → `docs/srs.md`. Fill
     every section; requirements testable, numbered `FR-#`/`NFR-#`; WHAT/WHY only (tech names
     go in §8 Tech Stack, never scattered through requirements); unknowns → Open Questions.
   - **SRS exists**: apply agreed changes DIRECTLY: update requirements, renumber nothing
     (retired requirements get `~~strikethrough~~ (removed <date>)`), append new FR/NFR ids at
     the end.
7. Set `state.json.srs.status = "IN-PROGRESS"`. If the source declared a tech stack, record it
   in `state.json.stack` (`define-stack` confirms later). Never set `READY` yourself.
8. Present the draft/changes section by section (≤ 40 lines per chunk). End each round with a
   one-paragraph summary of what changed and the reminder: `mark-ready srs` locks it when the
   user is satisfied. The original requirement file is theirs — they may delete or keep it;
   `docs/srs.md` is the source of truth and never references the original file's path (a
   merged PRD is the one exception — its Merge Log entry legitimately names it).

## Example

> **User:** initial-setup requirement.md
> **Agent:** asks purpose/actors/success-criteria one at a time → drafts `docs/srs.md` with
> FR-1…FR-8, scenarios, 2 open questions → presents section by section → "Iterate by running
> `initial-setup` again; lock with `mark-ready srs`."

> **User:** initial-setup — do tasks really need subtasks?
> **Agent:** SRS already exists and is READY → confirms reopen → explores the trade-off one
> question at a time → user decides to drop them → strikes FR-5 through with the date →
> "Changed: FR-5 removed, SRS reopened to IN-PROGRESS. Lock again with `mark-ready srs` when
> satisfied."

> **User:** initial-setup prd-02-referrals
> **Agent:** `docs/prd/prd-02-referrals.md` is READY; `docs/srs.md` is already READY → appends
> FR-12…FR-15 from the PRD's user stories, reopens the SRS, flags phase-01 (READY) as affected
> → "Review the new requirements; lock again with `mark-ready srs`. prd-02-referrals Merge Log
> updated."

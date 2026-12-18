# Workflow Commands Enhancement Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Merge `specify`+`brainstorm` into `initial-setup`; overhaul `create-plan` to triage
feature-vs-bug, ask Socratic questions, and append SRS ids as needed; add a lightweight
`docs/findings/` path for bugs/small additions; default TDD off; add an AI-harness bootstrap
question that installs AtomForge's commands as real Claude Code slash commands.

**Architecture:** Same as the PRD/guardrails/db-schema plan — pure markdown command/blueprint
files, `state.json` state model, `bootstrap.sh`/`bootstrap.ps1` scripts. No app code, no test
runner; verification is structural (grep, `bash -n`, `jq`, temp-target smoke tests).

**Tech Stack:** Markdown, bash, PowerShell, JSON.

## Global Constraints

- **Depends on** `docs/history/prd-guardrails-db-schema-implementation.md` having landed first —
  this plan's Task 1 (`initial-setup.md`) carries over that plan's PRD-reading edit to
  `specify.md`, and Task 11 bumps `VERSION` from `1.2.0` (this plan assumes that value is
  already on disk) to `1.3.0`. If that plan hasn't run yet, run it first.
- Every command file keeps the existing shape exactly: `Trigger:` / `Gate:` / numbered
  `## Steps` / `## Rules` (if any) / `## Example`.
- Findings (work items) NEVER go through `create-atoms`, NEVER get a `READY` status, and are
  NEVER a `mark-ready` target — this is what makes them lighter than atoms. Don't accidentally
  reintroduce a lock step for them in any file touched below.
- Guardrails files (from the prior plan) are also never a `mark-ready` target — same rule,
  don't confuse the two "never locked" document types when editing `mark-ready.md`.
- Design source of truth: `docs/history/workflow-commands-enhancement-design.md` (this repo).
  Every task implements a specific decision from that file.
- No placeholders: every new/modified file below has complete, final content — no `TBD`, no
  "similar to Task N".

---

### Task 1: `commands/initial-setup.md` (new) — replaces `specify` + `brainstorm`

**Files:**
- Create: `atomforge/commands/initial-setup.md`
- Delete: `atomforge/commands/specify.md`
- Delete: `atomforge/commands/brainstorm.md`

**Interfaces:**
- Consumes: `templates/srs-blueprint.md`, `docs/prd/prd-NN-*.md` (from the prior plan).
- Produces: `docs/srs.md`, same shape every other command already expects (`srs.status` field
  in `state.json`, `FR-#`/`NFR-#` ids).

- [ ] **Step 1: Write `commands/initial-setup.md`**

```markdown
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
4. **If the source is a READY PRD:**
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
```

- [ ] **Step 2: Delete the superseded command files**

```bash
git rm atomforge/commands/specify.md atomforge/commands/brainstorm.md
```

- [ ] **Step 3: Verify**

Run: `test -f atomforge/commands/initial-setup.md && test ! -f atomforge/commands/specify.md && test ! -f atomforge/commands/brainstorm.md && echo OK`
Expected: `OK`.

- [ ] **Step 4: Commit**

```bash
git add atomforge/commands/initial-setup.md
git commit -m "feat(atomforge): merge specify+brainstorm into initial-setup"
```

---

### Task 2: `commands/create-plan.md` — triage, Socratic mode, SRS-append, findings path

**Files:**
- Modify: `atomforge/commands/create-plan.md` (full rewrite)

**Interfaces:**
- Produces (Path 2): `docs/findings/finding-NN-<short-name>.md`, consumed by Task 6's
  `implement.md`/`review-change.md`/`commit.md` edits and Task 5's new blueprint.
- Consumes: `state.json.nextFinding` (defined in Task 8).

- [ ] **Step 1: Replace the file's content in full**

```markdown
# Command: create-plan

Trigger: "create plan", "create the plan", "plan the phases", "add a feature", "there's a bug
in X", "quick fix for Y".
Gate: SRS READY + `state.json.stack` and `state.json.mode` set (run `define-stack` first).
Usable at ANY point of development — later runs add/revise phases or findings, they never
silently rewrite READY ones. Output: either a phase plan in `docs/plans/`, or a work-item
finding in `docs/findings/`.

## Steps

1. Read `.atomforge/state.json`, `docs/srs.md`, every installed `.atomforge/skills/*.md`
   relevant to the stack, any existing `docs/plans/*.md`, and every `docs/guardrails/*.md`
   present. If `state.json.design.status` is not `NONE`/absent, also read
   `docs/design/design-guide.md`. If `state.json.dbSchema.status` is not `NONE`/absent, also
   read `docs/db-schema.md`.
2. **Triage, always asked first**: "Is this substantial enough for its own phase (multiple
   atoms), or a quick bug/small addition?" Never infer silently.

### Path 1 — Feature (phase plan)

3. If the request isn't already covered by existing FR/NFR ids, ask one question at a time —
   purpose, constraints, edge cases, trade-offs between 2-3 approaches — surfacing at least
   one alternative the user didn't mention, until scope is solid (same discipline as
   `initial-setup`'s Socratic mode).
4. Append new `FR-#`/`NFR-#` ids to `docs/srs.md` (reopening it if `READY`, flagging affected
   READY plans/atoms — the standard reopen rule) so the new work traces to something.
5. Split the work into 2-6 phases. A phase is a shippable, testable slice ordered by
   dependency (foundation → features → hardening). Name format:
   `docs/plans/phase-NN-<short-name>.md` (NN zero-padded, sequential).
6. For each phase, instantiate `.atomforge/blueprints/plan-blueprint.md`. Every phase item MUST
   trace to FR/NFR ids; every FR MUST land in exactly one phase. Plans MUST comply with every
   MUST in the installed skill files AND every `docs/guardrails/*.md` file covering an item's
   domain. Persistence-touching items reference `docs/db-schema.md` by table/column name
   (once it's READY).
7. New plans get `Status: IN-PROGRESS`. Register each phase in `state.json.plans`
   (`"phase-01-foundation": "IN-PROGRESS"`).
8. Re-runs (plan revision): IN-PROGRESS phases may be edited freely; READY phases require the
   user to reopen before touching the file (propose the change + diff summary first); never
   renumber existing phases, new work appends new phases.
9. Present each phase plan for review. Remind: `mark-ready phase-NN` locks a phase;
   `create-atoms phase-NN` is next.

### Path 2 — Bug/small addition (finding)

3. Ask a lighter Socratic pass (typically 1-3 questions): what's broken/needed, where, how do
   we know it's fixed.
4. **Escalation check, ongoing during questioning**: if it becomes clear this needs multiple
   independently-testable pieces or spans many unrelated files, stop and ask: "This looks
   bigger than a quick finding — scope it as a phase instead?" On confirmation, switch to
   Path 1 (carry over anything already discussed); otherwise continue as a finding.
5. Instantiate `.atomforge/blueprints/finding-blueprint.md` →
   `docs/findings/finding-NN-<short-name>.md` (`NN` from `state.json.nextFinding`, incremented
   and written back immediately). Contents: description, root cause/rationale, exact files
   touched, COMPLETE code (test + implementation, honoring `state.json.mode` exactly like an
   atom), verification steps. Code blocks are COMPLETE — no `...`, no "similar to above", no
   TODOs, same rule as atoms.
6. **Related atom (optional)**: if this finding concerns existing atom work, add
   `Related Atom: atom-NN` to its header, and add a matching `finding-NN` line to that atom's
   own `## Related Findings` section (both directions, always).
7. Register in `state.json.findings`: `"finding-NN-<short-name>": { "status": "DRAFT",
   "file": "docs/findings/finding-NN-<short-name>.md" }` (plus `"relatedAtom": "atom-NN"` if
   applicable).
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
```

- [ ] **Step 2: Verify both paths and the escalation check are present**

Run: `grep -c "Path 1\|Path 2\|Escalation check\|Triage" atomforge/commands/create-plan.md`
Expected: `>= 4`.

- [ ] **Step 3: Commit**

```bash
git add atomforge/commands/create-plan.md
git commit -m "feat(atomforge): create-plan triages feature vs finding, asks Socratic questions"
```

---

### Task 3: `commands/define-stack.md` — TDD default-off

**Files:**
- Modify: `atomforge/commands/define-stack.md`

- [ ] **Step 1: Replace step 3 (Mode)**

Old:
```markdown
3. **Mode**: ask the user to choose exactly one — this choice is remembered for the whole project:
   - `tdd` — every atom is implemented test-first (RED → GREEN → REFACTOR, failure captured).
   - `normal` — implementation first, tests written in the same atom before it can validate.
```

New:
```markdown
3. **Mode**: defaults to `normal` — do NOT ask. `state.json.mode = "normal"` unless the user
   explicitly requested TDD in this same invocation (e.g. "define-stack tdd", "define-stack
   --tdd", "use TDD for this project"). When defaulting, state it plainly: "Mode: normal
   (default) — say `define-stack tdd` before this to opt into test-first." When TDD was
   requested, confirm: "Mode: tdd (test-first, watch it fail) — as requested."
   - `tdd` — every atom is implemented test-first (RED → GREEN → REFACTOR, failure captured).
   - `normal` — implementation first, tests written in the same atom before it can validate.
```

- [ ] **Step 2: Replace the Example**

Old:
```markdown
## Example

> **User:** define-stack
> **Agent:** "SRS §8 declares TypeScript + Postgres — confirm? Which backend framework?" →
> user: Express → "TDD or normal mode?" → user: TDD → writes `state.json`
> (stack/mode/testRunner) + `docs/decisions/ADR-0001-tech-stack.md` → "Remembered. Next:
> `create-plan`."
```

New:
```markdown
## Example

> **User:** define-stack
> **Agent:** "SRS §8 declares TypeScript + Postgres — confirm? Which backend framework?" →
> user: Express → "Mode: normal (default) — say `define-stack tdd` before this to opt into
> test-first." → writes `state.json` (stack/mode=normal/testRunner) +
> `docs/decisions/ADR-0001-tech-stack.md` → "Remembered. Next: `create-plan`."

> **User:** define-stack tdd
> **Agent:** "SRS §8 declares TypeScript + Postgres — confirm? Which backend framework?" →
> user: Express → "Mode: tdd (test-first, watch it fail) — as requested." → writes
> `state.json` (stack/mode=tdd/testRunner) + ADR-0001 → "Remembered. Next: `create-plan`."
```

- [ ] **Step 3: Verify**

Run: `grep -c "defaults to \`normal\`\|Mode: normal (default)" atomforge/commands/define-stack.md`
Expected: `>= 1`.

- [ ] **Step 4: Commit**

```bash
git add atomforge/commands/define-stack.md
git commit -m "feat(atomforge): define-stack defaults mode to normal, tdd is opt-in"
```

---

### Task 4: Rename review-output findings — `docs/atoms/findings/` → `docs/atoms/reviews/`

**Files:**
- Rename: `atomforge/templates/finding-blueprint.md` → `atomforge/templates/review-blueprint.md`
- Modify: `atomforge/commands/review.md`
- Modify: `atomforge/commands/validate.md`

**Interfaces:**
- This is the review-OUTPUT blueprint (findings from `review`/`validate`), distinct from the
  new bug/small-addition `finding-blueprint.md` created fresh in Task 5 — do this rename first
  so Task 5 doesn't overwrite it.

- [ ] **Step 1: Rename the blueprint file (content unchanged, only the path/name)**

```bash
git mv atomforge/templates/finding-blueprint.md atomforge/templates/review-blueprint.md
```

- [ ] **Step 2: Update the blueprint's own header/title reference**

Old (first line of `review-blueprint.md`):
```markdown
# Findings — atom-{{NN}}-{{short-name}}
```

New:
```markdown
# Review Findings — atom-{{NN}}-{{short-name}}
```

- [ ] **Step 3: Edit `commands/review.md` — path and blueprint name**

Old:
```markdown
3. Write findings to `docs/atoms/findings/atom-NN-<short-name>.md` (instantiate
   `.atomforge/blueprints/finding-blueprint.md`; append on re-runs, never overwrite):
```

New:
```markdown
3. Write findings to `docs/atoms/reviews/atom-NN-<short-name>.md` (instantiate
   `.atomforge/blueprints/review-blueprint.md`; append on re-runs, never overwrite):
```

- [ ] **Step 4: Edit `commands/review.md` — worked example path**

Old:
```markdown
> **User:** review atom-02
> **Agent:** deep-dives → writes `docs/atoms/findings/atom-02-db-schema-tasks.md`:
```

New:
```markdown
> **User:** review atom-02
> **Agent:** deep-dives → writes `docs/atoms/reviews/atom-02-db-schema-tasks.md`:
```

- [ ] **Step 5: Edit `commands/validate.md` — path reference**

Old:
```markdown
   - No `OPEN` HIGH findings in `docs/atoms/findings/atom-NN-*.md`.
```

New:
```markdown
   - No `OPEN` HIGH findings in `docs/atoms/reviews/atom-NN-*.md`.
```

- [ ] **Step 6: Edit `commands/validate.md` — failure-logging line**

Old:
```markdown
   - **Anything fails** → status stays `IMPLEMENTED`. Log each failure as a finding in the
     atom's findings file (severity per impact), report to the user, and ASK how to proceed
     (fix now via `implement`, or accept-with-reason). Never quietly patch code from this
     command — validation only observes.
```

New:
```markdown
   - **Anything fails** → status stays `IMPLEMENTED`. Log each failure as a finding in the
     atom's review-findings file (severity per impact), report to the user, and ASK how to
     proceed (fix now via `implement`, or accept-with-reason). Never quietly patch code from
     this command — validation only observes.
```

- [ ] **Step 7: Verify no stale references remain**

Run: `grep -rn "docs/atoms/findings\|blueprints/finding-blueprint" atomforge/commands/review.md atomforge/commands/validate.md`
Expected: no output (empty).

- [ ] **Step 8: Commit**

```bash
git add atomforge/templates/review-blueprint.md atomforge/commands/review.md atomforge/commands/validate.md
git status  # confirm the old finding-blueprint.md path shows as renamed, not deleted+untracked
git commit -m "refactor(atomforge): rename review-output findings docs/atoms/findings -> docs/atoms/reviews"
```

---

### Task 5: New `templates/finding-blueprint.md` (work item) + `atom-blueprint.md` backlink

**Files:**
- Create: `atomforge/templates/finding-blueprint.md` (fresh content — Task 4 already moved the
  old review-output version out of this path)
- Modify: `atomforge/templates/atom-blueprint.md`

- [ ] **Step 1: Write the new `templates/finding-blueprint.md`**

```markdown
# finding-{{NN}}-{{short-name}}

- Status: DRAFT | IMPLEMENTED | COMMITTED
- Kind: bug | small-addition
- Related Atom: atom-{{MM}} (or "none")
- Mode: tdd | normal (from state.json — do not choose per finding)
- Created: {{DATE}}

> RULES: A finding is one small, independently implementable and testable bug fix or addition —
> lighter-weight than an atom, no phase/create-atoms detour, no READY gate. Code blocks are
> COMPLETE — no `...`, no "similar to above", no TODOs. If it turns out to need multiple
> independently testable pieces, it should have been escalated to a phase during `create-plan`
> — flag it and stop rather than force it through.

## Description

1–3 sentences: what's broken or missing, and what exists once this is done.

## Root Cause / Rationale

For a bug: what actually causes it (file:line if known). For an addition: why this is needed.

## Files

| Path | Action |
|---|---|
| `exact/path/file.ts` | create / modify |
| `exact/path/file.test.ts` | create / modify |

## Tests ({{tdd: write & fail FIRST | normal: must exist before commit}})

```{{lang}}
// complete test code — runnable as-is
```

Expected first run ({{tdd mode}}): FAILS with `{{exact expected failure}}`

## Implementation

```{{lang}}
// complete implementation code — runnable as-is
```

Notes: only what a junior implementer would trip on (gotchas, ordering, imports).

## Verification

1. Run `{{testRunner}}` → full suite green.
2. {{observable check: command + expected output, endpoint + expected response, UI state}}

## Implementation Log

<!-- implement appends here: <date> — files touched — tests run — result — deviations -->
```

- [ ] **Step 2: Edit `templates/atom-blueprint.md` — add the backlink section**

Old (end of file):
```markdown
## Review Log

<!-- review-atom appends here: <date> — finding — action taken -->

## Implementation Log

<!-- implement/validate append here: <date> — files touched — tests run — result — deviations -->
```

New:
```markdown
## Review Log

<!-- review-atom appends here: <date> — finding — action taken -->

## Implementation Log

<!-- implement/validate append here: <date> — files touched — tests run — result — deviations -->

## Related Findings

<!-- create-plan appends here when a finding references this atom: finding-NN — <date> — one-line reason -->
```

- [ ] **Step 3: Verify**

Run: `grep -c '^## ' atomforge/templates/finding-blueprint.md` → expect `6`.
Run: `grep -c "Related Findings" atomforge/templates/atom-blueprint.md` → expect `1`.

- [ ] **Step 4: Commit**

```bash
git add atomforge/templates/finding-blueprint.md atomforge/templates/atom-blueprint.md
git commit -m "feat(atomforge): finding-blueprint for bugs/small additions, atom backlink section"
```

---

### Task 6: `commands/implement.md`, `commands/review-change.md`, `commands/commit.md` — accept findings

**Files:**
- Modify: `atomforge/commands/implement.md`
- Modify: `atomforge/commands/review-change.md`
- Modify: `atomforge/commands/commit.md`

- [ ] **Step 1: Edit `implement.md` header/gate**

Old:
```markdown
# Command: implement

Trigger: "implement atom-03", "implement", "write the code", "okay fix it" (after a review).
Gate: atom `Status: READY` — refuse otherwise and point to `review-atom`.
This is the ONLY command that writes production code.
```

New:
```markdown
# Command: implement

Trigger: "implement atom-03", "implement finding-04", "implement", "write the code", "okay fix
it" (after a review).
Gate: atom `Status: READY` — refuse otherwise and point to `review-atom`. OR finding
`Status: DRAFT` — findings have no READY gate; `create-plan`'s Socratic questioning already
vetted it. This is the ONLY command that writes production code.
```

- [ ] **Step 2: Edit `implement.md` step 6 (status transition) to generalize wording**

Old:
```markdown
6. Set atom status → `IMPLEMENTED` (doc + state.json). Do NOT commit — that is the `commit`
   command, after review and validation.
```

New:
```markdown
6. Set the unit's status → `IMPLEMENTED` (doc + `state.json.atoms[...]` or
   `state.json.findings[...]`). Do NOT commit — that is the `commit` command. For an atom,
   review/validate normally happen first; for a finding, they're optional (go straight to
   `commit` if the user is satisfied).
```

- [ ] **Step 3: Add a finding-specific example**

After the existing tdd-mode example, append:

```markdown
## Example (finding, normal mode)

> **User:** implement finding-04
> **Agent:** `finding-04-export-null-check.md` is `DRAFT` — implements the null check
> directly (normal mode: implementation first) → writes the listed test → `npm test` green →
> status `IMPLEMENTED`. "Not committed yet — `review`/`validate` optional here; next:
> `commit` when ready."
```

- [ ] **Step 4: Edit `review-change.md` gate line**

Old:
```markdown
Gate: atom status `VALIDATED` (recommended flow) — also runnable standalone anytime.
```

New:
```markdown
Gate: atom status `VALIDATED` (recommended flow), or finding status `IMPLEMENTED` — also
runnable standalone anytime.
```

- [ ] **Step 5: Edit `commit.md` gate line**

Old:
```markdown
Gate: atom `VALIDATED` + `review-change` verdict clean (if the user insists on committing
anyway, warn once, then obey — record the override in the atom's log).
```

New:
```markdown
Gate: atom `VALIDATED` + `review-change` verdict clean (recommended flow) — or finding
`IMPLEMENTED` (`review-change` optional for findings, but recommended for extra scrutiny). If
the user insists on committing an atom without a clean `review-change`, warn once, then obey —
record the override in the atom's log.
```

- [ ] **Step 6: Edit `commit.md` message format line**

Old:
```markdown
   - Format: `type(scope): subject [atom-NN]`
```

New:
```markdown
   - Format: `type(scope): subject [atom-NN]` or `type(scope): subject [finding-NN]`
```

- [ ] **Step 7: Edit `commit.md` step 4's "one atom = one commit" rule**

Old:
```markdown
   - Commit. One atom = one commit; never bundle atoms.
```

New:
```markdown
   - Commit. One atom or finding = one commit; never bundle units.
```

- [ ] **Step 8: Edit `commit.md` step 5**

Old:
```markdown
5. Set atom status `COMMITTED` (doc + state.json). Report the short hash.
```

New:
```markdown
5. Set the unit's status `COMMITTED` (doc + `state.json.atoms[...]` or
   `state.json.findings[...]`). Report the short hash.
```

- [ ] **Step 9: Verify all three files mention findings**

Run: `grep -l "finding-NN\|finding-04\|finding's" atomforge/commands/implement.md atomforge/commands/review-change.md atomforge/commands/commit.md`
Expected: all three file paths printed.

- [ ] **Step 10: Commit**

```bash
git add atomforge/commands/implement.md atomforge/commands/review-change.md atomforge/commands/commit.md
git commit -m "feat(atomforge): implement/review-change/commit accept finding-NN targets"
```

---

### Task 7: `commands/mark-ready.md`, `commands/status.md` — findings handling

**Files:**
- Modify: `atomforge/commands/mark-ready.md`
- Modify: `atomforge/commands/status.md`

- [ ] **Step 1: Edit `mark-ready.md` target list — explicitly exclude findings**

Old (as left by the prior plan's Task 7):
```markdown
1. Identify the target document:
   - `srs` → `docs/srs.md`
   - `design` → `docs/design/design-guide.md`
   - `prd-NN` → the matching file in `docs/prd/`
   - `db-schema` → `docs/db-schema.md`
   - `phase-NN` → the matching file in `docs/plans/`
   - `atom-NN` → the matching file in `docs/atoms/phase-*/`
   Guardrails files (`docs/guardrails/*.md`) are NEVER a valid target — they have no lock.
   If ambiguous, ask.
```

New:
```markdown
1. Identify the target document:
   - `srs` → `docs/srs.md`
   - `design` → `docs/design/design-guide.md`
   - `prd-NN` → the matching file in `docs/prd/`
   - `db-schema` → `docs/db-schema.md`
   - `phase-NN` → the matching file in `docs/plans/`
   - `atom-NN` → the matching file in `docs/atoms/phase-*/`
   Guardrails files (`docs/guardrails/*.md`) and findings (`docs/findings/finding-NN-*.md`)
   are NEVER a valid target — guardrails have no lock, findings have no READY gate at all
   (`DRAFT → IMPLEMENTED → COMMITTED` only). If ambiguous, ask.
```

- [ ] **Step 2: Edit `status.md` report list**

Old (as left by the prior plan's Task 9):
```markdown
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
   - Findings: any `OPEN` HIGH findings (these block validate/commit)
   - Last commits
```

New:
```markdown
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
   - Last commits
```

- [ ] **Step 3: Edit `status.md` worked example**

Old:
```markdown
> **User:** status
> **Agent:** "SRS READY · stack ts/express/postgres · mode tdd · phase-01 READY
> (atom-01 ✓ COMMITTED, atom-02 ✓ COMMITTED, atom-03 DRAFT) · phase-02 IN-PROGRESS ·
> no OPEN HIGH findings · last commit `a1b2c3d` · **next: `review-atom atom-03`**."
```

New:
```markdown
> **User:** status
> **Agent:** "SRS READY · stack ts/express/postgres · mode normal · phase-01 READY
> (atom-01 ✓ COMMITTED, atom-02 ✓ COMMITTED, atom-03 DRAFT) · phase-02 IN-PROGRESS ·
> no OPEN HIGH review findings · findings: finding-01 COMMITTED, finding-02 DRAFT · last
> commit `a1b2c3d` · **next: `review-atom atom-03`**."
```

- [ ] **Step 4: Verify**

Run: `grep -c "Findings (work items)\|docs/findings/" atomforge/commands/status.md`
Expected: `>= 1`.

- [ ] **Step 5: Commit**

```bash
git add atomforge/commands/mark-ready.md atomforge/commands/status.md
git commit -m "feat(atomforge): mark-ready excludes findings, status reports finding counts"
```

---

### Task 8: `core/master-instructions.md` — state model, pipeline, gate matrix, findings protocol

**Files:**
- Modify: `atomforge/core/master-instructions.md`

- [ ] **Step 1: Add `nextFinding`/`findings` to the §2 state.json example, rename `.findings`→`.reviews`**

Old (as left by the prior plan's Task 10):
```json
  "nextAtom": 6,
  "atoms": {
    "atom-01-user-model": { "phase": "phase-01", "status": "COMMITTED",
      "file": "docs/atoms/phase-01/atom-01-user-model.md" },
    "atom-05-login-api": { "phase": "phase-02", "status": "IMPLEMENTED",
      "file": "docs/atoms/phase-02/atom-05-login-api.md",
      "findings": "docs/atoms/findings/atom-05-login-api.md" }
  }
}
```

New:
```json
  "nextAtom": 6,
  "atoms": {
    "atom-01-user-model": { "phase": "phase-01", "status": "COMMITTED",
      "file": "docs/atoms/phase-01/atom-01-user-model.md" },
    "atom-05-login-api": { "phase": "phase-02", "status": "IMPLEMENTED",
      "file": "docs/atoms/phase-02/atom-05-login-api.md",
      "reviews": "docs/atoms/reviews/atom-05-login-api.md" }
  },
  "nextFinding": 4,
  "findings": {
    "finding-01-null-check-crash": { "status": "COMMITTED",
      "file": "docs/findings/finding-01-null-check-crash.md" },
    "finding-03-export-csv-button": { "status": "DRAFT",
      "file": "docs/findings/finding-03-export-csv-button.md", "relatedAtom": "atom-07" }
  }
}
```

- [ ] **Step 2: Update the status-vocabulary bullet list in §2**

Old:
```markdown
- Atom statuses ∈ `DRAFT | READY | IMPLEMENTED | VALIDATED | COMMITTED` (monotonic; only
  `review-atom` may demote READY → DRAFT on drift).
```

New:
```markdown
- Atom statuses ∈ `DRAFT | READY | IMPLEMENTED | VALIDATED | COMMITTED` (monotonic; only
  `review-atom` may demote READY → DRAFT on drift).
- Finding statuses ∈ `DRAFT | IMPLEMENTED | COMMITTED` (monotonic, no `READY` — findings never
  go through `create-atoms` or a lock step).
- `nextFinding` is the global finding counter — read, assign, increment, write. Numbers are
  never reused, even for deleted findings.
```

- [ ] **Step 3: Replace the §3 Pipeline diagram**

Old (as left by the prior plan's Task 10):
```markdown
```
setup (BOOTSTRAP.md)
  ├─ capture-design <export|zip|mocks|assets|text> ──► docs/design/design-guide.md
  │    (also routes to docs/prd/, docs/db-schema.md, docs/guardrails/ when present)
  │    (optional, any time; re-runnable) └─ mark-ready design ──► [READY]
  ├─ create-prd <initiative> ──► docs/prd/prd-NN-*.md [IN-PROGRESS]
  │    (optional, any time; re-runnable) └─ mark-ready prd-NN ──► [READY]
  └─ specify <source | prd-NN> ──► docs/srs.md [IN-PROGRESS]
       └─ brainstorm (×N rounds, human iterates freely)
            └─ mark-ready srs ──► [READY]
                 └─ define-stack ──► state: stack, mode(tdd|normal), testRunner + ADR-0001
                      └─ create-plan ──► docs/plans/phase-NN-*.md [IN-PROGRESS]
                           └─ mark-ready phase-NN ──► [READY]
                                └─ create-atoms phase-NN ──► docs/atoms/phase-NN/atom-MM-*.md [DRAFT]
                                     └─ per atom:
                                        review-atom ──► [READY]        (repeatable)
                                        implement   ──► [IMPLEMENTED]  (only code writer)
                                        review      ──► findings H/M/L (repeatable)
                                        validate    ──► [VALIDATED]
                                        review-change ──► diff verdict
                                        commit      ──► [COMMITTED]
```
```

New:
```markdown
```
setup (BOOTSTRAP.md)
  ├─ capture-design <export|zip|mocks|assets|text> ──► docs/design/design-guide.md
  │    (also routes to docs/prd/, docs/db-schema.md, docs/guardrails/ when present)
  │    (optional, any time; re-runnable) └─ mark-ready design ──► [READY]
  ├─ create-prd <initiative> ──► docs/prd/prd-NN-*.md [IN-PROGRESS]
  │    (optional, any time; re-runnable) └─ mark-ready prd-NN ──► [READY]
  └─ initial-setup <source | prd-NN> (×N rounds, human iterates freely) ──► docs/srs.md
       └─ mark-ready srs ──► [READY]
            └─ define-stack ──► state: stack, mode(normal default | tdd opt-in), testRunner
                 └─ create-plan (usable anytime — also for new features/bugs mid-project)
                      ├─ Path 1 — feature ──► docs/plans/phase-NN-*.md [IN-PROGRESS]
                      │    └─ mark-ready phase-NN ──► [READY]
                      │         └─ create-atoms phase-NN ──► docs/atoms/phase-NN/atom-MM-*.md [DRAFT]
                      │              └─ per atom:
                      │                 review-atom ──► [READY]        (repeatable)
                      │                 implement   ──► [IMPLEMENTED]  (only code writer)
                      │                 review      ──► docs/atoms/reviews/ H/M/L (repeatable)
                      │                 validate    ──► [VALIDATED]
                      │                 review-change ──► diff verdict
                      │                 commit      ──► [COMMITTED]
                      └─ Path 2 — bug/small addition ──► docs/findings/finding-NN-*.md [DRAFT]
                           └─ implement ──► [IMPLEMENTED] (review/validate/review-change optional)
                                └─ commit ──► [COMMITTED]
```
```

- [ ] **Step 4: Replace the §4 Gate Matrix table**

Old:
```markdown
| Command | Requires |
|---|---|
| specify | setup complete |
| create-prd | setup complete (independent of the SRS) |
| capture-design | setup complete (independent of the SRS) |
| brainstorm | `docs/srs.md` exists |
| define-stack | SRS READY |
| create-plan | SRS READY + stack + mode set |
| create-atoms X | plan X READY |
| review-atom | atom exists |
| implement | atom READY (fix-cycles: user-approved findings) |
| review / validate | atom IMPLEMENTED |
| review-change | atom VALIDATED (advisory — runnable anytime) |
| commit | VALIDATED + clean review-change; no OPEN HIGH findings |
```

New:
```markdown
| Command | Requires |
|---|---|
| initial-setup | setup complete |
| create-prd | setup complete (independent of the SRS) |
| capture-design | setup complete (independent of the SRS) |
| define-stack | SRS READY |
| create-plan | SRS READY + stack + mode set (both Path 1 and Path 2) |
| create-atoms X | plan X READY (Path 1 only — findings never reach create-atoms) |
| review-atom | atom exists |
| implement | atom READY, OR finding DRAFT (fix-cycles: user-approved review findings) |
| review / validate | atom IMPLEMENTED (optional/advisory when run on a finding IMPLEMENTED) |
| review-change | atom VALIDATED, or finding IMPLEMENTED (advisory — runnable anytime) |
| commit | atom VALIDATED + clean review-change; or finding IMPLEMENTED; no OPEN HIGH review findings |
```

- [ ] **Step 5: Rename §5 and add §5b**

Old:
```markdown
## 5. Findings Protocol (shared by review / validate)

- File: `docs/atoms/findings/atom-NN-<short-name>.md` (finding-blueprint). Append-only runs.
- Severity: HIGH (blocks validate+commit while OPEN) / MEDIUM / LOW.
- Status flow: `OPEN` → user approves → `APPROVED` → fixed via `implement` → `FIXED`;
  or user declines → `WONT-FIX <reason>`.
- Findings are proposals. No command except `implement` changes production code, and
  `implement` only fixes APPROVED findings.
```

New:
```markdown
## 5. Review Findings Protocol (shared by review / validate)

- File: `docs/atoms/reviews/atom-NN-<short-name>.md` (review-blueprint). Append-only runs.
- Severity: HIGH (blocks validate+commit while OPEN) / MEDIUM / LOW.
- Status flow: `OPEN` → user approves → `APPROVED` → fixed via `implement` → `FIXED`;
  or user declines → `WONT-FIX <reason>`.
- Review findings are proposals. No command except `implement` changes production code, and
  `implement` only fixes APPROVED findings.

## 5b. Findings (Work Items) Protocol — bugs & small additions

- File: `docs/findings/finding-NN-<short-name>.md` (finding-blueprint). One file = one
  independently implementable/testable bug fix or small addition, created by `create-plan`.
- Status flow: `DRAFT → IMPLEMENTED → COMMITTED` — monotonic, no `READY` gate. `implement` may
  act on a `DRAFT` finding directly.
- `review` / `validate` / `review-change` remain available on a finding for extra scrutiny,
  never required before `commit`.
- **Atom cross-reference**: a finding concerning existing atom work records
  `Related Atom: atom-NN` in its own header; that atom's `## Related Findings` section gets a
  matching `finding-NN` backlink. Always both directions.
- `state.json.nextFinding` is the global finding counter — read, assign, increment, write.
  Numbers are never reused, even for deleted findings.
```

- [ ] **Step 6: Verify**

Run: `grep -c "nextFinding\|Path 1\|Path 2\|5b\." atomforge/core/master-instructions.md`
Expected: `>= 5`.

- [ ] **Step 7: Commit**

```bash
git add atomforge/core/master-instructions.md
git commit -m "feat(atomforge): master-instructions cover initial-setup, create-plan paths, findings"
```

---

### Task 9: `core/claude-template.md` — router update

**Files:**
- Modify: `atomforge/core/claude-template.md`

- [ ] **Step 1: Replace the Commands table rows for specify/brainstorm/review/implement/commit**

Old (as left by the prior plan's Task 11):
```markdown
| `specify <source \| prd-NN>` | Build `docs/srs.md` from requirement.md / any input / a READY PRD | setup done |
| `create-prd <initiative>` | Product framing per initiative → `docs/prd/prd-NN-*.md` (usable anytime) | setup done |
| `capture-design <path\|zip\|files\|text>` | Design export/mocks/assets/notes → `docs/design/` guide + assets (also routes to PRD/db-schema/guardrails) | setup done |
| `brainstorm` | Iterate on the SRS, any number of rounds | SRS exists |
| `mark-ready <srs\|design\|phase-NN\|atom-NN>` | Human locks a document | checks pass |
| `define-stack` | Tech stack + tdd/normal mode + test runner → remembered | SRS READY |
| `create-plan` | Phase-wise plans → `docs/plans/` (usable anytime) | SRS READY + stack |
| `create-atoms <phase-NN>` | Atom docs with full code → `docs/atoms/phase-NN/` (usable anytime) | phase READY |
| `review-atom <atom-NN>` | Refresh atom vs codebase, log findings, certify READY | atom exists |
| `implement <atom-NN>` | Write the code (the ONLY code-writing command) | atom READY |
| `review <atom-NN>` | Deep-dive review → findings (HIGH/MEDIUM/LOW) in `docs/atoms/findings/` | IMPLEMENTED |
| `validate <atom-NN>` | Verify implementation is complete and proper | IMPLEMENTED |
| `review-change` | Git diff inspection + final check | VALIDATED |
| `commit` | Conventional commit (feat/fix/…), one atom = one commit | clean review-change |
| `status` | Where are we, what's next (also run silently at session start) | — |
```

New:
```markdown
| `initial-setup <source \| prd-NN>` | Build/iterate `docs/srs.md` — Socratic questions first, unlimited rounds | setup done |
| `create-prd <initiative>` | Product framing per initiative → `docs/prd/prd-NN-*.md` (usable anytime) | setup done |
| `capture-design <path\|zip\|files\|text>` | Design export/mocks/assets/notes → `docs/design/` guide + assets (also routes to PRD/db-schema/guardrails) | setup done |
| `mark-ready <srs\|design\|prd-NN\|db-schema\|phase-NN\|atom-NN>` | Human locks a document (never findings/guardrails — no lock) | checks pass |
| `define-stack` | Tech stack + mode (normal default, tdd opt-in) + test runner → remembered | SRS READY |
| `create-plan` | Triages feature (→ phase plan) vs. bug/small addition (→ `docs/findings/`), usable anytime | SRS READY + stack |
| `create-atoms <phase-NN>` | Atom docs with full code → `docs/atoms/phase-NN/` (usable anytime; features only) | phase READY |
| `review-atom <atom-NN>` | Refresh atom vs codebase, log findings, certify READY | atom exists |
| `implement <atom-NN \| finding-NN>` | Write the code (the ONLY code-writing command) | atom READY, or finding DRAFT |
| `review <atom-NN \| finding-NN>` | Deep-dive review → findings (HIGH/MEDIUM/LOW) in `docs/atoms/reviews/`; optional on findings | IMPLEMENTED |
| `validate <atom-NN>` | Verify implementation is complete and proper | atom IMPLEMENTED |
| `review-change` | Git diff inspection + final check | atom VALIDATED, or finding IMPLEMENTED |
| `commit` | Conventional commit (feat/fix/…), one atom or finding = one commit | clean review-change (atoms), or finding IMPLEMENTED |
| `status` | Where are we, what's next (also run silently at session start) | — |
```

- [ ] **Step 2: Update the lifecycle/notes lines below the table**

Old:
```markdown
Atom lifecycle: `DRAFT → READY → IMPLEMENTED → VALIDATED → COMMITTED`.
Atom numbering is global and sequential (`state.json.nextAtom`), stored per phase folder.
OPEN HIGH findings block `validate` and `commit`.
```

New:
```markdown
Atom lifecycle: `DRAFT → READY → IMPLEMENTED → VALIDATED → COMMITTED`.
Finding lifecycle: `DRAFT → IMPLEMENTED → COMMITTED` (no READY gate).
Atom numbering is global and sequential (`state.json.nextAtom`), stored per phase folder.
Finding numbering is global and sequential (`state.json.nextFinding`), stored in `docs/findings/`.
OPEN HIGH review findings (`docs/atoms/reviews/`) block `validate` and `commit`.
```

- [ ] **Step 3: Update the "Where Everything Lives" table**

Old (as left by the prior plan's Task 11):
```markdown
| `docs/plans/phase-NN-*.md` | Phase plans |
| `docs/atoms/phase-NN/` | Atom documents (full code) |
| `docs/atoms/findings/` | Review/validation findings per atom |
| `docs/logs/` | Free-form logs (analysis, sessions) |
```

New:
```markdown
| `docs/plans/phase-NN-*.md` | Phase plans |
| `docs/atoms/phase-NN/` | Atom documents (full code) |
| `docs/atoms/reviews/` | Review/validation findings per atom |
| `docs/findings/` | Bugs & small additions (finding-NN-*.md) — lighter than atoms, no phase/create-atoms detour |
| `docs/logs/` | Free-form logs (analysis, sessions) |
```

- [ ] **Step 4: Update rule 1 in "Non-Negotiable Rules" to mention the finding path**

Old:
```markdown
1. **NO production code** except through `implement`, and `implement` refuses any atom that is
   not `READY`. The chain to get there: SRS READY → stack+mode defined → phase plan READY →
   atom READY. No exceptions, including "trivial" changes.
```

New:
```markdown
1. **NO production code** except through `implement`. For atoms it refuses any atom that is
   not `READY` — the chain: SRS READY → stack+mode defined → phase plan READY → atom READY.
   For bugs/small additions, `create-plan` can produce a `docs/findings/finding-NN-*.md`
   directly (no phase/atom detour), and `implement` may act on it while still `DRAFT` — that is
   the one intentional shortcut, not a loophole for "trivial" atom-scale work.
```

- [ ] **Step 5: Verify**

Run: `grep -c "initial-setup\|finding-NN\|docs/findings/\|docs/atoms/reviews/" atomforge/core/claude-template.md`
Expected: `>= 6`.

- [ ] **Step 6: Commit**

```bash
git add atomforge/core/claude-template.md
git commit -m "feat(atomforge): claude-template router covers initial-setup and findings"
```

---

### Task 10: Bootstrap — AI-harness question, findings/reviews migration, obsolete-command cleanup

**Files:**
- Modify: `atomforge/BOOTSTRAP.md`
- Modify: `atomforge/bootstrap.sh`
- Modify: `atomforge/bootstrap.ps1`

- [ ] **Step 1: Edit `BOOTSTRAP.md` §1 — add the AI-harness question**

Old:
```markdown
## 1. Ask the user (before touching any file)

1. **Skills** — list every file under `FRAMEWORK/skills/*/` by basename (e.g. git, github,
   react, nextjs, typescript, java, spring, laravel, mysql, postgres) and ask which to install.
   Multi-select. "None" is valid; skills can be added later by re-running setup.
2. That is the ONLY setup question. Tech stack and TDD/normal mode are decided later by the
   `define-stack` command — do NOT ask for them now.
```

New:
```markdown
## 1. Ask the user (before touching any file)

1. **Skills** — list every file under `FRAMEWORK/skills/*/` by basename (e.g. git, github,
   react, nextjs, typescript, java, spring, laravel, mysql, postgres) and ask which to install.
   Multi-select. "None" is valid; skills can be added later by re-running setup.
2. **AI agent/harness** — ask which AI agent/harness the user is using (Claude Code, or
   other). If Claude Code: also install `commands/*.md` into `TARGET/.claude/commands/`
   (step 3) so `/initial-setup`, `/create-plan`, etc. become real Claude Code slash commands.
   Other harnesses: skip that copy (they have no equivalent mechanism).
3. These are the ONLY two setup questions. Tech stack and TDD/normal mode are decided later by
   the `define-stack` command — do NOT ask for them now.
```

- [ ] **Step 2: Edit `BOOTSTRAP.md` §2 target structure — add `docs/findings/`, rename `docs/atoms/findings/`**

Old (as left by the prior plan's Task 12):
```markdown
Create these directories in `TARGET` (skip any that exist):

```
TARGET/
├── .atomforge/
│   ├── blueprints/
│   ├── commands/
│   └── skills/
├── .claude/
│   └── agents/          (Claude Code harness only)
└── docs/
    ├── decisions/
    ├── design/
    │   └── assets/
    ├── prd/
    ├── guardrails/
    ├── plans/
    ├── atoms/
    │   └── findings/
    └── logs/
```
```

New:
```markdown
Create these directories in `TARGET` (skip any that exist):

```
TARGET/
├── .atomforge/
│   ├── blueprints/
│   ├── commands/
│   └── skills/
├── .claude/
│   ├── agents/          (Claude Code harness only)
│   └── commands/         (Claude Code harness only — see step 3)
└── docs/
    ├── decisions/
    ├── design/
    │   └── assets/
    ├── prd/
    ├── guardrails/
    ├── plans/
    ├── atoms/
    │   └── reviews/
    ├── findings/
    └── logs/
```

**Upgrading an existing target**: if `docs/atoms/findings/` exists and `docs/atoms/reviews/`
does not, RENAME (move, don't copy) `docs/atoms/findings/` → `docs/atoms/reviews/` — this
folder holds real historical review content, never regenerate it. If `.atomforge/state.json`
exists, update every `atoms[...].findings` key to `atoms[...].reviews` (path substring
`docs/atoms/findings/` → `docs/atoms/reviews/`), backing up `state.json` first. If BOTH
directories already exist, stop and tell the user to reconcile manually — never merge or
delete silently.
```

- [ ] **Step 3: Edit `BOOTSTRAP.md` §3 copy table — add the conditional `.claude/commands/` row**

Old:
```markdown
| `commands/*.md` (all) | `.atomforge/commands/` |
| `skills/<each selected>.md` | `.atomforge/skills/` |
```

New:
```markdown
| `commands/*.md` (all) | `.atomforge/commands/`, AND `.claude/commands/` if the harness is Claude Code |
| `skills/<each selected>.md` | `.atomforge/skills/` |
```

Add this note directly below the table:

```markdown
**Obsolete-command cleanup (upgrade path)**: `specify.md` and `brainstorm.md` are superseded
by `initial-setup.md` as of this version. If `TARGET/.atomforge/commands/specify.md` or
`brainstorm.md` exist, back each up (`.bak.<timestamp>`) and delete it — never leave a stale
command file that no longer has a matching framework source.
```

- [ ] **Step 4: Edit `BOOTSTRAP.md` §4 state.json initial content**

Old (as left by the prior plan's Task 12):
```json
{
  "framework": "atomforge",
  "version": "1.0.0",
  "setupDate": "<today YYYY-MM-DD>",
  "mode": null,
  "stack": [],
  "testRunner": null,
  "srs": { "file": "docs/srs.md", "status": "NONE" },
  "design": { "file": "docs/design/design-guide.md", "status": "NONE", "sources": [] },
  "nextPrd": 1,
  "prds": {},
  "dbSchema": { "file": "docs/db-schema.md", "status": "NONE" },
  "guardrails": { "folder": "docs/guardrails/", "files": [] },
  "plans": {},
  "nextAtom": 1,
  "atoms": {}
}
```

New:
```json
{
  "framework": "atomforge",
  "version": "1.0.0",
  "setupDate": "<today YYYY-MM-DD>",
  "mode": null,
  "stack": [],
  "testRunner": null,
  "srs": { "file": "docs/srs.md", "status": "NONE" },
  "design": { "file": "docs/design/design-guide.md", "status": "NONE", "sources": [] },
  "nextPrd": 1,
  "prds": {},
  "dbSchema": { "file": "docs/db-schema.md", "status": "NONE" },
  "guardrails": { "folder": "docs/guardrails/", "files": [] },
  "plans": {},
  "nextAtom": 1,
  "atoms": {},
  "nextFinding": 1,
  "findings": {}
}
```

- [ ] **Step 5: Edit `BOOTSTRAP.md` §8 verify checklist**

Old:
```markdown
- [ ] `.atomforge/state.json` exists and parses as JSON
- [ ] `.atomforge/commands/` contains 15 files
- [ ] `.atomforge/blueprints/` contains 9 files
- [ ] `.claude/agents/design-capture.md` exists (Claude Code harness)
- [ ] `CLAUDE.md` contains exactly one `ATOMFORGE:BEGIN` marker
- [ ] `docs/plans/`, `docs/atoms/findings/`, `docs/decisions/`, `docs/design/assets/`,
      `docs/prd/`, `docs/guardrails/`, `docs/logs/` exist
- [ ] No pre-existing user file was overwritten without a `.bak.<timestamp>` copy
```

New:
```markdown
- [ ] `.atomforge/state.json` exists and parses as JSON
- [ ] `.atomforge/commands/` contains 14 files
- [ ] `.atomforge/blueprints/` contains 10 files
- [ ] `.claude/agents/design-capture.md` exists (Claude Code harness)
- [ ] `.claude/commands/` contains 14 files (Claude Code harness only; absent for other harnesses)
- [ ] `CLAUDE.md` contains exactly one `ATOMFORGE:BEGIN` marker
- [ ] `docs/plans/`, `docs/atoms/reviews/`, `docs/findings/`, `docs/decisions/`,
      `docs/design/assets/`, `docs/prd/`, `docs/guardrails/`, `docs/logs/` exist
- [ ] `docs/atoms/findings/` does NOT exist alongside `docs/atoms/reviews/` (migrated, not
      duplicated) — unless the upgrade path explicitly warned about a manual-reconcile case
- [ ] `.atomforge/commands/specify.md` and `brainstorm.md` do NOT exist (superseded, removed
      with backup on upgrade)
- [ ] No pre-existing user file was overwritten without a `.bak.<timestamp>` copy
```

- [ ] **Step 6: Edit `BOOTSTRAP.md` §9 reported workflow**

Old (as left by the prior plan's Task 12):
```markdown
```
1. specify <requirement.md | your description | prd-NN> → drafts docs/srs.md
   create-prd <initiative>                             → docs/prd/ (optional, any time)
   capture-design <export|zip|mocks|assets|text>        → design guide + assets in docs/design/
                                                          (also routes to prd/db-schema/guardrails)
                                                          (optional, any time) → mark-ready design
2. brainstorm                                    → iterate on the SRS (repeat freely)
   mark-ready srs                                → lock the SRS
3. define-stack                                  → tech stack + TDD/normal mode
4. create-plan                                   → phase plans in docs/plans/  → mark-ready
5. create-atoms <phase>                          → atom docs in docs/atoms/phase-NN/
   per atom: review-atom → implement → review → validate → review-change → commit
```
```

New:
```markdown
```
1. initial-setup <requirement.md | description | prd-NN> → drafts/iterates docs/srs.md
   create-prd <initiative>                              → docs/prd/ (optional, any time)
   capture-design <export|zip|mocks|assets|text>         → design guide + assets in docs/design/
                                                          (also routes to prd/db-schema/guardrails)
                                                          (optional, any time) → mark-ready design
   mark-ready srs                                → lock the SRS
2. define-stack                                  → tech stack + mode (normal default, tdd opt-in)
3. create-plan                                   → triages feature (phase plan) vs. bug/small
                                                    addition (docs/findings/); usable anytime
   Feature path:  mark-ready phase-NN → create-atoms <phase> → per atom: review-atom →
                  implement → review → validate → review-change → commit
   Finding path:  implement finding-NN → (optional review/validate/review-change) → commit
```
```

- [ ] **Step 7: Edit `bootstrap.sh` — add `--harness`, migration block, obsolete-command cleanup, dir/count changes**

```bash
# 1. usage comment (top of file) — add --harness to the documented flags
# old: #   bootstrap.sh [TARGET_DIR] [--skills git,react,mysql] [--list-skills]
#      #                [--dry-run] [--force] [--help]
# new:
#   bootstrap.sh [TARGET_DIR] [--skills git,react,mysql] [--harness claude] [--list-skills]
#                [--dry-run] [--force] [--help]
```

```bash
# 2. arg parsing — add HARNESS var + --harness flag (insert alongside SKILLS_ARG)
# old:
#   TARGET=""
#   SKILLS_ARG=""
#   DRY_RUN=0
#   FORCE=0
#
#   while [ $# -gt 0 ]; do
#     case "$1" in
#       --target)      TARGET="${2:?--target needs a value}"; shift 2 ;;
#       --skills)      SKILLS_ARG="${2:?--skills needs a value}"; shift 2 ;;
# new:
TARGET=""
SKILLS_ARG=""
HARNESS=""
DRY_RUN=0
FORCE=0

while [ $# -gt 0 ]; do
  case "$1" in
    --target)      TARGET="${2:?--target needs a value}"; shift 2 ;;
    --skills)      SKILLS_ARG="${2:?--skills needs a value}"; shift 2 ;;
    --harness)     HARNESS="${2:?--harness needs a value}"; shift 2 ;;
```

```bash
# 3. BLUEPRINTS list — rename finding -> review, add the new finding entry back (work items)
# old: BLUEPRINTS="srs adr plan atom finding design-guide prd db-schema guardrails"
# new:
BLUEPRINTS="srs adr plan atom review design-guide prd db-schema guardrails finding"
```

```bash
# 4. dry-run summary — mention .claude/commands + migration
# old:
#   log "  create .atomforge/{blueprints,commands,skills} + .claude/agents + docs/{decisions,design/assets,prd,guardrails,plans,atoms/findings,logs}"
#   log "  copy 9 blueprints + 15 commands + master-instructions.md + design-capture agent (v$VERSION)"
# new:
  log "  create .atomforge/{blueprints,commands,skills} + .claude/agents + docs/{decisions,design/assets,prd,guardrails,plans,atoms/reviews,findings,logs}"
  log "  copy 10 blueprints + 14 commands + master-instructions.md + design-capture agent (v$VERSION)"
  [ "$HARNESS" = "claude" ] && log "  also copy 14 commands into .claude/commands/ (Claude Code harness)"
```

```bash
# 5. insert the migration + obsolete-command-cleanup block RIGHT AFTER "AIA=" is set,
#    BEFORE the scaffold mkdir -p (so the reviews dir isn't pre-created empty by mkdir first)
# old:
#   AIA="$TARGET/.atomforge"
#   mkdir -p "$AIA/blueprints" "$AIA/commands" "$AIA/skills" \
#            "$TARGET/.claude/agents" \
#            "$TARGET/docs/decisions" "$TARGET/docs/design/assets" "$TARGET/docs/prd" \
#            "$TARGET/docs/guardrails" "$TARGET/docs/plans" \
#            "$TARGET/docs/atoms/findings" "$TARGET/docs/logs"
# new:
AIA="$TARGET/.atomforge"

# ---- v1.3.0 migration: docs/atoms/findings -> docs/atoms/reviews (rename, preserve history)
if [ -d "$TARGET/docs/atoms/findings" ] && [ ! -d "$TARGET/docs/atoms/reviews" ]; then
  mv "$TARGET/docs/atoms/findings" "$TARGET/docs/atoms/reviews"
  log "renamed docs/atoms/findings/ -> docs/atoms/reviews/ (v1.3.0)"
  if [ -f "$AIA/state.json" ]; then
    cp "$AIA/state.json" "$AIA/state.json.bak.$TS"
    sed -i.bak2 's#"findings": "docs/atoms/findings/#"reviews": "docs/atoms/reviews/#g' "$AIA/state.json"
    rm -f "$AIA/state.json.bak2"
    log "updated state.json atom entries: .findings -> .reviews (backup: state.json.bak.$TS)"
  fi
elif [ -d "$TARGET/docs/atoms/findings" ]; then
  warn "both docs/atoms/findings/ and docs/atoms/reviews/ exist — reconcile manually, not touching either"
fi

# ---- v1.3.0 migration: remove obsolete commands superseded by initial-setup.md
for obsolete in specify brainstorm; do
  if [ -f "$AIA/commands/$obsolete.md" ]; then
    cp "$AIA/commands/$obsolete.md" "$AIA/commands/$obsolete.md.bak.$TS"
    rm -f "$AIA/commands/$obsolete.md"
    log "removed obsolete command $obsolete.md (superseded by initial-setup.md; backup kept)"
  fi
done

mkdir -p "$AIA/blueprints" "$AIA/commands" "$AIA/skills" \
         "$TARGET/.claude/agents" \
         "$TARGET/docs/decisions" "$TARGET/docs/design/assets" "$TARGET/docs/prd" \
         "$TARGET/docs/guardrails" "$TARGET/docs/plans" \
         "$TARGET/docs/atoms/reviews" "$TARGET/docs/findings" "$TARGET/docs/logs"
[ "$HARNESS" = "claude" ] && mkdir -p "$TARGET/.claude/commands"
```

```bash
# 6. after the existing command-copy loop, add the conditional .claude/commands/ copy
# old (existing loop, unchanged):
#   while IFS= read -r c; do
#     copy_managed "$c" "$AIA/commands/$(basename "$c")"
#   done < <(find "$FRAMEWORK_ROOT/commands" -name '*.md' | sort)
# new: append immediately after that loop
if [ "$HARNESS" = "claude" ]; then
  while IFS= read -r c; do
    copy_managed "$c" "$TARGET/.claude/commands/$(basename "$c")"
  done < <(find "$FRAMEWORK_ROOT/commands" -name '*.md' | sort)
fi
```

```bash
# 7. workflow summary line
# old: log "  workflow: specify/create-prd -> brainstorm -> mark-ready srs -> define-stack -> create-plan"
# new:
log "  workflow: initial-setup/create-prd -> mark-ready srs -> define-stack -> create-plan (feature|finding)"
```

- [ ] **Step 8: Edit `bootstrap.ps1` — mirror the same changes**

```powershell
# 1. param block — add -Harness
# old:
#   param(
#     [Parameter(Position = 0)] [string] $Target = (Get-Location).Path,
#     [string[]] $Skills = @(),
#     [switch] $ListSkills,
#     [switch] $DryRun,
#     [switch] $Force
#   )
# new:
param(
  [Parameter(Position = 0)] [string] $Target = (Get-Location).Path,
  [string[]] $Skills = @(),
  [string] $Harness = '',
  [switch] $ListSkills,
  [switch] $DryRun,
  [switch] $Force
)
```

```powershell
# 2. $Blueprints array — rename finding -> review, add finding back (work items)
# old: $Blueprints = @('srs', 'adr', 'plan', 'atom', 'finding', 'design-guide', 'prd', 'db-schema', 'guardrails')
# new:
$Blueprints = @('srs', 'adr', 'plan', 'atom', 'review', 'design-guide', 'prd', 'db-schema', 'guardrails', 'finding')
```

```powershell
# 3. dry-run summary
# old:
#   Log '  create .atomforge\{blueprints,commands,skills} + .claude\agents + docs\{decisions,design\assets,prd,guardrails,plans,atoms\findings,logs}'
#   Log "  copy $($Blueprints.Count) blueprints + $($CommandFiles.Count) commands + master-instructions.md + design-capture agent (v$Version)"
# new:
  Log '  create .atomforge\{blueprints,commands,skills} + .claude\agents + docs\{decisions,design\assets,prd,guardrails,plans,atoms\reviews,findings,logs}'
  Log "  copy $($Blueprints.Count) blueprints + $($CommandFiles.Count) commands + master-instructions.md + design-capture agent (v$Version)"
  if ($Harness -eq 'claude') { Log "  also copy $($CommandFiles.Count) commands into .claude\commands\ (Claude Code harness)" }
```

```powershell
# 4. migration + obsolete-command cleanup, inserted right after "$Aia = Join-Path $Target '.atomforge'"
#    and BEFORE the scaffold directory loop
# old:
#   $Aia = Join-Path $Target '.atomforge'
#   foreach ($d in @("$Aia\blueprints", "$Aia\commands", "$Aia\skills",
#                    "$Target\.claude\agents",
#                    "$Target\docs\decisions", "$Target\docs\design\assets",
#                    "$Target\docs\prd", "$Target\docs\guardrails", "$Target\docs\plans",
#                    "$Target\docs\atoms\findings", "$Target\docs\logs")) {
#     New-Item -ItemType Directory -Path $d -Force | Out-Null
#   }
# new:
$Aia = Join-Path $Target '.atomforge'

$OldReviews = Join-Path $Target 'docs\atoms\findings'
$NewReviews = Join-Path $Target 'docs\atoms\reviews'
if ((Test-Path $OldReviews) -and -not (Test-Path $NewReviews)) {
  Move-Item $OldReviews $NewReviews
  Log 'renamed docs\atoms\findings\ -> docs\atoms\reviews\ (v1.3.0)'
  $StatePathPre = Join-Path $Aia 'state.json'
  if (Test-Path $StatePathPre) {
    Copy-Item $StatePathPre "$StatePathPre.bak.$Ts"
    (Get-Content $StatePathPre -Raw) `
      -replace '"findings": "docs/atoms/findings/', '"reviews": "docs/atoms/reviews/' |
      Set-Content $StatePathPre -Encoding UTF8
    Log "updated state.json atom entries: .findings -> .reviews (backup: state.json.bak.$Ts)"
  }
} elseif (Test-Path $OldReviews) {
  Warn 'both docs\atoms\findings\ and docs\atoms\reviews\ exist — reconcile manually'
}

foreach ($obsolete in @('specify', 'brainstorm')) {
  $obsoletePath = Join-Path "$Aia\commands" "$obsolete.md"
  if (Test-Path $obsoletePath) {
    Copy-Item $obsoletePath "$obsoletePath.bak.$Ts"
    Remove-Item $obsoletePath
    Log "removed obsolete command $obsolete.md (superseded by initial-setup.md; backup kept)"
  }
}

foreach ($d in @("$Aia\blueprints", "$Aia\commands", "$Aia\skills",
                 "$Target\.claude\agents",
                 "$Target\docs\decisions", "$Target\docs\design\assets",
                 "$Target\docs\prd", "$Target\docs\guardrails", "$Target\docs\plans",
                 "$Target\docs\atoms\reviews", "$Target\docs\findings", "$Target\docs\logs")) {
  New-Item -ItemType Directory -Path $d -Force | Out-Null
}
if ($Harness -eq 'claude') { New-Item -ItemType Directory -Path "$Target\.claude\commands" -Force | Out-Null }
```

```powershell
# 5. after the existing command-copy loop, add the conditional .claude\commands\ copy
# old (existing, unchanged):
#   foreach ($c in $CommandFiles) { Copy-Managed $c.FullName (Join-Path "$Aia\commands" $c.Name) }
# new: append immediately after
if ($Harness -eq 'claude') {
  foreach ($c in $CommandFiles) { Copy-Managed $c.FullName (Join-Path "$Target\.claude\commands" $c.Name) }
}
```

```powershell
# 6. workflow summary line
# old: Log '  workflow: specify/create-prd -> brainstorm -> mark-ready srs -> define-stack -> create-plan'
# new:
Log '  workflow: initial-setup/create-prd -> mark-ready srs -> define-stack -> create-plan (feature|finding)'
```

- [ ] **Step 9: Verify script syntax**

Run: `bash -n atomforge/bootstrap.sh`
Expected: no output, exit code 0.

- [ ] **Step 10: Idempotency + migration smoke test**

```bash
rm -rf /tmp/atomforge-smoke-test-2 && mkdir -p /tmp/atomforge-smoke-test-2/docs/atoms/findings
echo '{}' > /tmp/atomforge-smoke-test-2/docs/atoms/findings/atom-01-sample.md
bash atomforge/bootstrap.sh /tmp/atomforge-smoke-test-2 --skills git --harness claude
test -d /tmp/atomforge-smoke-test-2/docs/atoms/reviews && echo OK
test -f /tmp/atomforge-smoke-test-2/docs/atoms/reviews/atom-01-sample.md && echo OK
test ! -d /tmp/atomforge-smoke-test-2/docs/atoms/findings && echo OK
test -d /tmp/atomforge-smoke-test-2/docs/findings && echo OK
test -f /tmp/atomforge-smoke-test-2/.claude/commands/initial-setup.md && echo OK
test ! -f /tmp/atomforge-smoke-test-2/.atomforge/commands/specify.md && echo OK
jq -e '.nextFinding == 1' /tmp/atomforge-smoke-test-2/.atomforge/state.json && echo OK
bash atomforge/bootstrap.sh /tmp/atomforge-smoke-test-2 --skills git --harness claude  # re-run: idempotent
rm -rf /tmp/atomforge-smoke-test-2
```

Expected: seven `OK` lines; second run completes cleanly without re-triggering the migration
(since `docs/atoms/findings/` no longer exists on the second pass).

- [ ] **Step 11: Commit**

```bash
git add atomforge/BOOTSTRAP.md atomforge/bootstrap.sh atomforge/bootstrap.ps1
git commit -m "feat(atomforge): bootstrap adds AI-harness question, migrates findings->reviews, retires specify/brainstorm"
```

---

### Task 11: `README.md`, `CHANGELOG.md`, `VERSION` — document the release

**Files:**
- Modify: `atomforge/README.md`
- Modify: `atomforge/CHANGELOG.md`
- Modify: `atomforge/VERSION`

- [ ] **Step 1: Bump `VERSION`**

Old: `1.2.0`
New: `1.3.0`

- [ ] **Step 2: Add a CHANGELOG entry at the top (above the `## 1.2.0` entry)**

```markdown
## 1.3.0 — 2026-07-26 (initial-setup, create-plan overhaul, findings, TDD-off default)

- **Merged `specify` + `brainstorm`** into one command, `initial-setup`: Socratic questions
  FIRST (purpose, actors, success criteria, scope), then draft/update `docs/srs.md`. Repeatable
  for unlimited rounds — absorbs everything `brainstorm` did. Old commands removed; existing
  targets get them cleaned up (backed up) on the next bootstrap re-run.
- **`create-plan` overhaul**: every invocation now triages feature (own phase) vs. bug/small
  addition. Feature path gets Socratic questioning and can append new FR/NFR ids to
  `docs/srs.md` itself (reopening it if READY). Bug/small-addition path produces a lightweight
  `docs/findings/finding-NN-*.md` instead — no phase/`create-atoms` detour — with an
  escalation offer if it turns out to need multiple independently-testable pieces.
- **New `docs/findings/` folder**: `DRAFT → IMPLEMENTED → COMMITTED` lifecycle, no `READY`
  gate — `implement` can act on a `DRAFT` finding directly. `review`/`validate`/
  `review-change` remain optional. A finding related to existing atom work backlinks both
  directions (`Related Atom` on the finding, `Related Findings` on the atom).
- **Renamed** `docs/atoms/findings/` (review-output findings) → `docs/atoms/reviews/`, and its
  blueprint `finding-blueprint.md` → `review-blueprint.md`, to free the name for the new
  bug/small-addition concept. Existing targets get the directory renamed (not regenerated) and
  `state.json` updated on the next bootstrap re-run.
- **TDD default-off**: `define-stack` no longer asks for a mode choice — defaults to `normal`
  unless the user explicitly requests `tdd` in the same invocation.
- **AI-harness bootstrap question**: setup now also asks which AI agent/harness is in use.
  Answering Claude Code copies `commands/*.md` into `.claude/commands/` too, so AtomForge's
  commands become real Claude Code slash commands (previously only the `design-capture` agent
  got installed there).
- **State model**: `state.json` gains `nextFinding`/`findings`; `atoms[...].findings` renamed
  to `atoms[...].reviews`.
- Touched: `master-instructions.md` (state model, pipeline, gate matrix, Review Findings
  Protocol renamed + new Findings-as-Work-Items protocol), `mark-ready`, `status`, `implement`,
  `review-change`, `commit`, `review`, `validate`, `claude-template.md`, BOOTSTRAP.md + both
  bootstrap scripts (new `docs/findings/`, `docs/atoms/reviews/` rename/migration, obsolete
  `specify.md`/`brainstorm.md` cleanup, `--harness` flag; verify counts 14 commands / 10
  blueprints).
```

- [ ] **Step 3: Edit `README.md` Framework Layout section**

Old (as left by the prior plan's Task 13):
```markdown
templates/*-blueprint.md       srs · prd · db-schema · guardrails · design-guide · adr · plan
                                · atom · finding blueprints
```

New:
```markdown
templates/*-blueprint.md       srs · prd · db-schema · guardrails · design-guide · adr · plan
                                · atom · review · finding blueprints
```

- [ ] **Step 4: Edit `README.md` "What lands in a target project" tree**

Old (as left by the prior plan's Task 13):
```markdown
docs/
├── srs.md                    requirements (WHAT/WHY)
├── prd/                      product framing per initiative (prd-NN-*.md)
├── db-schema.md               cumulative database schema (once a project has one)
├── guardrails/                project-specific binding rules, by domain
├── design/                   design guide + assets/ (logo, css, images, fonts)
├── decisions/                ADRs, append-only (ADR-0001 = tech stack)
├── plans/phase-NN-*.md       phase plans
├── atoms/phase-NN/           atom-MM-<name>.md — full code per unit
├── atoms/findings/           review & validation findings per atom
└── logs/                     free-form logs
```

New:
```markdown
docs/
├── srs.md                    requirements (WHAT/WHY)
├── prd/                      product framing per initiative (prd-NN-*.md)
├── db-schema.md               cumulative database schema (once a project has one)
├── guardrails/                project-specific binding rules, by domain
├── design/                   design guide + assets/ (logo, css, images, fonts)
├── decisions/                ADRs, append-only (ADR-0001 = tech stack)
├── plans/phase-NN-*.md       phase plans
├── atoms/phase-NN/           atom-MM-<name>.md — full code per unit
├── atoms/reviews/             review & validation findings per atom
├── findings/                  bugs & small additions (finding-NN-*.md) — no phase/atom detour
└── logs/                     free-form logs
```

- [ ] **Step 5: Edit `README.md` top Workflow diagram**

Old (as left by the prior plan's Task 13):
```markdown
1  specify <requirement.md | description | prd-NN>   → drafts docs/srs.md
   create-prd <initiative>                            → docs/prd/ (optional, any time)
   capture-design <export|zip|mocks|text>              → design guide + assets in docs/design/
                                              (also routes to prd/db-schema/guardrails)
                                              (optional, any time) → mark-ready design
2  brainstorm                               → iterate freely (status: IN-PROGRESS)
   mark-ready srs                           → human locks the SRS
3  define-stack                             → tech stack + tdd|normal mode (remembered)
4  create-plan                              → phase plans in docs/plans/   → mark-ready phase-NN
5  create-atoms phase-NN                    → atoms with full code in docs/atoms/phase-NN/
   per atom:
   5.1 review-atom     refresh vs codebase, log findings, certify READY (repeatable)
   5.2 implement       write the code (tdd: RED→GREEN→REFACTOR; the only code writer)
   5.3 review          deep-dive → findings HIGH/MEDIUM/LOW in docs/atoms/findings/
   5.4 validate        verify it's implemented properly
   5.5 review-change   git diff + final check
   5.6 commit          conventional commit (feat/fix/…), one atom = one commit
```

New:
```markdown
1  initial-setup <requirement.md | description | prd-NN> → drafts/iterates docs/srs.md
   create-prd <initiative>                              → docs/prd/ (optional, any time)
   capture-design <export|zip|mocks|text>                → design guide + assets in docs/design/
                                              (also routes to prd/db-schema/guardrails)
                                              (optional, any time) → mark-ready design
   mark-ready srs                           → human locks the SRS
2  define-stack                             → tech stack + mode (normal default, tdd opt-in)
3  create-plan                              → triages feature vs. bug/small addition, usable
                                               anytime, can append FR/NFR ids to a READY SRS
   Feature path:
   4  mark-ready phase-NN → create-atoms phase-NN → atoms with full code in docs/atoms/phase-NN/
      per atom:
      4.1 review-atom     refresh vs codebase, log findings, certify READY (repeatable)
      4.2 implement       write the code (tdd: RED→GREEN→REFACTOR; the only code writer)
      4.3 review          deep-dive → findings HIGH/MEDIUM/LOW in docs/atoms/reviews/
      4.4 validate        verify it's implemented properly
      4.5 review-change   git diff + final check
      4.6 commit          conventional commit (feat/fix/…), one atom = one commit
   Finding path (bug/small addition):
   4  implement finding-NN → (optional review/validate/review-change) → commit
```

- [ ] **Step 6: Verify**

Run: `grep -c "1.3.0" atomforge/VERSION atomforge/CHANGELOG.md`
Expected: both files show at least one match.

- [ ] **Step 7: Commit**

```bash
git add atomforge/README.md atomforge/CHANGELOG.md atomforge/VERSION
git commit -m "docs(atomforge): document 1.3.0 — initial-setup, create-plan overhaul, findings, tdd-off"
```

---

### Task 12: End-to-end verification walkthrough

**Files:** none (verification only)

- [ ] **Step 1: Fresh-target walkthrough with Claude harness**

```bash
rm -rf /tmp/atomforge-e2e-2 && mkdir -p /tmp/atomforge-e2e-2
bash atomforge/bootstrap.sh /tmp/atomforge-e2e-2 --skills git,typescript,postgres --harness claude
```

Confirm: `.claude/commands/initial-setup.md` and `.claude/commands/create-plan.md` exist;
`docs/findings/` and `docs/atoms/reviews/` exist; `.atomforge/commands/specify.md` and
`brainstorm.md` do NOT exist; `.atomforge/state.json` has `nextFinding: 1`.

- [ ] **Step 2: Manual dialogue walkthrough — feature path**

In `/tmp/atomforge-e2e-2`, with an agent session pointed at that folder: `initial-setup` a
tiny requirement through to a READY SRS; `define-stack` (confirm it defaults to `normal`
without asking, per Task 3); `create-plan`, choosing the feature triage branch, through to a
`phase-01-*.md`.

- [ ] **Step 3: Manual dialogue walkthrough — finding path**

Same session: `create-plan` again, this time describing a one-line bug; confirm the triage
question fires, a `docs/findings/finding-01-*.md` is produced, and `implement finding-01`
proceeds without any `mark-ready` step.

- [ ] **Step 4: Manual dialogue walkthrough — escalation**

Same session: `create-plan` again, describing something that sounds small but, once
questioned, clearly needs several independently-testable pieces; confirm the agent offers to
escalate to a phase instead of forcing it into one finding.

- [ ] **Step 5: Clean up**

```bash
rm -rf /tmp/atomforge-e2e-2
```

- [ ] **Step 6: No commit for this task** (verification only; if any step surfaces a defect,
  fix it in the relevant task's file and re-commit there, then re-run this task).

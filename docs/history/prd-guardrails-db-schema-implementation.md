# PRD, Guardrails & DB Schema Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add three document types to AtomForge — `docs/prd/prd-NN-*.md` (product framing per
initiative), `docs/db-schema.md` (cumulative schema), `docs/guardrails/<domain>.md` (binding
project rules) — with a new `create-prd` command, `specify` reading PRDs, and `capture-design`
routing product/DB/rule content into the right document.

**Architecture:** AtomForge is pure markdown files (no code, no test runner) — commands,
blueprints, and a `state.json` state model. "Implementation" here means authoring/editing these
`.md` files and `bootstrap.sh`/`bootstrap.ps1`, plus updating the JSON state-model examples.
"Tests" are structural/idempotency checks (grep, `bash -n`, `jq`/`ConvertFrom-Json` validation,
manual walkthroughs against a temp target) rather than a unit-test suite.

**Tech Stack:** Markdown, bash, PowerShell, JSON.

## Global Constraints

- Every new/modified command file follows the existing shape exactly: `Trigger:` / `Gate:` /
  numbered `## Steps` / `## Rules` (if any) / `## Example` — copy the style of
  `commands/capture-design.md` and `commands/specify.md`.
- Blueprints use `{{PLACEHOLDER}}` tokens for author-fill content, never for framework-fixed
  structure (headers, rule callouts).
- Nothing here touches application source code in a target project — only `docs/`, `.atomforge/`
  metadata, and the framework repo itself.
- Every status field follows existing lifecycle vocabulary exactly: `NONE | IN-PROGRESS | READY`
  for lockable docs; no new vocabulary invented.
- Design source of truth: `docs/history/prd-guardrails-db-schema-design.md` (this repo). Every
  task below implements a specific decision from that file — do not deviate without checking it.
- Full-file reference reads already done and their content is quoted verbatim below where an
  old_string/new_string edit is specified — no need to re-read before editing.

---

### Task 1: `templates/prd-blueprint.md` (new blueprint)

**Files:**
- Create: `atomforge/templates/prd-blueprint.md`

**Interfaces:**
- Produces: the `{{PLACEHOLDER}}` section names `create-prd` (Task 4) instantiates by name:
  Problem/Opportunity, Target Users & Personas, Goals & Success Metrics, User Stories,
  In Scope/Out of Scope, Open Questions, Merge Log, Readiness.

- [ ] **Step 1: Write the file**

```markdown
# PRD — {{INITIATIVE_NAME}}

- Status: IN-PROGRESS | READY
- Date: {{DATE}}  <!-- Reopened: <date> — <reason> (if ever) -->

> RULES: A PRD describes product framing for ONE major initiative — problem, users, goals,
> user stories. It is NOT the SRS: no testable FR/NFR ids live here. Once merged into
> `docs/srs.md` via `specify`, this file's Merge Log records what happened; the PRD itself is
> never deleted — it stays as the initiative's product-level record.

## 1. Problem / Opportunity

One paragraph: what user/business problem this initiative addresses, and why now.

## 2. Target Users & Personas

| Persona | Description | Primary need |
|---|---|---|
| … | … | … |

## 3. Goals & Success Metrics

| Goal | Metric | Target |
|---|---|---|
| … | … | e.g. +15% activation |

## 4. User Stories

- As a {{persona}}, I want to {{action}}, so that {{benefit}}.

## 5. In Scope / Out of Scope

| In scope | Out of scope (explicitly) |
|---|---|
| … | … |

## 6. Open Questions

| # | Question | Blocking? | Resolution |
|---|---|---|---|
| 1 | … | yes/no | … |

All blocking questions MUST be resolved before the PRD can be marked READY.

## 7. Merge Log (append-only)

| Date | Merged into | FR/NFR ids produced |
|---|---|---|
| {{DATE}} | docs/srs.md | FR-12…FR-15 |

## 8. Readiness

- [ ] User ran `mark-ready prd-{{NN}}` (status set by that command only — never by the author)
```

- [ ] **Step 2: Verify structure**

Run: `grep -c '^## ' atomforge/templates/prd-blueprint.md`
Expected: `8` (8 numbered sections).

- [ ] **Step 3: Commit**

```bash
git add atomforge/templates/prd-blueprint.md
git commit -m "feat(atomforge): add prd-blueprint template"
```

---

### Task 2: `templates/db-schema-blueprint.md` (new blueprint)

**Files:**
- Create: `atomforge/templates/db-schema-blueprint.md`

- [ ] **Step 1: Write the file**

```markdown
# Database Schema — {{PROJECT_NAME}}

- Status: NONE | IN-PROGRESS | READY
- Date: {{DATE}}  <!-- Reopened: <date> — <reason> (if ever) -->

> RULES: This document is the single cumulative source of truth for the database schema.
> Every table/column/relationship traces to the phase or atom that introduced it. Once
> `state.json.dbSchema.status` is READY, any plan or atom touching persistence MUST source
> table/column definitions from here — a schema value not traceable to this file is a review
> finding (MEDIUM).

## 1. Tables

### {{table_name}}

| Column | Type | Constraints | Notes |
|---|---|---|---|
| id | {{type}} | PRIMARY KEY | … |

Relationships: {{e.g. belongs_to users via user_id}}
Indexes: {{e.g. index on user_id}}
Introduced by: {{phase-NN or atom-NN}}

## 2. Open Questions

| # | Question | Blocking? | Resolution |
|---|---|---|---|
| 1 | … | yes/no | … |

All blocking questions MUST be resolved before this document can be marked READY.

## 3. Change Log (append-only)

| Date | Phase/atom | What changed |
|---|---|---|
| {{DATE}} | phase-01 | Initial `users` table |

## 4. Readiness

- [ ] User ran `mark-ready db-schema` (status set by that command only — never by the author)
```

- [ ] **Step 2: Verify structure**

Run: `grep -c '^## ' atomforge/templates/db-schema-blueprint.md`
Expected: `4`.

- [ ] **Step 3: Commit**

```bash
git add atomforge/templates/db-schema-blueprint.md
git commit -m "feat(atomforge): add db-schema-blueprint template"
```

---

### Task 3: `templates/guardrails-blueprint.md` (new blueprint)

**Files:**
- Create: `atomforge/templates/guardrails-blueprint.md`

- [ ] **Step 1: Write the file**

```markdown
# Guardrails — {{DOMAIN_NAME}}

- Domain: {{domain}} (file: `docs/guardrails/{{domain}}.md`)
- Date: {{DATE}} (first captured)

> RULES: Guardrails are project-specific binding rules and validation constraints — treated as
> binding MUSTs by `create-plan`, `create-atoms`, and `review`, exactly like a skill file. They
> are living and append-only: never marked READY, never locked. A new `capture-design` run may
> add rows but never silently delete or alter a previous one — superseding a rule appends a new
> row and marks the old one `SUPERSEDED <date>`.

## Rules

| ID | Statement | Severity | Source | Status |
|---|---|---|---|---|
| G-{{NN}}.1 | {{e.g. Passwords MUST be 12+ characters}} | MUST | capture-design run {{DATE}} | ACTIVE |
```

- [ ] **Step 2: Verify structure**

Run: `grep -c '^## ' atomforge/templates/guardrails-blueprint.md`
Expected: `1`.

- [ ] **Step 3: Commit**

```bash
git add atomforge/templates/guardrails-blueprint.md
git commit -m "feat(atomforge): add guardrails-blueprint template"
```

---

### Task 4: `commands/create-prd.md` (new command)

**Files:**
- Create: `atomforge/commands/create-prd.md`

**Interfaces:**
- Consumes: `templates/prd-blueprint.md` (Task 1), `state.json.nextPrd`/`state.json.prds`
  (Task 9 defines the state shape).
- Produces: `docs/prd/prd-NN-<short-name>.md` files that Task 5 (`specify`) reads as input.

- [ ] **Step 1: Write the file**

```markdown
# Command: create-prd

Trigger: "create-prd", "create a PRD for X", "new product requirements for X".
Gate: setup complete only — independent of SRS status. Usable any time: for a brand-new
project's first PRD, or a later major initiative on an already-READY SRS.
Output: `docs/prd/prd-NN-<short-name>.md`.

## Steps

1. Read `.atomforge/state.json`.
2. Ask Socratic questions ONE at a time — problem/opportunity, target users & personas,
   goals & success metrics, user stories, in/out of scope. Prefer multiple-choice; surface at
   least one trade-off or alternative angle the user didn't mention. If the user gives full
   detail upfront, confirm scope back to them instead of re-asking what they already answered.
3. Instantiate `.atomforge/blueprints/prd-blueprint.md` → `docs/prd/prd-NN-<short-name>.md`
   (`NN` from `state.json.nextPrd`, incremented and written back immediately). Status
   `IN-PROGRESS`.
4. Register in `state.json.prds`: `"prd-NN-<short-name>": { "status": "IN-PROGRESS",
   "file": "docs/prd/prd-NN-<short-name>.md" }`.
5. Present section by section (≤ 40 lines per chunk).
6. Tell the user: iterate by editing directly or re-running `create-prd`; lock with
   `mark-ready prd-NN`; feed into requirements with `specify prd-NN-<short-name>` (drafts the
   SRS if none exists, or appends new FR/NFR ids if the SRS is already READY).

## Rules

- Never invents goals/metrics/personas — unknowns go to Open Questions.
- This command writes ONLY under `docs/prd/` and `state.json.prds`/`state.json.nextPrd`.

## Example

> **User:** create-prd for a referral program
> **Agent:** asks target users, one question at a time → goals (e.g. +10% signups via
> referral) → user stories → scope → writes `docs/prd/prd-02-referrals.md` (`IN-PROGRESS`) →
> "Lock with `mark-ready prd-02`; feed into requirements with `specify prd-02-referrals`."
```

- [ ] **Step 2: Verify shape matches sibling commands**

Run: `grep -c '^Trigger:\|^Gate:\|^## Steps\|^## Example' atomforge/commands/create-prd.md`
Expected: `4`.

- [ ] **Step 3: Commit**

```bash
git add atomforge/commands/create-prd.md
git commit -m "feat(atomforge): add create-prd command"
```

---

### Task 5: `commands/specify.md` — read PRDs as an input source

**Files:**
- Modify: `atomforge/commands/specify.md`

**Interfaces:**
- Consumes: `docs/prd/prd-NN-*.md` (Task 4's output), `prd-blueprint.md`'s Merge Log section
  (Task 1).

- [ ] **Step 1: Replace the file's content**

Old content (verify it matches before editing — if it doesn't, stop and reconcile):

```markdown
# Command: specify

Trigger: "specify", "specify design", "build the SRS from <file/description>"
Input: a requirement source — `requirement.md`, any file the user points to, or plain
description in chat. Gate: setup complete. Output: `docs/srs.md`.

## Steps

1. Read `.atomforge/state.json`. If `srs.status` is `READY`, warn the user that the SRS is
   locked and ask whether to reopen it (reopening sets status back to `IN-PROGRESS`).
2. Read the requirement source in full. If the user gave only a vague sentence, ask up to 3
   targeted questions (purpose, actors, success criteria) before drafting — otherwise draft first.
   If the source is design material (a design export, mocks, logo/CSS files, or purely visual
   requirements), point the user to `capture-design` — that content belongs in the design
   guide, not the SRS. The SRS stays WHAT/WHY; functional requirements extracted from a
   design ("the site MUST have a pricing page") still belong here.
3. Instantiate `.atomforge/blueprints/srs-blueprint.md` → `docs/srs.md`:
   - Fill every section. Requirements are testable, numbered `FR-#` / `NFR-#`.
   - WHAT and WHY only. If the source names technologies, capture them in the SRS
     "Tech Stack (declared)" section — do not scatter tech through requirements.
   - Unknowns go to Open Questions, never invented.
4. Set `state.json.srs.status = "IN-PROGRESS"`. If the source declared a tech stack, also
   record it in `state.json.stack` (define-stack will confirm later).
5. Present the draft section by section (≤ 40 lines per chunk).
6. Tell the user: iterate with `brainstorm`, lock with `mark-ready srs`. The original
   requirement file is theirs — they may delete it or keep it; `docs/srs.md` is now the
   source of truth and must never reference the original file's path.

## Example

> **User:** specify requirement.md
> **Agent:** reads the file → drafts `docs/srs.md` with FR-1…FR-8, scenarios, 2 open
> questions → presents section by section → "Iterate with `brainstorm`; lock with
> `mark-ready srs`."
```

New content:

```markdown
# Command: specify

Trigger: "specify", "specify design", "build the SRS from <file/description>"
Input: a requirement source — `requirement.md`, any file the user points to, plain description
in chat, or a READY PRD (`docs/prd/prd-NN-*.md`, produced by `create-prd`). Gate: setup
complete. Output: `docs/srs.md`.

## Steps

1. Read `.atomforge/state.json`. If `srs.status` is `READY`, warn the user that the SRS is
   locked and ask whether to reopen it (reopening sets status back to `IN-PROGRESS`).
2. Read the requirement source in full. If the user gave only a vague sentence, ask up to 3
   targeted questions (purpose, actors, success criteria) before drafting — otherwise draft first.
   If the source is design material (a design export, mocks, logo/CSS files, or purely visual
   requirements), point the user to `capture-design` — that content belongs in the design
   guide, not the SRS. The SRS stays WHAT/WHY; functional requirements extracted from a
   design ("the site MUST have a pricing page") still belong here.
3. **If the source is a READY PRD:**
   - No SRS exists yet → draft `docs/srs.md` from the PRD's user stories and goals, same as
     any other requirement source (step 4 below).
   - SRS already exists (`IN-PROGRESS` or `READY`) → this is an append, not a fresh draft:
     append new `FR-#`/`NFR-#` ids at the end (never renumber), reopening the SRS to
     `IN-PROGRESS` if it was `READY` and flagging any READY plans/atoms affected. Note the
     source in the SRS header: `Source: prd-NN-<name> (appended <date>)`.
   - Back-reference: append a row to the PRD's own Merge Log — `<date> | docs/srs.md |
     FR-x…FR-y` — under `docs/prd/prd-NN-*.md`.
4. Instantiate `.atomforge/blueprints/srs-blueprint.md` → `docs/srs.md` (fresh-draft case):
   - Fill every section. Requirements are testable, numbered `FR-#` / `NFR-#`.
   - WHAT and WHY only. If the source names technologies, capture them in the SRS
     "Tech Stack (declared)" section — do not scatter tech through requirements.
   - Unknowns go to Open Questions, never invented.
5. Set `state.json.srs.status = "IN-PROGRESS"`. If the source declared a tech stack, also
   record it in `state.json.stack` (define-stack will confirm later).
6. Present the draft (or the appended sections, for a PRD merge) section by section (≤ 40
   lines per chunk).
7. Tell the user: iterate with `brainstorm`, lock with `mark-ready srs`. The original
   requirement file is theirs — they may delete it or keep it; `docs/srs.md` is now the
   source of truth and must never reference the original file's path (a merged PRD is the one
   exception — its Merge Log entry legitimately names it).

## Example

> **User:** specify requirement.md
> **Agent:** reads the file → drafts `docs/srs.md` with FR-1…FR-8, scenarios, 2 open
> questions → presents section by section → "Iterate with `brainstorm`; lock with
> `mark-ready srs`."

> **User:** specify prd-02-referrals
> **Agent:** `docs/prd/prd-02-referrals.md` is READY; `docs/srs.md` is already READY → appends
> FR-12…FR-15 from the PRD's user stories, reopens the SRS to `IN-PROGRESS`, flags phase-01
> (READY) as affected since it references FR-11 nearby → "Review the new requirements; lock
> again with `mark-ready srs`. prd-02-referrals Merge Log updated."
```

- [ ] **Step 2: Verify the redirect rule and new PRD example both survived**

Run: `grep -c "READY PRD\|Merge Log" atomforge/commands/specify.md`
Expected: `>= 3`.

- [ ] **Step 3: Commit**

```bash
git add atomforge/commands/specify.md
git commit -m "feat(atomforge): specify reads PRDs as a requirement source"
```

---

### Task 6: `commands/capture-design.md` + `agents/design-capture.md` — route product/DB/rule content

**Files:**
- Modify: `atomforge/commands/capture-design.md`
- Modify: `atomforge/agents/design-capture.md`

**Interfaces:**
- Produces: merges into `docs/prd/prd-NN-*.md`, `docs/db-schema.md`, `docs/guardrails/*.md` —
  all three created by this task's logic if absent (db-schema and PRD via their blueprints from
  Tasks 1-2; guardrails via Task 3's blueprint).

- [ ] **Step 1: Replace `commands/capture-design.md` content**

Old content (verify before editing):

```markdown
# Command: capture-design

Trigger: "capture-design <path | zip | files | description>", "capture the design",
"here is my design export", "use this mock/logo/brand css".
Input: any mix of — a claude.ai/design export (extracted folder or zip), mock images
(PNG/JPG), loose asset files (logo, brand CSS, palette doc, fonts), or a written description
of the desired look. Gate: setup complete. Independent of the SRS — usable before or after
`specify`. Output: `docs/design/design-guide.md` + assets under `docs/design/assets/`.

## Steps

1. Read `.atomforge/state.json`. If `design.status` is `READY`, warn the user that the guide
   is locked and ask whether to reopen (reopening sets status back to `IN-PROGRESS` and logs
   `Reopened: <date> — <reason>` in the guide header).
2. Classify each input: (a) export folder, (b) zip archive, (c) mock image(s), (d) loose
   asset file(s), (e) written description. Multiple inputs in one run are fine. If a given
   path does not exist, name it and stop.
3. Zip → extract to a TEMP directory (never into the project), then treat as (a). If the
   archive is unreadable, report it and ask for the extracted folder instead.
4. Run the analysis per the `design-capture` agent definition: in Claude Code dispatch the
   `design-capture` subagent (`.claude/agents/design-capture.md`); in any other harness
   execute the same procedure inline (the agent file is the procedure).
5. Write or merge `docs/design/design-guide.md` from
   `.atomforge/blueprints/design-guide-blueprint.md`, and copy every provided/extracted
   asset into `docs/design/assets/{logo,css,images,fonts}/`. Every copied file gets a row
   in the guide's Assets Inventory. Values derived from images only are flagged
   `(approximate — from mock)`. Conflicting inputs become Open Questions — never pick
   silently, never discard previously captured values.
6. Set `state.json.design = { "file": "docs/design/design-guide.md",
   "status": "IN-PROGRESS", "sources": [<input kinds>] }` and append a Capture Log entry
   (date · inputs processed · sections touched).
7. Present the guide section by section (≤ 40 lines per chunk). Remind: iterate by
   re-running `capture-design` with more inputs; lock with `mark-ready design`. Once READY,
   every UI-touching plan and atom MUST source visual values and asset paths from this guide.

## Rules

- This command writes ONLY under `docs/design/` and `state.json`. It never touches source
  code — atoms copy assets into the app tree during `implement`.
- Re-runs merge: update the relevant sections, append to the Capture Log, keep history.
- Unknowns go to Open Questions, never invented.

## Example

> **User:** capture-design C:\Downloads\my-site-design.zip
> **Agent:** extracts zip to temp → parses 3 HTML pages + styles.css → design guide with
> 9 color tokens, type scale, 6 components, 3 page blueprints → copies `logo.svg`,
> `styles.css`, 4 images into `docs/design/assets/` → `state.json.design = IN-PROGRESS` →
> presents the guide → "Add more inputs by re-running `capture-design`; lock with
> `mark-ready design`."
```

New content:

```markdown
# Command: capture-design

Trigger: "capture-design <path | zip | files | description>", "capture the design",
"here is my design export", "use this mock/logo/brand css".
Input: any mix of — a claude.ai/design export (extracted folder or zip), mock images
(PNG/JPG), loose asset files (logo, brand CSS, palette doc, fonts), or a written description
of the desired look. Gate: setup complete. Independent of the SRS — usable before or after
`specify`. Output: `docs/design/design-guide.md` + assets under `docs/design/assets/`, and —
when the input carries it — merges into `docs/prd/`, `docs/db-schema.md`, `docs/guardrails/`.

## Steps

1. Read `.atomforge/state.json`. If `design.status` is `READY`, warn the user that the guide
   is locked and ask whether to reopen (reopening sets status back to `IN-PROGRESS` and logs
   `Reopened: <date> — <reason>` in the guide header).
2. Classify each input: (a) export folder, (b) zip archive, (c) mock image(s), (d) loose
   asset file(s), (e) written description. Multiple inputs in one run are fine. If a given
   path does not exist, name it and stop.
3. Zip → extract to a TEMP directory (never into the project), then treat as (a). If the
   archive is unreadable, report it and ask for the extracted folder instead.
4. Run the analysis per the `design-capture` agent definition: in Claude Code dispatch the
   `design-capture` subagent (`.claude/agents/design-capture.md`); in any other harness
   execute the same procedure inline (the agent file is the procedure). The agent now also
   classifies and routes product/DB/rule content — see step 5b.
5. Write or merge `docs/design/design-guide.md` from
   `.atomforge/blueprints/design-guide-blueprint.md`, and copy every provided/extracted
   asset into `docs/design/assets/{logo,css,images,fonts}/`. Every copied file gets a row
   in the guide's Assets Inventory. Values derived from images only are flagged
   `(approximate — from mock)`. Conflicting inputs become Open Questions — never pick
   silently, never discard previously captured values.
5b. **Route non-visual content found in the same input(s):**
   - **Product info** (marketing copy, feature descriptions, pricing tiers, target-user
     language) → merge into a PRD. Exactly one `IN-PROGRESS` PRD exists → merge there. More
     than one `IN-PROGRESS` PRD → ask which, never guess. No `IN-PROGRESS` PRD (none at all,
     or every existing one is `READY`) → create a new `prd-NN` via `prd-blueprint.md`; a
     locked PRD is never silently reopened by this routing.
   - **DB/data-model info** (explicit database engine, entities, fields) → merge into
     `docs/db-schema.md` (instantiate `db-schema-blueprint.md` if absent). If
     `dbSchema.status` is `READY`, warn it's locked and ask whether to reopen (same mechanic
     as the design guide) before merging.
   - **Rules/validation info** (explicit constraints — "passwords must be 12+ chars", "orders
     can't cancel after shipping") → merge into `docs/guardrails/<domain>.md` (instantiate
     `guardrails-blueprint.md` per new domain file; domain inferred from content). Guardrails
     have no lock, so this never needs a reopen check.
   - Content fitting none of the four documents cleanly stays in the design guide's own Open
     Questions — never forced into a bad fit.
6. Set `state.json.design = { "file": "docs/design/design-guide.md",
   "status": "IN-PROGRESS", "sources": [<input kinds>] }` and append a Capture Log entry
   (date · inputs processed · sections touched). If step 5b touched a PRD/db-schema/guardrails
   file, also update `state.json.prds`/`state.json.dbSchema`/`state.json.guardrails`
   accordingly, and append that document's own merge/change log entry.
7. Present the guide section by section (≤ 40 lines per chunk), then summarize any PRD/
   db-schema/guardrails merges from step 5b. Remind: iterate by re-running `capture-design`
   with more inputs; lock with `mark-ready design`. Once READY, every UI-touching plan and
   atom MUST source visual values and asset paths from this guide.

## Rules

- This command writes ONLY under `docs/design/`, `docs/prd/`, `docs/db-schema.md`,
  `docs/guardrails/`, and `state.json`. It never touches application source code — atoms copy
  assets into the app tree during `implement`.
- Re-runs merge: update the relevant sections, append to each touched document's log, keep
  history.
- Unknowns go to Open Questions, never invented.

## Example

> **User:** capture-design C:\Downloads\my-site-design.zip
> **Agent:** extracts zip to temp → parses 3 HTML pages + styles.css → design guide with
> 9 color tokens, type scale, 6 components, 3 page blueprints → copies `logo.svg`,
> `styles.css`, 4 images into `docs/design/assets/` → `state.json.design = IN-PROGRESS` →
> presents the guide → "Add more inputs by re-running `capture-design`; lock with
> `mark-ready design`."

> **User:** capture-design pricing-page-export.zip
> **Agent:** design guide gets the pricing page's color/type tokens as usual; the same export's
> copy mentions "Postgres" and describes users/orders — no PRD exists yet, so creates
> `docs/prd/prd-01-core-product.md` from the pricing/feature copy AND `docs/db-schema.md` with
> `users` and `orders` tables, in the same run → reports both alongside the design guide.
```

- [ ] **Step 2: Replace `agents/design-capture.md` content**

Old content (verify before editing):

```markdown
---
name: design-capture
description: >
  Analyzes design inputs — a claude.ai/design export (folder or zip contents), mock images,
  loose brand assets (logo, CSS, fonts, palette docs), or written design requirements — and
  produces/updates the project design guide (docs/design/design-guide.md) plus the canonical
  asset store (docs/design/assets/). Dispatched by the AtomForge `capture-design` command.
tools: Read, Glob, Grep, Bash, Write, Edit
---

# design-capture — AtomForge design-analysis agent

You extract a complete, factual design guide from whatever design material the user
provided. You write ONLY under `docs/design/`. You never touch application source code —
implementation atoms copy assets into the app tree later, during `implement`.

Instantiate `.atomforge/blueprints/design-guide-blueprint.md` on first run; on later runs
MERGE into the existing `docs/design/design-guide.md` (update sections, append to the
Capture Log, never silently discard previously captured values).

## Procedure per input type

### 1. Design export — extracted folder from claude.ai/design or similar (primary input)

Parse the HTML and CSS files directly; they are ground truth.

- **Tokens.** Prefer CSS custom properties (`:root { --… }`) when present; otherwise derive
  tokens from repeated literal values:
  - Colors — value + role (primary, surface, background, text, accent, border, state colors).
  - Typography — font families, size scale, weights, line-heights; note the source
    (Google Fonts link, @font-face, system stack).
  - Spacing scale, border radii, shadows, breakpoints (from media queries).
- **Components.** Identify recurring patterns — nav, hero, cards, buttons, forms, footer,
  tables, modals — and reference the stored CSS/HTML that defines each
  (`docs/design/assets/css/styles.css`, selector or line).
- **Page blueprints.** One subsection per HTML page: layout structure (columns, sections in
  order), which components appear, and the stored reference file.
- **Assets.** Copy into the canonical store, preserving filenames:
  - logo/brand marks → `docs/design/assets/logo/`
  - stylesheets → `docs/design/assets/css/`
  - images/illustrations/icons → `docs/design/assets/images/`
  - font files → `docs/design/assets/fonts/`
  Every copied file gets a row in the Assets Inventory (path · type · purpose · source).

### 2. Mock images (PNG/JPG screenshots, Figma exports)

Analyze visually and fill the same sections. EVERY derived value (colors, sizes, spacing)
is flagged `(approximate — from mock)`. Store the mock itself under
`docs/design/assets/images/mocks/`. Add an Open Question noting that exact CSS/export is
preferred if available.

### 3. Loose asset files (logo, brand CSS, palette doc, fonts)

Catalogue each file into the Assets Inventory and extract exactly what the file itself
declares: a brand CSS file yields exact tokens; a logo yields brand marks (note formats and
variants); a palette doc yields named colors; font files yield the typography section.

### 4. Written design requirements (text/markdown)

Normalize statements into the matching guide sections ("dark theme, rounded cards, brand
color #E91E63" → Color Palette + Components notes). Anything unstated goes to Open
Questions — NEVER invent values.

## Rules

- **Conflict rule:** two inputs disagree (e.g. CSS says `#E91E63`, text says "pink") →
  record both in an Open Question; do not pick.
- **Provenance:** every token row states its source (file, or "approximate — from mock",
  or "stated by user").
- **Completeness:** every file you copied appears in the Assets Inventory; every Inventory
  row points at a file that exists. `mark-ready design` verifies this.
- Finish by updating `state.json.design` (status `IN-PROGRESS`, sources) and appending a
  Capture Log entry: date · inputs processed · sections touched.
- Report back: sections written/updated, asset counts per folder, open questions raised.
```

New content:

```markdown
---
name: design-capture
description: >
  Analyzes design inputs — a claude.ai/design export (folder or zip contents), mock images,
  loose brand assets (logo, CSS, fonts, palette docs), or written design requirements — and
  produces/updates the project design guide (docs/design/design-guide.md) plus the canonical
  asset store (docs/design/assets/). Also routes product framing, database/data-model info,
  and project rules found in the same input(s) into docs/prd/, docs/db-schema.md, and
  docs/guardrails/ respectively. Dispatched by the AtomForge `capture-design` command.
tools: Read, Glob, Grep, Bash, Write, Edit
---

# design-capture — AtomForge design-analysis agent

You extract a complete, factual design guide from whatever design material the user
provided, and route any product/DB/rule content in the same material to its own document.
You write ONLY under `docs/design/`, `docs/prd/`, `docs/db-schema.md`, `docs/guardrails/`, and
`state.json`. You never touch application source code — implementation atoms copy assets into
the app tree later, during `implement`.

Instantiate `.atomforge/blueprints/design-guide-blueprint.md` on first run; on later runs
MERGE into the existing `docs/design/design-guide.md` (update sections, append to the
Capture Log, never silently discard previously captured values).

## Procedure per input type

### 1. Design export — extracted folder from claude.ai/design or similar (primary input)

Parse the HTML and CSS files directly; they are ground truth.

- **Tokens.** Prefer CSS custom properties (`:root { --… }`) when present; otherwise derive
  tokens from repeated literal values:
  - Colors — value + role (primary, surface, background, text, accent, border, state colors).
  - Typography — font families, size scale, weights, line-heights; note the source
    (Google Fonts link, @font-face, system stack).
  - Spacing scale, border radii, shadows, breakpoints (from media queries).
- **Components.** Identify recurring patterns — nav, hero, cards, buttons, forms, footer,
  tables, modals — and reference the stored CSS/HTML that defines each
  (`docs/design/assets/css/styles.css`, selector or line).
- **Page blueprints.** One subsection per HTML page: layout structure (columns, sections in
  order), which components appear, and the stored reference file.
- **Assets.** Copy into the canonical store, preserving filenames:
  - logo/brand marks → `docs/design/assets/logo/`
  - stylesheets → `docs/design/assets/css/`
  - images/illustrations/icons → `docs/design/assets/images/`
  - font files → `docs/design/assets/fonts/`
  Every copied file gets a row in the Assets Inventory (path · type · purpose · source).

### 2. Mock images (PNG/JPG screenshots, Figma exports)

Analyze visually and fill the same sections. EVERY derived value (colors, sizes, spacing)
is flagged `(approximate — from mock)`. Store the mock itself under
`docs/design/assets/images/mocks/`. Add an Open Question noting that exact CSS/export is
preferred if available.

### 3. Loose asset files (logo, brand CSS, palette doc, fonts)

Catalogue each file into the Assets Inventory and extract exactly what the file itself
declares: a brand CSS file yields exact tokens; a logo yields brand marks (note formats and
variants); a palette doc yields named colors; font files yield the typography section.

### 4. Written design requirements (text/markdown)

Normalize statements into the matching guide sections ("dark theme, rounded cards, brand
color #E91E63" → Color Palette + Components notes). Anything unstated goes to Open
Questions — NEVER invent values.

### 5. Product / DB / rule content (any input type, in addition to the above)

Scan every input for content that isn't visual:

- **Product framing** (marketing copy, feature descriptions, pricing tiers, target-user
  language) → merge into a PRD via `prd-blueprint.md`. One `IN-PROGRESS` PRD exists → merge
  there. Several → ask which. None `IN-PROGRESS` (none at all, or all `READY`) → create a new
  `prd-NN`, never reopen a locked one silently.
- **Database/data-model info** (named engine, entities, fields) → merge into
  `docs/db-schema.md` via `db-schema-blueprint.md`. Locked (`READY`) → warn and ask to reopen
  before merging.
- **Rules/validation constraints** (explicit MUST/SHOULD-shaped statements) → merge into
  `docs/guardrails/<domain>.md` via `guardrails-blueprint.md`, one file per inferred domain.
  Never locked, always append-only.
- Anything that doesn't fit one of these cleanly stays in the design guide's Open Questions.

## Rules

- **Conflict rule:** two inputs disagree (e.g. CSS says `#E91E63`, text says "pink") →
  record both in an Open Question; do not pick. Same rule applies across PRD/db-schema/
  guardrails merges.
- **Provenance:** every token/rule/table row states its source (file, "approximate — from
  mock", or "stated by user").
- **Completeness:** every file you copied appears in the Assets Inventory; every Inventory
  row points at a file that exists. `mark-ready design` verifies this.
- Finish by updating `state.json.design` (status `IN-PROGRESS`, sources) and appending a
  Capture Log entry: date · inputs processed · sections touched. If a PRD/db-schema/
  guardrails file was touched, update its `state.json` entry and its own log the same way.
- Report back: sections written/updated, asset counts per folder, open questions raised, and
  any PRD/db-schema/guardrails documents created or merged into.
```

- [ ] **Step 3: Verify both files reference the new routing**

Run: `grep -l "docs/prd/\|db-schema\|guardrails" atomforge/commands/capture-design.md atomforge/agents/design-capture.md`
Expected: both file paths printed.

- [ ] **Step 4: Commit**

```bash
git add atomforge/commands/capture-design.md atomforge/agents/design-capture.md
git commit -m "feat(atomforge): capture-design routes product/db/rule content"
```

---

### Task 7: `commands/mark-ready.md` — add `prd-NN` and `db-schema` targets

**Files:**
- Modify: `atomforge/commands/mark-ready.md`

- [ ] **Step 1: Edit the target-identification list (step 1)**

Old:
```markdown
1. Identify the target document:
   - `srs` → `docs/srs.md`
   - `design` → `docs/design/design-guide.md`
   - `phase-NN` → the matching file in `docs/plans/`
   - `atom-NN` → the matching file in `docs/atoms/phase-*/`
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
   Guardrails files (`docs/guardrails/*.md`) are NEVER a valid target — they have no lock.
   If ambiguous, ask.
```

- [ ] **Step 2: Edit the pre-flight check list (step 2)**

Old:
```markdown
2. Pre-flight check (report failures instead of marking):
   - SRS: no unresolved blocking Open Questions; every FR has ≥ 1 acceptance scenario.
   - Design guide: no unresolved blocking Open Questions; every Assets Inventory path
     exists on disk under `docs/design/assets/`.
   - Plan: every phase item traces to an FR/NFR; stack and mode are set in state.json.
   - Atom: complete code blocks (no `...`/TODO placeholders), files listed, verification
     steps present, traces to a plan item.
```

New:
```markdown
2. Pre-flight check (report failures instead of marking):
   - SRS: no unresolved blocking Open Questions; every FR has ≥ 1 acceptance scenario.
   - Design guide: no unresolved blocking Open Questions; every Assets Inventory path
     exists on disk under `docs/design/assets/`.
   - PRD: no unresolved blocking Open Questions; every user story has a goal/metric.
   - DB schema: no unresolved blocking Open Questions.
   - Plan: every phase item traces to an FR/NFR; stack and mode are set in state.json.
   - Atom: complete code blocks (no `...`/TODO placeholders), files listed, verification
     steps present, traces to a plan item.
```

- [ ] **Step 3: Edit the state.json write-back list (step 3)**

Old:
```markdown
3. If checks pass: set `Status: READY` in the document header AND update the matching entry
   in `.atomforge/state.json` (`srs.status`, `design.status`, `plans[...]`, or
   `atoms[...].status`).
```

New:
```markdown
3. If checks pass: set `Status: READY` in the document header AND update the matching entry
   in `.atomforge/state.json` (`srs.status`, `design.status`, `prds[...].status`,
   `dbSchema.status`, `plans[...]`, or `atoms[...].status`).
```

- [ ] **Step 4: Verify**

Run: `grep -c "prd-NN\|db-schema" atomforge/commands/mark-ready.md`
Expected: `>= 4`.

- [ ] **Step 5: Commit**

```bash
git add atomforge/commands/mark-ready.md
git commit -m "feat(atomforge): mark-ready accepts prd-NN and db-schema targets"
```

---

### Task 8: `commands/create-plan.md`, `commands/create-atoms.md`, `commands/review.md` — read db-schema/guardrails

**Files:**
- Modify: `atomforge/commands/create-plan.md`
- Modify: `atomforge/commands/create-atoms.md`
- Modify: `atomforge/commands/review.md`

- [ ] **Step 1: Edit `create-plan.md` step 1**

Old:
```markdown
1. Read `.atomforge/state.json`, `docs/srs.md`, every installed `.atomforge/skills/*.md`
   relevant to the stack, and any existing `docs/plans/*.md`. If `state.json.design.status`
   is not `NONE`/absent, also read `docs/design/design-guide.md` — UI phases MUST reference
   it (tokens, components, page blueprints, asset paths).
```

New:
```markdown
1. Read `.atomforge/state.json`, `docs/srs.md`, every installed `.atomforge/skills/*.md`
   relevant to the stack, and any existing `docs/plans/*.md`. If `state.json.design.status`
   is not `NONE`/absent, also read `docs/design/design-guide.md` — UI phases MUST reference
   it (tokens, components, page blueprints, asset paths). If `state.json.dbSchema.status` is
   not `NONE`/absent, also read `docs/db-schema.md` — phase items touching persistence MUST
   reference its table/column definitions by name. Read every `docs/guardrails/*.md` present —
   phase items touching a covered domain MUST comply with its rules.
```

- [ ] **Step 2: Edit `create-atoms.md` step 1**

Old:
```markdown
1. Read `.atomforge/state.json`, the phase plan, `docs/srs.md`, relevant skill files, and —
   for existing codebases — the actual source files the atoms will touch. An atom written
   against imagined code is a defect. If `state.json.design.status` is not `NONE`/absent,
   also read `docs/design/design-guide.md`: UI atoms reference design tokens by name, use
   the guide's components/page blueprints, and include explicit asset copy steps in their
   file lists and code (e.g. `docs/design/assets/logo/logo.svg` → `public/logo.svg`).
   Once the guide is READY, a hardcoded visual value not traceable to it is a review
   finding (MEDIUM).
```

New:
```markdown
1. Read `.atomforge/state.json`, the phase plan, `docs/srs.md`, relevant skill files, and —
   for existing codebases — the actual source files the atoms will touch. An atom written
   against imagined code is a defect. If `state.json.design.status` is not `NONE`/absent,
   also read `docs/design/design-guide.md`: UI atoms reference design tokens by name, use
   the guide's components/page blueprints, and include explicit asset copy steps in their
   file lists and code (e.g. `docs/design/assets/logo/logo.svg` → `public/logo.svg`).
   Once the guide is READY, a hardcoded visual value not traceable to it is a review
   finding (MEDIUM). If `state.json.dbSchema.status` is not `NONE`/absent, also read
   `docs/db-schema.md`: atoms touching persistence source table/column definitions from it
   by name — once READY, drift is a review finding (MEDIUM). Read every
   `docs/guardrails/*.md` present — atoms touching a covered domain MUST comply, no
   exceptions (binding MUST, not advisory).
```

- [ ] **Step 3: Edit `review.md` deep-dive checklist**

Old:
```markdown
   - Design fidelity (UI atoms, when `state.json.design.status` is `READY`): every visual
     value and asset path traces to `docs/design/design-guide.md`; drift (hardcoded
     colors/fonts, wrong asset paths, ignored components) → MEDIUM finding.
```

New:
```markdown
   - Design fidelity (UI atoms, when `state.json.design.status` is `READY`): every visual
     value and asset path traces to `docs/design/design-guide.md`; drift (hardcoded
     colors/fonts, wrong asset paths, ignored components) → MEDIUM finding.
   - Schema fidelity (persistence-touching atoms, when `state.json.dbSchema.status` is
     `READY`): every table/column referenced traces to `docs/db-schema.md`; drift → MEDIUM
     finding.
   - Guardrails compliance: any rule in `docs/guardrails/*.md` covering this atom's domain is
     a binding MUST; a violation is a HIGH finding (same severity class as correctness/
     security, since these are explicit project constraints, not style preferences).
```

- [ ] **Step 4: Verify all three files mention the new sources**

Run: `grep -l "db-schema\|guardrails" atomforge/commands/create-plan.md atomforge/commands/create-atoms.md atomforge/commands/review.md`
Expected: all three file paths printed.

- [ ] **Step 5: Commit**

```bash
git add atomforge/commands/create-plan.md atomforge/commands/create-atoms.md atomforge/commands/review.md
git commit -m "feat(atomforge): create-plan/create-atoms/review read db-schema and guardrails"
```

---

### Task 9: `commands/status.md` — report PRD/db-schema/guardrails

**Files:**
- Modify: `atomforge/commands/status.md`

- [ ] **Step 1: Edit the report list (step 2)**

Old:
```markdown
2. Report, concisely:
   - SRS: status (NONE / IN-PROGRESS / READY)
   - Design guide: status (NONE / IN-PROGRESS / READY) — omit if absent/NONE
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
   - Findings: any `OPEN` HIGH findings (these block validate/commit)
   - Last commits
```

- [ ] **Step 2: Verify**

Run: `grep -c "PRDs:\|DB schema:\|Guardrails:" atomforge/commands/status.md`
Expected: `3`.

- [ ] **Step 3: Commit**

```bash
git add atomforge/commands/status.md
git commit -m "feat(atomforge): status reports PRD/db-schema/guardrails"
```

---

### Task 10: `core/master-instructions.md` — state model, pipeline, gate matrix

**Files:**
- Modify: `atomforge/core/master-instructions.md`

- [ ] **Step 1: Edit §2 State Model — add the new state.json fields to the example**

Old:
```markdown
  "srs": { "file": "docs/srs.md", "status": "READY" },
  "design": { "file": "docs/design/design-guide.md", "status": "IN-PROGRESS",
    "sources": ["claude.ai-design-export", "logo-file"] },
  "plans": {
```

New:
```markdown
  "srs": { "file": "docs/srs.md", "status": "READY" },
  "design": { "file": "docs/design/design-guide.md", "status": "IN-PROGRESS",
    "sources": ["claude.ai-design-export", "logo-file"] },
  "nextPrd": 3,
  "prds": {
    "prd-01-core-product": { "status": "READY", "file": "docs/prd/prd-01-core-product.md" }
  },
  "dbSchema": { "file": "docs/db-schema.md", "status": "IN-PROGRESS" },
  "guardrails": { "folder": "docs/guardrails/", "files": ["auth.md"] },
  "plans": {
```

- [ ] **Step 2: Edit §2 bullet list documenting status vocab**

Old:
```markdown
- `srs.status` ∈ `NONE | IN-PROGRESS | READY`.
- `design.status` ∈ `NONE | IN-PROGRESS | READY` — written by `capture-design`. Absent or
  `NONE` = the project has no design guide; nothing downstream changes.
```

New:
```markdown
- `srs.status` ∈ `NONE | IN-PROGRESS | READY`.
- `design.status` ∈ `NONE | IN-PROGRESS | READY` — written by `capture-design`. Absent or
  `NONE` = the project has no design guide; nothing downstream changes.
- `prds[...].status` ∈ `IN-PROGRESS | READY` — one entry per initiative, written by
  `create-prd` and merged by `specify`.
- `dbSchema.status` ∈ `NONE | IN-PROGRESS | READY` — absent/`NONE` = no cumulative schema doc
  yet; nothing downstream changes.
- `guardrails.files` — presence only, no status. Absent/empty = no binding project rules yet.
```

- [ ] **Step 3: Edit §3 Pipeline diagram — add the create-prd branch**

Old:
```markdown
```
setup (BOOTSTRAP.md)
  ├─ capture-design <export|zip|mocks|assets|text> ──► docs/design/design-guide.md
  │    (optional, any time; re-runnable) └─ mark-ready design ──► [READY]
  └─ specify <source> ──► docs/srs.md [IN-PROGRESS]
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
  └─ specify <source | prd-NN> ──► docs/srs.md [IN-PROGRESS]
```
```

- [ ] **Step 4: Edit §4 Gate Matrix table**

Old:
```markdown
| Command | Requires |
|---|---|
| specify | setup complete |
| capture-design | setup complete (independent of the SRS) |
```

New:
```markdown
| Command | Requires |
|---|---|
| specify | setup complete |
| create-prd | setup complete (independent of the SRS) |
| capture-design | setup complete (independent of the SRS) |
```

- [ ] **Step 5: Add the advisory rules after the existing design-guide advisory rule**

Old:
```markdown
**Design guide (advisory, binding once READY):** if `design.status` is `READY`, any plan or
atom that touches UI MUST source visual values (colors, fonts, spacing, radii, shadows) and
asset paths from `docs/design/design-guide.md`. A hardcoded visual value or asset not
traceable to the guide is a review finding (MEDIUM). Assets are copied from
`docs/design/assets/` into the app tree only by `implement`. Projects without a design guide
are unaffected.
```

New:
```markdown
**Design guide (advisory, binding once READY):** if `design.status` is `READY`, any plan or
atom that touches UI MUST source visual values (colors, fonts, spacing, radii, shadows) and
asset paths from `docs/design/design-guide.md`. A hardcoded visual value or asset not
traceable to the guide is a review finding (MEDIUM). Assets are copied from
`docs/design/assets/` into the app tree only by `implement`. Projects without a design guide
are unaffected.

**DB schema (advisory, binding once READY):** if `dbSchema.status` is `READY`, any plan or
atom that touches persistence MUST source table/column definitions from `docs/db-schema.md`.
Drift is a review finding (MEDIUM). Projects without a db-schema doc are unaffected.

**Guardrails (always binding when present):** every file under `docs/guardrails/` is a
binding MUST on `create-plan`, `create-atoms`, and `review` for its domain — no READY gate,
no advisory softening. A violation is a HIGH finding. Absent/empty guardrails folder = no
constraint added.
```

- [ ] **Step 6: Verify**

Run: `grep -c "nextPrd\|dbSchema\|guardrails" atomforge/core/master-instructions.md`
Expected: `>= 6`.

- [ ] **Step 7: Commit**

```bash
git add atomforge/core/master-instructions.md
git commit -m "feat(atomforge): master-instructions cover prd/db-schema/guardrails"
```

---

### Task 11: `core/claude-template.md` — router entry

**Files:**
- Modify: `atomforge/core/claude-template.md`

- [ ] **Step 1: Add create-prd to the Commands table**

Old:
```markdown
| `specify <source>` | Build `docs/srs.md` from requirement.md / any input | setup done |
| `capture-design <path\|zip\|files\|text>` | Design export/mocks/assets/notes → `docs/design/` guide + assets | setup done |
```

New:
```markdown
| `specify <source \| prd-NN>` | Build `docs/srs.md` from requirement.md / any input / a READY PRD | setup done |
| `create-prd <initiative>` | Product framing per initiative → `docs/prd/prd-NN-*.md` (usable anytime) | setup done |
| `capture-design <path\|zip\|files\|text>` | Design export/mocks/assets/notes → `docs/design/` guide + assets (also routes to PRD/db-schema/guardrails) | setup done |
```

- [ ] **Step 2: Add the new paths to "Where Everything Lives"**

Old:
```markdown
| `.atomforge/blueprints/` | srs / design-guide / adr / plan / atom / finding templates |
| `.atomforge/skills/` | Stack rules — read before touching that stack (below) |
| `docs/srs.md` | Requirements (WHAT/WHY) |
| `docs/design/` | Design guide + canonical asset store (`design-guide.md`, `assets/`) |
```

New:
```markdown
| `.atomforge/blueprints/` | srs / prd / db-schema / guardrails / design-guide / adr / plan / atom / finding templates |
| `.atomforge/skills/` | Stack rules — read before touching that stack (below) |
| `docs/srs.md` | Requirements (WHAT/WHY) |
| `docs/prd/prd-NN-*.md` | Product framing per major initiative (upstream of the SRS) |
| `docs/db-schema.md` | Cumulative database schema (once a project has one) |
| `docs/guardrails/*.md` | Project-specific binding rules, by domain (once a project has any) |
| `docs/design/` | Design guide + canonical asset store (`design-guide.md`, `assets/`) |
```

- [ ] **Step 3: Verify**

Run: `grep -c "create-prd\|db-schema\|guardrails" atomforge/core/claude-template.md`
Expected: `>= 4`.

- [ ] **Step 4: Commit**

```bash
git add atomforge/core/claude-template.md
git commit -m "feat(atomforge): claude-template router lists create-prd and new doc paths"
```

---

### Task 12: `BOOTSTRAP.md`, `bootstrap.sh`, `bootstrap.ps1` — new dirs/copies/counts

**Files:**
- Modify: `atomforge/BOOTSTRAP.md`
- Modify: `atomforge/bootstrap.sh`
- Modify: `atomforge/bootstrap.ps1`

- [ ] **Step 1: Edit `BOOTSTRAP.md` §2 target structure**

Old:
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

- [ ] **Step 2: Edit `BOOTSTRAP.md` §3 copy table**

Old:
```markdown
| `templates/design-guide-blueprint.md` | `.atomforge/blueprints/design-guide-blueprint.md` |
| `commands/*.md` (all) | `.atomforge/commands/` |
```

New:
```markdown
| `templates/design-guide-blueprint.md` | `.atomforge/blueprints/design-guide-blueprint.md` |
| `templates/prd-blueprint.md` | `.atomforge/blueprints/prd-blueprint.md` |
| `templates/db-schema-blueprint.md` | `.atomforge/blueprints/db-schema-blueprint.md` |
| `templates/guardrails-blueprint.md` | `.atomforge/blueprints/guardrails-blueprint.md` |
| `commands/*.md` (all) | `.atomforge/commands/` |
```

- [ ] **Step 3: Edit `BOOTSTRAP.md` §4 state.json initial content**

Old:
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
  "atoms": {}
}
```

- [ ] **Step 4: Edit `BOOTSTRAP.md` §8 verify checklist**

Old:
```markdown
- [ ] `.atomforge/state.json` exists and parses as JSON
- [ ] `.atomforge/commands/` contains 14 files
- [ ] `.atomforge/blueprints/` contains 6 files
- [ ] `.claude/agents/design-capture.md` exists (Claude Code harness)
- [ ] `CLAUDE.md` contains exactly one `ATOMFORGE:BEGIN` marker
- [ ] `docs/plans/`, `docs/atoms/findings/`, `docs/decisions/`, `docs/design/assets/`,
      `docs/logs/` exist
- [ ] No pre-existing user file was overwritten without a `.bak.<timestamp>` copy
```

New:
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

- [ ] **Step 5: Edit `BOOTSTRAP.md` §9 reported workflow**

Old:
```markdown
```
1. specify <requirement.md | your description>   → drafts docs/srs.md
   capture-design <export|zip|mocks|assets|text> → design guide + assets in docs/design/
                                                   (optional, any time) → mark-ready design
2. brainstorm                                    → iterate on the SRS (repeat freely)
   mark-ready srs                                → lock the SRS
```
```

New:
```markdown
```
1. specify <requirement.md | your description | prd-NN> → drafts docs/srs.md
   create-prd <initiative>                             → docs/prd/ (optional, any time)
   capture-design <export|zip|mocks|assets|text>        → design guide + assets in docs/design/
                                                          (also routes to prd/db-schema/guardrails)
                                                          (optional, any time) → mark-ready design
2. brainstorm                                    → iterate on the SRS (repeat freely)
   mark-ready srs                                → lock the SRS
```
```

- [ ] **Step 6: Edit `bootstrap.sh` — BLUEPRINTS list, dirs, counts, workflow summary**

In `bootstrap.sh`, apply these exact edits:

```bash
# 1. BLUEPRINTS list (line 54)
# old: BLUEPRINTS="srs adr plan atom finding design-guide"
# new:
BLUEPRINTS="srs adr plan atom finding design-guide prd db-schema guardrails"
```

```bash
# 2. dry-run summary strings (lines 110-111)
# old:
#   log "  create .atomforge/{blueprints,commands,skills} + .claude/agents + docs/{decisions,design/assets,plans,atoms/findings,logs}"
#   log "  copy 6 blueprints + 14 commands + master-instructions.md + design-capture agent (v$VERSION)"
# new:
  log "  create .atomforge/{blueprints,commands,skills} + .claude/agents + docs/{decisions,design/assets,prd,guardrails,plans,atoms/findings,logs}"
  log "  copy 9 blueprints + 15 commands + master-instructions.md + design-capture agent (v$VERSION)"
```

```bash
# 3. scaffold mkdir -p (lines 119-122)
# old:
#   mkdir -p "$AIA/blueprints" "$AIA/commands" "$AIA/skills" \
#            "$TARGET/.claude/agents" \
#            "$TARGET/docs/decisions" "$TARGET/docs/design/assets" "$TARGET/docs/plans" \
#            "$TARGET/docs/atoms/findings" "$TARGET/docs/logs"
# new:
mkdir -p "$AIA/blueprints" "$AIA/commands" "$AIA/skills" \
         "$TARGET/.claude/agents" \
         "$TARGET/docs/decisions" "$TARGET/docs/design/assets" \
         "$TARGET/docs/prd" "$TARGET/docs/guardrails" "$TARGET/docs/plans" \
         "$TARGET/docs/atoms/findings" "$TARGET/docs/logs"
```

```bash
# 4. state.json heredoc (lines 155-169) — add the new fields
# old:
#   "srs": { "file": "docs/srs.md", "status": "NONE" },
#   "design": { "file": "docs/design/design-guide.md", "status": "NONE", "sources": [] },
#   "plans": {},
#   "nextAtom": 1,
#   "atoms": {}
# new:
  "srs": { "file": "docs/srs.md", "status": "NONE" },
  "design": { "file": "docs/design/design-guide.md", "status": "NONE", "sources": [] },
  "nextPrd": 1,
  "prds": {},
  "dbSchema": { "file": "docs/db-schema.md", "status": "NONE" },
  "guardrails": { "folder": "docs/guardrails/", "files": [] },
  "plans": {},
  "nextAtom": 1,
  "atoms": {}
```

```bash
# 5. workflow summary line (line 238)
# old: log "  workflow: specify -> brainstorm -> mark-ready srs -> define-stack -> create-plan"
# new:
log "  workflow: specify/create-prd -> brainstorm -> mark-ready srs -> define-stack -> create-plan"
```

- [ ] **Step 7: Edit `bootstrap.ps1` — mirror the same five changes**

```powershell
# 1. $Blueprints array (line 25)
# old: $Blueprints = @('srs', 'adr', 'plan', 'atom', 'finding', 'design-guide')
# new:
$Blueprints = @('srs', 'adr', 'plan', 'atom', 'finding', 'design-guide', 'prd', 'db-schema', 'guardrails')
```

```powershell
# 2. dry-run summary strings (lines 86-87)
# old:
#   Log '  create .atomforge\{blueprints,commands,skills} + .claude\agents + docs\{decisions,design\assets,plans,atoms\findings,logs}'
#   Log "  copy $($Blueprints.Count) blueprints + $($CommandFiles.Count) commands + master-instructions.md + design-capture agent (v$Version)"
# new:
  Log '  create .atomforge\{blueprints,commands,skills} + .claude\agents + docs\{decisions,design\assets,prd,guardrails,plans,atoms\findings,logs}'
  Log "  copy $($Blueprints.Count) blueprints + $($CommandFiles.Count) commands + master-instructions.md + design-capture agent (v$Version)"
```

```powershell
# 3. scaffold directory list (lines 95-100)
# old:
#   foreach ($d in @("$Aia\blueprints", "$Aia\commands", "$Aia\skills",
#                    "$Target\.claude\agents",
#                    "$Target\docs\decisions", "$Target\docs\design\assets", "$Target\docs\plans",
#                    "$Target\docs\atoms\findings", "$Target\docs\logs")) {
# new:
foreach ($d in @("$Aia\blueprints", "$Aia\commands", "$Aia\skills",
                 "$Target\.claude\agents",
                 "$Target\docs\decisions", "$Target\docs\design\assets",
                 "$Target\docs\prd", "$Target\docs\guardrails", "$Target\docs\plans",
                 "$Target\docs\atoms\findings", "$Target\docs\logs")) {
```

```powershell
# 4. state.json ordered hashtable (lines 125-131)
# old:
#   [ordered]@{
#     framework = 'atomforge'; version = $Version; setupDate = $Date
#     mode = $null; stack = @(); testRunner = $null
#     srs = [ordered]@{ file = 'docs/srs.md'; status = 'NONE' }
#     design = [ordered]@{ file = 'docs/design/design-guide.md'; status = 'NONE'; sources = @() }
#     plans = @{}; nextAtom = 1; atoms = @{}
#   } | ConvertTo-Json -Depth 5 | Set-Content $StatePath -Encoding UTF8
# new:
  [ordered]@{
    framework = 'atomforge'; version = $Version; setupDate = $Date
    mode = $null; stack = @(); testRunner = $null
    srs = [ordered]@{ file = 'docs/srs.md'; status = 'NONE' }
    design = [ordered]@{ file = 'docs/design/design-guide.md'; status = 'NONE'; sources = @() }
    nextPrd = 1; prds = @{}
    dbSchema = [ordered]@{ file = 'docs/db-schema.md'; status = 'NONE' }
    guardrails = [ordered]@{ folder = 'docs/guardrails/'; files = @() }
    plans = @{}; nextAtom = 1; atoms = @{}
  } | ConvertTo-Json -Depth 5 | Set-Content $StatePath -Encoding UTF8
```

```powershell
# 5. workflow summary line (line 183)
# old: Log '  workflow: specify -> brainstorm -> mark-ready srs -> define-stack -> create-plan'
# new:
Log '  workflow: specify/create-prd -> brainstorm -> mark-ready srs -> define-stack -> create-plan'
```

- [ ] **Step 8: Verify script syntax**

Run: `bash -n atomforge/bootstrap.sh`
Expected: no output, exit code 0.

Run (if pwsh available; skip with a note otherwise): `pwsh -NoProfile -Command "Get-Command -Syntax { . './atomforge/bootstrap.ps1' }" 2>&1 | head -1` or simply visually re-check the edited blocks for balanced braces/quotes.

- [ ] **Step 9: Idempotency smoke test**

```bash
rm -rf /tmp/atomforge-smoke-test-1 && mkdir -p /tmp/atomforge-smoke-test-1
bash atomforge/bootstrap.sh /tmp/atomforge-smoke-test-1 --skills git
test -d /tmp/atomforge-smoke-test-1/docs/prd && test -d /tmp/atomforge-smoke-test-1/docs/guardrails && echo OK
test -f /tmp/atomforge-smoke-test-1/.atomforge/blueprints/prd-blueprint.md && echo OK
jq -e '.nextPrd == 1 and .dbSchema.status == "NONE"' /tmp/atomforge-smoke-test-1/.atomforge/state.json && echo OK
bash atomforge/bootstrap.sh /tmp/atomforge-smoke-test-1 --skills git  # re-run: idempotent
rm -rf /tmp/atomforge-smoke-test-1
```

Expected: three `OK` lines, second bootstrap run completes without error and without altering `state.json`'s existing values.

- [ ] **Step 10: Commit**

```bash
git add atomforge/BOOTSTRAP.md atomforge/bootstrap.sh atomforge/bootstrap.ps1
git commit -m "feat(atomforge): bootstrap installs prd/db-schema/guardrails scaffolding"
```

---

### Task 13: `README.md`, `CHANGELOG.md`, `VERSION` — document the release

**Files:**
- Modify: `atomforge/README.md`
- Modify: `atomforge/CHANGELOG.md`
- Modify: `atomforge/VERSION`

- [ ] **Step 1: Bump `VERSION`**

Old: `1.1.0`
New: `1.2.0`

- [ ] **Step 2: Add a CHANGELOG entry at the top (above the `## 1.1.0` entry)**

```markdown
## 1.2.0 — 2026-07-26 (PRD, DB schema & guardrails)

- **New command `create-prd`** (15th): Socratic product-framing dialogue → `docs/prd/prd-NN-
  <name>.md`, one per major initiative. Independent of SRS status, usable any time.
- **`specify`** now also accepts a READY PRD as input: drafts the SRS if none exists, or
  appends new FR/NFR ids (reopening the SRS if READY) if one does. PRD gets a Merge Log
  back-reference.
- **`capture-design`** routes non-visual content in the same input(s): product/marketing copy
  → PRD, database/data-model info → `docs/db-schema.md`, rules/validation constraints →
  `docs/guardrails/<domain>.md`. All three created via new blueprints on first hit.
- **New cumulative `docs/db-schema.md`**: single source of truth for the schema across
  phases, lockable via `mark-ready db-schema`. Advisory-binding once READY (same pattern as
  the design guide): persistence-touching plans/atoms must source table/column definitions
  from it; drift is a MEDIUM finding.
- **New `docs/guardrails/<domain>.md`**: project-specific binding rules discovered by
  `capture-design`. Living, append-only, never locked — always binding when present (a
  violation is a HIGH finding, same severity class as correctness/security).
- **New blueprints**: `prd-blueprint.md`, `db-schema-blueprint.md`, `guardrails-blueprint.md`
  (7th, 8th, and 9th blueprints, bringing the total to 9).
- **State model**: `state.json` gains `nextPrd`/`prds`, `dbSchema`, `guardrails`.
- Touched: `master-instructions.md` (state model, pipeline, gate matrix, two new advisory/
  binding rules), `mark-ready`, `create-plan`, `create-atoms`, `review`, `status`, `specify`,
  `claude-template.md`, BOOTSTRAP.md + both bootstrap scripts (new dirs `docs/prd/`,
  `docs/guardrails/`; verify counts 15 commands / 9 blueprints).
```

- [ ] **Step 3: Edit `README.md` Framework Layout section**

Old:
```markdown
templates/*-blueprint.md       srs · design-guide · adr · plan · atom · finding blueprints
```

New:
```markdown
templates/*-blueprint.md       srs · prd · db-schema · guardrails · design-guide · adr · plan
                                · atom · finding blueprints
```

- [ ] **Step 4: Edit `README.md` "What lands in a target project" tree**

Old:
```markdown
docs/
├── srs.md                    requirements (WHAT/WHY)
├── design/                   design guide + assets/ (logo, css, images, fonts)
├── decisions/                ADRs, append-only (ADR-0001 = tech stack)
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
```

- [ ] **Step 5: Edit `README.md` Workflow diagram (top of file) to add create-prd**

Old:
```markdown
1  specify <requirement.md | description>   → drafts docs/srs.md
   capture-design <export|zip|mocks|text>   → design guide + assets in docs/design/
                                              (optional, any time) → mark-ready design
```

New:
```markdown
1  specify <requirement.md | description | prd-NN>   → drafts docs/srs.md
   create-prd <initiative>                            → docs/prd/ (optional, any time)
   capture-design <export|zip|mocks|text>              → design guide + assets in docs/design/
                                              (also routes to prd/db-schema/guardrails)
                                              (optional, any time) → mark-ready design
```

- [ ] **Step 6: Verify**

Run: `grep -c "1.2.0" atomforge/VERSION atomforge/CHANGELOG.md`
Expected: both files show at least one match.

- [ ] **Step 7: Commit**

```bash
git add atomforge/README.md atomforge/CHANGELOG.md atomforge/VERSION
git commit -m "docs(atomforge): document 1.2.0 — prd, db-schema, guardrails"
```

---

### Task 14: End-to-end verification walkthrough

**Files:** none (verification only)

- [ ] **Step 1: Fresh-target walkthrough**

```bash
rm -rf /tmp/atomforge-e2e-1 && mkdir -p /tmp/atomforge-e2e-1
bash atomforge/bootstrap.sh /tmp/atomforge-e2e-1 --skills git,typescript,postgres
```

Confirm manually (read the files): `docs/prd/`, `docs/guardrails/`, `.atomforge/blueprints/
{prd,db-schema,guardrails}-blueprint.md`, and `.atomforge/commands/create-prd.md` all exist
in `/tmp/atomforge-e2e-1`.

- [ ] **Step 2: Manual dialogue walkthrough (run as the acting agent, not scripted)**

In `/tmp/atomforge-e2e-1`, using an agent session pointed at that folder with AtomForge
installed: run `create-prd` for a sample initiative through to a drafted
`docs/prd/prd-01-<name>.md`; `mark-ready prd-01`; `specify prd-01-<name>` and confirm it
drafts `docs/srs.md` from the PRD (since no SRS exists yet in this fresh target) and the
PRD's Merge Log gets an entry.

- [ ] **Step 3: Clean up the temp target**

```bash
rm -rf /tmp/atomforge-e2e-1
```

- [ ] **Step 4: No commit for this task** (verification only; if step 2 surfaces a defect,
  fix it in the relevant task's file and re-commit there, then re-run this task).

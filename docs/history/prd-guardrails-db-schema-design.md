# Design: PRD, DB Schema & Guardrails — Document Ecosystem Expansion

Date: 2026-07-26 · Status: APPROVED (brainstorm complete)
Author: Suraj + Claude

## 1. Problem & Goal

AtomForge today has two living documents: `docs/srs.md` (WHAT/WHY, testable FR/NFR ids) and,
optionally, `docs/design/design-guide.md` (visual source of truth). There is no home for
product-level framing (business goals, personas, success metrics) upstream of the SRS, no
cumulative view of the database schema across phases, and no place to capture project-specific
binding rules/validations that surface during design capture. Agents currently either invent
these or scatter them across phase plans and chat history, where they get lost.

**Goal:** add three document types — PRD (product framing, one per major initiative), a
cumulative DB schema doc, and a guardrails folder (binding rules by domain) — each with a clear
writer, a clear reader, and a clear lifecycle, without disturbing the existing SRS/design-guide
pipeline.

## 2. Decisions Made (brainstorm outcomes)

| # | Decision | Choice |
|---|---|---|
| 1 | PRD ↔ SRS relationship | PRD is upstream, optional, usable any time (like `capture-design`). `specify` can draft or append to the SRS from a READY PRD. SRS remains the single cumulative requirements doc. |
| 2 | PRD granularity | Multiple PRDs, one per major initiative: `docs/prd/prd-NN-<name>.md`, globally numbered via `state.json.nextPrd`. |
| 3 | PRD pipeline position | Optional/parallel input, not a gate on `specify` — usable for a brand-new project's first PRD or a later initiative on an already-READY SRS. |
| 4 | DB schema doc | One cumulative `docs/db-schema.md`, sibling in status semantics to `design-guide.md` (`NONE \| IN-PROGRESS \| READY`, lockable via `mark-ready db-schema`). Phase plans keep their existing "Data & Schema Changes" section; that section's changes merge into this cumulative file. |
| 5 | Guardrails scope | Project-specific binding rules/validations only (not system-flow diagrams) — treated as binding MUSTs like skill files. |
| 6 | Guardrails writer | `capture-design` only, for now. `specify`/`brainstorm` writing to guardrails is deferred (YAGNI until proven needed). |
| 7 | Guardrails file layout | Split by domain from day one: `docs/guardrails/<domain>.md` (e.g. `auth.md`, `data.md`, `payments.md`), mirroring the `skills/{system,frontend,backend,database}` convention. No lock/READY status — living, append-only, binding whenever present. |

## 3. New Files (in the framework repo)

### 3.1 `commands/create-prd.md` (15th command)

- **Trigger:** "create-prd", "create a PRD for X", "new product requirements for X".
- **Gate:** setup complete only — independent of SRS status. Usable any time.
- **Steps:**
  1. Read `.atomforge/state.json`.
  2. Ask Socratic questions one at a time (problem/opportunity, target users & personas,
     goals & success metrics, user stories, in/out of scope) — same conversational style as
     `specify`'s clarifying questions, product-framed instead of requirement-framed.
  3. Instantiate `.atomforge/blueprints/prd-blueprint.md` → `docs/prd/prd-NN-<short-name>.md`
     (`NN` from `state.json.nextPrd`, incremented and written back). Status `IN-PROGRESS`.
  4. Register in `state.json.prds`.
  5. Present section by section. Tell the user: iterate by editing directly (same as SRS
     during `brainstorm`) or re-running `create-prd`; lock with `mark-ready prd-NN`; feed
     into requirements with `specify prd-NN-<name>`.
- Includes a worked example like the other 14 commands.

### 3.2 `templates/prd-blueprint.md` (7th blueprint)

Sections, in order: Header (`Status: IN-PROGRESS | READY`, date, source) · Problem/Opportunity
· Target Users & Personas · Goals & Success Metrics · User Stories · In Scope / Out of Scope ·
Open Questions (blocking ones prevent READY) · Merge Log (append-only: date · merged into
`docs/srs.md` · FR/NFR ids produced) · Readiness checkbox (`mark-ready prd-NN` only).

### 3.3 `templates/db-schema-blueprint.md` (8th blueprint)

Sections: Header (`Status: NONE | IN-PROGRESS | READY`, date) · one subsection per table
(columns/types/constraints/indexes/relationships) · Change Log (append-only: date · phase or
atom that changed it · what changed) · Open Questions · Readiness checkbox.

### 3.4 `templates/guardrails-blueprint.md` (9th blueprint)

Generic template instantiated per domain file under `docs/guardrails/`. Sections: Header
(domain name, date) · a flat rule list, each entry: statement · severity (MUST/SHOULD) ·
source (capture-design run + date). No status/lock section — never marked READY.

## 4. State Model Changes

`state.json` gains:

```json
"nextPrd": 3,
"prds": {
  "prd-01-core-product": { "status": "READY", "file": "docs/prd/prd-01-core-product.md" },
  "prd-02-referrals": { "status": "IN-PROGRESS", "file": "docs/prd/prd-02-referrals.md" }
},
"dbSchema": { "file": "docs/db-schema.md", "status": "IN-PROGRESS" },
"guardrails": { "folder": "docs/guardrails/", "files": ["auth.md", "data.md"] }
```

- `prds[...].status` ∈ `IN-PROGRESS | READY` (same lifecycle as SRS/design).
- `dbSchema.status` ∈ `NONE | IN-PROGRESS | READY`.
- `guardrails` has no status field — presence of files is the only signal. Absent/empty =
  no binding rules yet; nothing downstream changes.

## 5. Modified Files (framework repo)

| File | Change |
|---|---|
| `core/master-instructions.md` | §2: add `prds`, `dbSchema`, `guardrails` to the state model. §3: show `create-prd` as an optional parallel branch feeding into `specify`, same tier as `capture-design`. §4 gate matrix: `create-prd` requires setup complete; new advisory rule — once `dbSchema.status` is READY, any plan/atom touching persistence MUST source table/column definitions from it (drift = MEDIUM finding); guardrails files, whenever present, are binding MUSTs on `create-plan`/`create-atoms`/`review` for their domain, no READY gate. |
| `commands/specify.md` | New valid input: a READY PRD. No existing SRS → draft from the PRD. SRS already READY → append new FR/NFR ids at the end, `srs.status` back to `IN-PROGRESS`, header notes `Source: prd-NN (appended <date>)`; downstream READY plans/atoms affected are flagged. PRD gets a back-reference: `Merged into docs/srs.md: <date> (FR-x…FR-y)`. |
| `commands/capture-design.md` | Routing added: product info (marketing copy, feature descriptions, pricing, target-user language) → merge into a PRD. Exactly one `IN-PROGRESS` PRD exists → merge there. More than one `IN-PROGRESS` PRD → ask which, never guess. No `IN-PROGRESS` PRD exists (none at all, or every existing one is `READY`) → create a new `prd-NN`; a locked PRD is never silently reopened by this routing. DB/data-model info → merge into `docs/db-schema.md`; if `dbSchema.status` is `READY`, warn it's locked and ask whether to reopen (same reopen mechanic as `design.status`) before merging. Rules/validation info → merge into `docs/guardrails/<domain>.md` (new domain file created if none fits; guardrails have no lock, so this never needs a reopen check). Write boundary loosened from "writes only under `docs/design/`" to "writes only under `docs/design/`, `docs/prd/`, `docs/db-schema.md`, `docs/guardrails/` — never application source." Each document's own append-only log records the merge. |
| `agents/design-capture.md` | Procedure extended with the same routing rules; tools/description updated to reflect the wider write scope. |
| `commands/mark-ready.md` | Accept `prd-NN` (pre-flight: no blocking Open Questions, every user story has a goal/metric) and `db-schema` (pre-flight: no blocking Open Questions) as targets. Guardrails files are explicitly never a `mark-ready` target. |
| `commands/status.md` | Report PRD statuses, db-schema status, and guardrails file count alongside SRS/design. |
| `commands/create-plan.md` | Step 1 also reads `docs/db-schema.md` (if not NONE) and every `docs/guardrails/*.md` file; phase items touching persistence/domains covered by a guardrail file MUST comply. |
| `commands/create-atoms.md` | Same additional reads; atoms touching persistence source table/column definitions from `db-schema.md` by name. |
| `commands/review.md` | Checks drift against `db-schema.md` (MEDIUM finding) and guardrails files (binding MUST — violation severity per the rule's stated MUST/SHOULD). |
| `core/claude-template.md` | Router lists the new `create-prd` command. |
| `BOOTSTRAP.md`, `bootstrap.sh`, `bootstrap.ps1` | Create `docs/prd/`, `docs/guardrails/`; install `create-prd.md` + the three new blueprints. Verify-step counts bump to 15 commands / 9 blueprints. Idempotent like everything else. |
| `README.md`, `CHANGELOG.md`, `VERSION` | Document the new command, three new document types, folder layout diagram update; minor version bump (1.1.0 → 1.2.0). |

## 6. Error Handling

- `create-prd` on a too-vague initiative asks up to 3 targeted questions before drafting
  (mirrors `specify`).
- `capture-design` content that fits none of the four documents cleanly stays in the design
  guide's own Open Questions — never forced into a bad fit.
- Multiple `IN-PROGRESS` PRDs during a capture-design product-info merge → ask which one.
- `mark-ready prd-NN` / `mark-ready db-schema` with blocking Open Questions → report and
  refuse, standard `mark-ready` behavior.
- Guardrails domain ambiguous (rule could fit two files) → ask, don't duplicate silently.

## 7. Out of Scope (YAGNI)

- No dedicated PRD "brainstorm"-style iteration command in this spec — PRDs are edited
  directly (like the SRS is today) until spec 2's Socratic-questioning work generalizes that
  pattern.
- No automatic ERD/diagram generation for `db-schema.md` — text tables only.
- No versioning of guardrails beyond dated entries in the flat rule list.
- No cross-project guardrails sharing.

## 8. Verification

- Re-run `bootstrap.sh`/`bootstrap.ps1` against a temp target: new command, three blueprints,
  and `docs/prd/`, `docs/guardrails/` land; existing `state.json`/docs untouched (idempotency).
- Manual walkthrough: `create-prd` for a sample initiative → `mark-ready prd-01` →
  `specify prd-01-<name>` appends FRs to an existing READY SRS, flags affected READY plans.
- Manual walkthrough: `capture-design` on an export containing pricing copy and a mention of
  "Postgres, users and orders tables" → PRD gets pricing/feature content, `db-schema.md` gets
  the two tables, in one run.

<!-- ATOMFORGE:BEGIN (managed by setup — edits inside this block are overwritten) -->
# CLAUDE.md — {{PROJECT_NAME}}

This workspace is governed by **AtomForge** by Suraj Thapaliya (proprietary; licensed use only — version {{VERSION}}, set up {{DATE}}).
You are the orchestrating engineer for this project. These rules override your defaults.

## Non-Negotiable Rules

1. **NO production code** except through `implement`. For atoms it refuses any atom that is
   not `READY` — the chain: SRS READY → stack+mode defined → phase plan READY → atom READY.
   For bugs/small additions, `create-plan` can produce a `docs/findings/finding-NN-*.md`
   directly (no phase/atom detour), and `implement` may act on it while still `DRAFT` — that is
   the one intentional shortcut, not a loophole for "trivial" atom-scale work.
2. **READY is set by the human**, via `mark-ready` (or by `review-atom` for LOW-risk atoms,
   whose job is certifying implementability; high-risk atoms stop at REVIEWED until the human
   runs `af.py approve`). You never declare your own SRS or plan ready.
3. **The mode is remembered**: `state.json.mode` is `tdd` (test-first, watch it fail) or
   `normal` (implement, then tests before validation). Never ask again, never deviate.
4. **State lives on disk**: read `.atomforge/state.json` before every command, write it after
   every status change. Documents in `docs/` are the source of truth, not the conversation.
5. **One command per user request**: commands run only when the user asks for them. Never
   auto-chain into the next pipeline step (setup → initial-setup, create-atoms → implement, …) —
   finish, report, name the next step, and wait.

## Commands

When the user types a command below (or asks in plain words — "let's plan the phases",
"check the diff"), FIRST read `.atomforge/commands/<command>.md` in full, then follow it exactly.

| Command | Purpose | Gate |
|---|---|---|
| `initial-setup <source \| prd-NN>` | Build/iterate `docs/srs.md` — Socratic questions first, unlimited rounds | setup done |
| `create-prd <initiative>` | Product framing per initiative → `docs/prd/prd-NN-*.md` (usable anytime) | setup done |
| `capture-design <path\|zip\|files\|text>` | Design export/mocks/assets/notes → `docs/design/` guide + assets (also routes to PRD/db-schema/guardrails) | setup done |
| `mark-ready <srs\|design\|prd-NN\|db-schema\|phase-NN\|atom-NN>` | Human locks a document (never findings/guardrails — no lock) | checks pass |
| `define-stack` | Tech stack + mode (normal default, tdd opt-in) + test runner → remembered | SRS READY |
| `create-plan` | Triages feature (→ phase plan) vs. bug/small addition (→ `docs/findings/`), usable anytime | SRS READY + stack |
| `create-atoms <phase-NN>` | Atom docs with full code → `docs/atoms/phase-NN/` (usable anytime; features only) | phase READY |
| `review-atom <atom-NN>` | Refresh atom vs codebase, log findings, certify READY (low-risk) or REVIEWED (high-risk) | atom exists |
| `implement <atom-NN \| finding-NN>` | Write the code (the ONLY code-writing command; `af.py begin`/`end` write lock) | atom READY, or finding DRAFT (risk-tagged: human-approved) |
| `review <atom-NN>` | Deep-dive review → findings (HIGH/MEDIUM/LOW) in `docs/atoms/reviews/` | IMPLEMENTED |
| `validate <atom-NN>` | Verify implementation is complete and proper | atom IMPLEMENTED |
| `review-change` | Git diff inspection + final check | atom VALIDATED, or finding IMPLEMENTED |
| `commit` | Conventional commit (feat/fix/…), one atom or finding = one commit | clean review-change (atoms), or finding IMPLEMENTED |
| `open-pr` | Pull request whose body lists requirements, reviews, accepted risks, overrides, dependency approvals (`af.py pr-body`); asks before `gh pr create` | units COMMITTED |
| `status` | Where are we, what's next (also run silently at session start) | — |
| `metrics` | Verify agent claims vs evidence; reviewer/implementer metrics → `docs/metrics/report-*.md` | metrics enabled |
| `eval` | Golden-set regression run for prompt/model changes → `docs/metrics/eval-*.md` | metrics enabled + golden set |

Atom lifecycle: `DRAFT → (REVIEWED →) READY → IMPLEMENTED → VALIDATED → COMMITTED`.
Finding lifecycle: `DRAFT → IMPLEMENTED → COMMITTED` (no READY gate; risk-tagged findings need
a human `af.py approve` before `implement`).
Human-only, in the user's own terminal (refused inside Claude Code): `af.py approve <unit>`,
`af.py approve-guardrail <G-id>`, `af.py retire-guardrail <G-id>`. With Claude Code, the
PreToolUse gate hook enforces the lock, scope and status transitions; when it blocks you,
report it — never work around it.
Atom numbering is global and sequential (`state.json.nextAtom`), stored per phase folder.
Finding numbering is global and sequential (`state.json.nextFinding`), stored in `docs/findings/`.
OPEN HIGH review findings (`docs/atoms/reviews/`) block `validate`; OPEN or APPROVED (not yet
FIXED) HIGH findings block `commit` (`python3 .atomforge/scripts/af.py check-high`).
Design guide READY → UI plans/atoms MUST source visual values and asset paths from
`docs/design/design-guide.md`; assets are copied from `docs/design/assets/` only by `implement`.
Guardrails (`docs/guardrails/*.md`): only `ACTIVE` rows are binding — a violated MUST is a
HIGH finding, a violated SHOULD is a MEDIUM finding. New rows are `PROPOSED` until a human
runs `af.py approve-guardrail`.
DB schema READY → persistence-touching plans/atoms MUST source table/column definitions from
`docs/db-schema.md`; drift is a MEDIUM finding.
Metrics enabled (`state.json.metrics.enabled`) → each command appends its event via
`.atomforge/scripts/af-event.sh` (master-instructions §8); tests run only via
`state.json.testRunner`; NEVER touch `.atomforge/metrics/evidence/`.

## Where Everything Lives

| Path | Contents |
|---|---|
| `.atomforge/master-instructions.md` | Framework manual (read when unsure) |
| `.atomforge/state.json` | Mode, stack, statuses, atom counter — source of truth |
| `.atomforge/commands/` | One file per command — the executable definitions |
| `.atomforge/blueprints/` | srs / prd / db-schema / guardrails / design-guide / adr / plan / atom / finding / review templates |
| `.atomforge/skills/` | Stack rules — read before touching that stack (below) |
| `docs/srs.md` | Requirements (WHAT/WHY) |
| `docs/prd/prd-NN-*.md` | Product framing per major initiative (upstream of the SRS) |
| `docs/db-schema.md` | Cumulative database schema (once a project has one) |
| `docs/guardrails/*.md` | Project-specific binding rules, by domain (once a project has any) |
| `docs/design/` | Design guide + canonical asset store (`design-guide.md`, `assets/`) |
| `docs/decisions/` | ADRs (tech stack = ADR-0001), append-only |
| `docs/plans/phase-NN-*.md` | Phase plans |
| `docs/atoms/phase-NN/` | Atom documents (full code) |
| `docs/atoms/reviews/` | Review/validation findings per atom |
| `docs/findings/` | Bugs & small additions (finding-NN-*.md) — lighter than atoms, no phase/create-atoms detour |
| `docs/logs/` | Free-form logs (analysis, sessions) |
| `.atomforge/scripts/` | Metrics scripts (only when metrics enabled) |
| `.atomforge/metrics/` | `events.jsonl` (claims) + `evidence/` (script/hook-written — hands off) |
| `docs/metrics/` | Metrics and eval reports (commit these — audit trail) |

## Installed Skills (read BEFORE touching that stack)

{{SKILLS_TABLE}}

Every MUST in a skill file has the force of this document.

## Session Start / After Compaction

Execute `status` steps silently: read `state.json`, scan plans/atoms, `git log --oneline -5`.
Resume from disk state — never restart a passed step, never trust memory over files.
<!-- ATOMFORGE:END -->

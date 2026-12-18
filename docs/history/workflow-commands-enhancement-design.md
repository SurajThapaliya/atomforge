# Design: Workflow Commands Enhancement — initial-setup, create-plan, findings, TDD-default, AI-harness bootstrap

Date: 2026-07-26 · Status: APPROVED (brainstorm complete)
Author: Suraj + Claude

## 1. Problem & Goal

AtomForge's command set has grown organically: `specify` drafts the SRS, `brainstorm` iterates
on it afterward — two commands for what is really one activity (arrive at a solid SRS through
dialogue). `create-plan` is documented as "usable at any point of development" but has no actual
mechanism for firming up an ad-hoc new feature or bug through questions; it just reads state and
writes a plan. There's no lightweight path for a bug fix or small addition — everything routes
through the full phase → atom pipeline, which is overkill for a one-file fix. `define-stack`
requires an explicit TDD/normal choice every time, defaulting to neither. And a Claude Code user
who sets up AtomForge gets `.claude/agents/design-capture.md` installed as a real subagent, but
the 14 command files never reach a location Claude Code treats as slash commands.

**Goal:** merge `specify`+`brainstorm` into one Socratic `initial-setup` command; make
`create-plan` genuinely reusable mid-project — triaging feature-vs-bug and asking clarifying
questions before committing to a plan, in the spirit of `superpowers:brainstorming`; add a
lightweight `docs/findings/` path for bugs/small additions that skips the phase/atom ceremony
but keeps full traceability to atoms when related; default TDD off; and let Claude Code users
get AtomForge's commands as real slash commands.

## 2. Decisions Made (brainstorm outcomes)

| # | Decision | Choice |
|---|---|---|
| 1 | `specify`+`brainstorm` | Merged into one command, `initial-setup`. Socratic questions FIRST (purpose, actors, success criteria, scope), then draft/update `docs/srs.md`. Repeatable for unlimited rounds, same as `brainstorm` today. Old commands deleted; existing targets get them removed (backed up) and `initial-setup.md` added on the next bootstrap re-run. |
| 2 | `create-plan` triage | Every invocation opens with an explicit question: feature (own phase) vs. bug/small addition (finding). No silent inference. |
| 3 | `create-plan` Socratic mode | For scope not already covered by existing FR/NFR ids, ask one question at a time (purpose, constraints, edge cases, 2-3 approaches with trade-offs) before writing anything — mirrors `superpowers:brainstorming`'s discipline. |
| 4 | SRS updates from `create-plan` | `create-plan` appends new FR/NFR ids to `docs/srs.md` itself (reopening it if READY, flagging affected READY plans/atoms) as part of scoping a new feature — no separate trip through `initial-setup` required. |
| 5 | Findings lifecycle | Lighter than atoms: `DRAFT → IMPLEMENTED → COMMITTED`, no `READY` gate. `implement` can act on a `DRAFT` finding directly. `review`/`validate`/`review-change` remain optional, not required. |
| 6 | Findings escalation | If a "bug/small addition" turns out to need multiple independently-testable pieces or touches many unrelated files, `create-plan` stops mid-questioning and offers to escalate to a phase/atoms instead — detected heuristically during the Socratic dialogue, not a hard file-count rule. |
| 7 | Naming collision | Existing review-output findings (`docs/atoms/findings/`) renamed to `docs/atoms/reviews/` (blueprint: `review-blueprint.md`). The freed name `finding-blueprint.md` + `docs/findings/` go to the new bug/small-addition work-item concept. |
| 8 | Atom cross-reference | A finding related to existing atom work records `Related Atom: atom-NN` in its own header; that atom's document gets a matching `Related Findings: finding-NN` backlink. Always both directions. |
| 9 | TDD default | `state.json.mode` defaults to `"normal"` unless the user explicitly requests TDD in the same `define-stack` invocation (e.g. "define-stack tdd"). No more open-ended either/or question every time. |
| 10 | AI-harness bootstrap question | Setup gains a second (still only two total) question: which AI agent/harness. Answering Claude Code copies `commands/*.md` into `TARGET/.claude/commands/` too (verbatim, idempotent, backed up), so AtomForge's commands become real slash commands. Other harnesses: unchanged (no such copy, they can't use it anyway). |

## 3. New/Replaced Command: `initial-setup`

Replaces `commands/specify.md` and `commands/brainstorm.md`.

- **Trigger:** "initial-setup", "let's start requirements", "specify \<source\>" (kept as an
  alias trigger phrase). **Gate:** setup complete. **Output:** `docs/srs.md`.
- **First run (no SRS yet):** read any source the user points to (file/description). Socratic
  loop ONE question at a time (purpose, actors, success criteria, scope) — like
  `superpowers:brainstorming` — before drafting. Then instantiate `srs-blueprint.md` →
  `docs/srs.md`, `Status: IN-PROGRESS`.
- **Later runs (SRS exists):** same Socratic loop, editing the existing document directly.
  Absorbs everything `brainstorm` did: unlimited rounds, retired requirements
  `~~struck through~~ (removed <date>)`, new FR/NFR ids appended (never renumbered).
- **Reopening a READY SRS:** only on explicit user request; sets `IN-PROGRESS`, flags affected
  READY plans/atoms for re-review — unchanged rule.
- Design-material redirect (point to `capture-design` for visual content) carries over
  unchanged from `specify`.
- Never sets `READY` itself — `mark-ready srs` is the only lock, as today.

## 4. `create-plan` Overhaul

Every invocation opens with an explicit triage question: *"Is this substantial enough for its
own phase (multiple atoms), or a quick bug/small addition?"*

### Path 1 — Feature (phase plan)

1. If the request isn't already covered by existing FR/NFR ids, ask one question at a time
   (purpose, constraints, edge cases, trade-offs between 2-3 approaches) until scope is solid.
2. Append new `FR-#`/`NFR-#` ids to `docs/srs.md` (reopening it if `READY`, flagging affected
   READY plans/atoms — the standard reopen rule).
3. Proceed as today: instantiate `plan-blueprint.md` → `docs/plans/phase-NN-*.md`, every item
   traces to an FR/NFR, register in `state.json.plans`.

### Path 2 — Bug/small addition (finding)

1. Lighter Socratic pass (typically 1-3 questions: what's broken/needed, where, how do we know
   it's fixed).
2. **Escalation check, ongoing during questioning:** if it looks like it actually needs
   multiple independently-testable pieces or spans many unrelated files, stop and ask:
   *"This looks bigger than a quick finding — scope it as a phase instead?"* User confirms
   escalation (switch to Path 1, carrying over anything already discussed) or insists on
   keeping it as a finding.
3. Instantiate `.atomforge/blueprints/finding-blueprint.md` →
   `docs/findings/finding-NN-<short-name>.md` (`NN` from `state.json.nextFinding`, incremented
   and written back). Contents: description, root cause/rationale, exact files touched,
   COMPLETE code (test + implementation, honoring `state.json.mode` same as atoms),
   verification steps.
4. Status lifecycle: `DRAFT → IMPLEMENTED → COMMITTED` — no `READY` gate.
5. **Related atom (optional):** if the finding concerns existing atom work, header field
   `Related Atom: atom-NN`; that atom's document gets a matching `Related Findings: finding-NN`
   backlink.
6. Register in `state.json.findings`.

### Downstream command changes

`implement`, `review`, `validate`, `review-change`, `commit` all accept `finding-NN` as a valid
target alongside `atom-NN`. `implement`'s gate is relaxed for findings: `DRAFT` is sufficient
(vs. atoms needing `READY`). `review`/`validate`/`review-change` remain available on a finding
if extra scrutiny is wanted, never required for `commit`.

## 5. TDD Default-Off

`define-stack` mode selection no longer asks by default. `state.json.mode` defaults to
`"normal"` unless the user explicitly requests TDD in the same invocation (e.g.
"define-stack tdd", "define-stack --tdd", "use TDD for this project"). When not requested,
`define-stack` states the default and moves on: *"Mode: normal (default) — say `define-stack
tdd` before this to opt into test-first."* Changing mode later still requires a superseding ADR
+ explicit confirmation — unchanged.

## 6. AI-Harness Bootstrap Question

`BOOTSTRAP.md` §1 gains a second (still only two total) setup question: *"Which AI agent/
harness are you using? (Claude Code, other)"*

- **Claude Code:** in addition to `.atomforge/commands/`, copy every `commands/*.md` verbatim
  into `TARGET/.claude/commands/` too — idempotent, backed up like every other copy — so
  `/initial-setup`, `/create-plan`, `/implement`, etc. become real Claude Code slash commands.
- **Other harness:** unchanged, no `.claude/commands/` copy.
- **Scripted install:** `bootstrap.sh`/`bootstrap.ps1` gain a matching `--harness claude` flag
  (mirrors the existing `--skills` flag). Omitted = no `.claude/commands/` copy.

## 7. State Model Changes

```json
"nextFinding": 4,
"findings": {
  "finding-01-null-check-crash": { "status": "COMMITTED",
    "file": "docs/findings/finding-01-null-check-crash.md" },
  "finding-03-export-csv-button": { "status": "DRAFT",
    "file": "docs/findings/finding-03-export-csv-button.md",
    "relatedAtom": "atom-07" }
}
```

- `findings[...].status` ∈ `DRAFT | IMPLEMENTED | COMMITTED` (monotonic, no `READY`).
- `atoms[...].findings` (the review-output path) renamed to `atoms[...].reviews`, now pointing
  at `docs/atoms/reviews/atom-NN-*.md`.

## 8. Renames

| Old | New |
|---|---|
| `docs/atoms/findings/` | `docs/atoms/reviews/` |
| `templates/finding-blueprint.md` (review output) | `templates/review-blueprint.md` |
| `commands/specify.md` + `commands/brainstorm.md` | `commands/initial-setup.md` |

The name `finding-blueprint.md` is freed and reused for the new bug/small-addition blueprint
(header + description/rationale + files + complete code + verification + optional
`Related Atom` field). `atom-blueprint.md` gains a `Related Findings` backlink section.

## 9. Modified Files (framework repo)

| File | Change |
|---|---|
| `core/master-instructions.md` | §2: add `nextFinding`/`findings`, rename `atoms[...].findings`→`.reviews`. §3: `initial-setup` replaces the `specify`→`brainstorm` two-step; `create-plan` shown branching into phase-plan-or-finding. §4 gate matrix: `implement` row splits (atoms need READY, findings need only exist). §5 renamed "Review Findings Protocol" (unchanged content, new paths); new §5b "Findings (Work Items) Protocol" (DRAFT→IMPLEMENTED→COMMITTED, atom-backlink rule). |
| `commands/create-plan.md` | Full rewrite per §4 above. |
| `commands/define-stack.md` | Mode step per §5 above. |
| `commands/implement.md`, `review.md`, `validate.md`, `review-change.md`, `commit.md` | Accept `finding-NN` as a target; `implement` gate relaxed for findings. |
| `commands/mark-ready.md` | Findings folder items explicitly never a target (same as guardrails from spec 1). |
| `commands/status.md` | Report open findings by status; "reviews" replaces "findings" in atom-review reporting. |
| `core/claude-template.md` | Router updated: `initial-setup` replaces `specify`+`brainstorm`. |
| `BOOTSTRAP.md`, `bootstrap.sh`, `bootstrap.ps1` | New `docs/findings/` dir; `docs/atoms/findings/`→`docs/atoms/reviews/` rename; blueprint renames; AI-harness question + conditional `.claude/commands/` copy; upgrade path removes obsolete `specify.md`/`brainstorm.md` from existing targets (backed up). |
| `README.md`, `CHANGELOG.md`, `VERSION` | Net command count: 15 (after spec 1) − `specify` − `brainstorm` + `initial-setup` = 14. Blueprint count 9 (after spec 1) → 10. Minor version bump. |

## 10. Error Handling

- Escalation offer during Path 2 questioning is always offered, never silently forced either
  way — user has final say on finding-vs-phase.
- `implement` on a finding whose `relatedAtom` no longer exists (renamed/removed atom) treats
  the field as informational only — never blocks.
- Existing target projects upgrading: `specify.md`/`brainstorm.md` removed with
  `.bak.<timestamp>`; any in-flight `docs/srs.md` is untouched (files are the source of truth,
  not the command names that produced them).
- `create-plan` Path 1 SRS-append on a project with no SRS at all (shouldn't normally happen
  since `create-plan` gates on SRS READY) — gate is unchanged; this path only appends to an
  *existing* SRS.

## 11. Out of Scope (YAGNI)

- No automatic feature-vs-finding classifier beyond the Socratic triage question.
- No separate "findings brainstorm" command — `create-plan`'s Path 2 dialogue covers it.
- No bulk regeneration of legacy `docs/atoms/findings/` content beyond the straight rename —
  existing content just moves.
- No change to the atom pipeline's own review/validate/commit mechanics — only findings get
  the lighter lifecycle.

## 12. Verification

- Re-run `bootstrap.sh`/`bootstrap.ps1` against a temp target with `--harness claude`: commands
  land in both `.atomforge/commands/` and `.claude/commands/`; without the flag, only
  `.atomforge/commands/`.
- Re-run against a target set up under the old version: `specify.md`/`brainstorm.md` removed
  with backups, `initial-setup.md` added, `docs/atoms/findings/` renamed to
  `docs/atoms/reviews/`, existing `state.json`/docs otherwise untouched.
- Manual walkthrough: `create-plan` triggered for a one-line bug → triage → finding path →
  `docs/findings/finding-01-*.md` → `implement` (no mark-ready needed) → `commit`.
- Manual walkthrough: `create-plan` triggered for a genuinely large ask mid-questioning →
  escalation offer fires → user accepts → produces a phase plan instead.

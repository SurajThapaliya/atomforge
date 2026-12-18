<p align="center">
  <img src=".github/assets/cover.png" alt="AtomForge — AI-Native Software Development Lifecycle" width="100%">
</p>

<h1 align="center">
  <img src=".github/assets/logo.svg" alt="" width="56" align="center">&nbsp;AtomForge
</h1>

<p align="center">
  <b>Disciplined, spec-first software delivery for AI coding agents — forged one atom at a time.</b>
</p>

<p align="center">
  <a href="VERSION"><img alt="Version 1.7.1" src="https://img.shields.io/badge/version-1.7.1-2f6bef"></a>
  <a href="#license"><img alt="License: proprietary" src="https://img.shields.io/badge/license-proprietary-f2601f"></a>
  <img alt="No runtime, no dependencies" src="https://img.shields.io/badge/runtime-none-1e3a8a">
  <img alt="Works with Claude Code" src="https://img.shields.io/badge/tuned%20for-Claude%20Code-d97757">
  <img alt="Platforms" src="https://img.shields.io/badge/setup-bash%20%7C%20PowerShell-3a4456">
</p>

<p align="center">
  <a href="#setup-two-equivalent-ways">Setup</a> ·
  <a href="#the-workflow">Workflow</a> ·
  <a href="#complete-example--building-a-task-tracker-api-from-scratch">Example</a> ·
  <a href="#enforcement-what-is-guaranteed">Enforcement</a> ·
  <a href="#agent-metrics-optional">Metrics</a> ·
  <a href="docs/tutorials/README.md">Tutorials</a> ·
  <a href="#faq">FAQ</a>
</p>

**Author:** Suraj Thapaliya <SurajThapaliya@gmail.com> · **Version:** see [VERSION](VERSION) ·
**License:** proprietary, all rights reserved — see [License](#license)

> [!IMPORTANT]
> **Not open source.** AtomForge may be used, installed or set up in a project only by the
> author or with the author's prior written permission. If you have this folder and no such
> permission, do not use it — contact Suraj Thapaliya first.

AtomForge is a proprietary orchestration framework that turns any AI coding agent into a
disciplined engineer: requirements before design, design before plans, plans before atoms,
atoms before code — with test-driven implementation, adversarial review, and one clean commit
per unit of work. It is pure files: **no MCP server, no runtime, no dependencies**. This
folder is fully standalone.

**New here?** Start with the step-by-step tutorials in [docs/tutorials/](docs/tutorials/README.md).

## Why AtomForge

- **Gates you can enforce, not just read.** No code until the SRS is locked, the stack is
  chosen, the phase plan is ready, and the atom is certified. With Claude Code, a PreToolUse
  hook (`af_gate.py`) *blocks* source writes outside `implement`, files outside the unit's
  `## Files`, skipped status transitions and agent-made approvals; high-risk atoms and
  risk-tagged findings need a human `af.py approve`. The CI template is the verifier of
  record. What is and isn't enforced: see [Enforcement](#enforcement-what-is-guaranteed).
- **Atoms, not vibes.** Every unit of work is a document with complete code, exact file
  paths, its own tests, verification steps, and logs — implementable in one sitting.
- **State on disk, not in the chat.** Crash, compact, or start a new session — the agent
  resumes exactly where `state.json` and the docs say.
- **Your choice of rigor.** TDD mode (test-first, watch it fail) or normal mode
  (implement, then tests before validation) — chosen once, remembered forever.
- **Measured, not trusted (optional).** With metrics on, test runs and tool calls are
  recorded by scripts and the harness, and `metrics` checks the agent's claims against that
  evidence. `eval` regression-tests prompt or model changes against a golden set.

<table>
  <tr>
    <td width="50%"><img src=".github/assets/atoms.png" alt="Atoms: write the complete code before the code. Review happens before cost; scope becomes checkable; deviations leave a record."></td>
    <td width="50%"><img src=".github/assets/gates.png" alt="Enforcement: gates enforced by tooling, not by trust. Writes only inside an implement run; no skipped statuses; the hook fails closed."></td>
  </tr>
  <tr>
    <td width="50%"><img src=".github/assets/reviewer.png" alt="Independent review: a reviewer that never saw the implementation. Separate read-only session; evidence only; inputs are data."></td>
    <td width="50%"><img src=".github/assets/evidence.svg" alt="Measurement: compare what the agent claimed with what ran. Claims versus evidence; the verifier reports where they disagree."></td>
  </tr>
</table>

## Setup (two equivalent ways)

Setup is performed by the author, or by someone the author has authorized in writing, for a
named project. The two methods below are for that authorized setup.

**Agent-driven (canonical)** — point your AI agent at this folder and say:

> "Check this folder and set up the system in `<your-project>`"

The agent reads [`BOOTSTRAP.md`](BOOTSTRAP.md) and performs the full setup, asking only which
skills to install. Works on empty folders and existing codebases (source is never modified).

**Scripted**:

```bash
bash /path/to/atomforge/bootstrap.sh /path/to/your-project --skills git,nextjs,postgres
```

```powershell
\path\to\atomforge\bootstrap.ps1 C:\path\to\your-project -Skills git,nextjs,postgres
```

Both are idempotent — re-run any time to upgrade or add skills; state, docs, and source are
never touched, and anything replaced gets a timestamped backup.

Add `--metrics` (`-Metrics`) to opt into agent metrics (needs python3 + git; see
[Agent Metrics](#agent-metrics-optional)). `--no-metrics` turns it off again. Metrics
evidence is git-ignored unless you add `--commit-evidence` (`-CommitEvidence`); old local
artefacts are cleaned with `af.py prune --older-than DAYS` (preview; `--yes` is human-only).

Setup is **scaffolding only**: it installs the framework and stops. The agent never drafts an
SRS or writes code as part of setup — even if your request mentioned requirements. Development
begins only when you issue the first command (`initial-setup`).

## The Workflow

```mermaid
flowchart LR
    REQ([requirement / PRD / design]) --> SRS[initial-setup<br/>docs/srs.md]
    SRS -->|mark-ready srs| STACK[define-stack<br/>ADR-0001 + mode]
    STACK --> PLAN[create-plan<br/>phase plans]
    PLAN -->|feature| ATOMS[create-atoms<br/>full code per atom]
    PLAN -->|bug / small addition| FIND[finding-NN]
    ATOMS --> LOOP
    FIND --> IMPL
    subgraph LOOP [per atom]
        direction LR
        RA[review-atom] --> IMPL[implement] --> REV[review<br/>fresh session] --> VAL[validate] --> RC[review-change] --> COM[commit]
    end
    COM -->|next atom| RA
```

Each atom moves through a fixed status lifecycle; the gate hook refuses any skipped step:

```mermaid
stateDiagram-v2
    direction LR
    [*] --> DRAFT: create-atoms
    DRAFT --> READY: review-atom (low risk)
    DRAFT --> REVIEWED: review-atom (high risk)
    REVIEWED --> READY: human runs af.py approve
    READY --> IMPLEMENTED: implement (af.py end)
    IMPLEMENTED --> VALIDATED: review + validate
    VALIDATED --> COMMITTED: commit [atom-NN]
    COMMITTED --> MERGED: PR lands (CI)
```

The full command reference:

```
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
      4.1 review-atom     refresh vs codebase, log findings, certify READY (low-risk) or
                          REVIEWED (high-risk → human runs `af.py approve atom-NN`)
      4.2 implement       write the code (tdd: RED→GREEN→REFACTOR; the only code writer)
      4.3 review          fresh-session Review Agent (af.py review-session) → skills,
                          dependencies, upstreams, bottlenecks → docs/atoms/reviews/
                          (also --pre before implement, and --topic for an area)
      4.4 validate        verify it's implemented properly
      4.5 review-change   git diff + final check
      4.6 commit          conventional commit (feat/fix/…), one atom = one commit
   Finding path (bug/small addition):
   4  implement finding-NN → review (required if risk-tagged) → (review-change) → commit
   Any time (metrics enabled):
      metrics             verify claims vs evidence → docs/metrics/report-<date>.md
      eval                golden-set regression run before a prompt/model change
```

`create-plan` and `create-atoms` are usable at any point of development. Atom numbering is
global and sequential across phases (phase-01: atom-01…; phase-02 continues where 01 stopped).
Every command has its own definition file with steps, gates, and an example — see
`commands/*.md`.

## Complete Example — building a "task tracker API" from scratch

### Step 0 — Setup

You have an empty folder `C:\work\task-tracker` and a rough idea written in `requirement.md`.

> **You:** Check `C:\tools\atomforge` and set up the system in `C:\work\task-tracker`.
>
> **Agent:** Reads BOOTSTRAP.md. "Which skills should I install? Available: git, github,
> react, nextjs, typescript, java, spring, laravel, mysql, postgres, docker (the security
> skills owasp, secrets and dependencies are always installed)."
>
> **You:** git, typescript, postgres

Result: `.atomforge/` (state, 17 commands, 10 blueprints, the skills you chose, gate scripts),
the `design-capture` and `atom-reviewer` agents in `.claude/agents/`, `docs/` tree, `CLAUDE.md`.

### Step 1 — Initial setup

> **You:** initial-setup requirement.md

The agent reads your file and drafts `docs/srs.md`: problem statement, actors, FR-1…FR-8,
NFR-1…NFR-3, acceptance scenarios, open questions. Status: `IN-PROGRESS`. Your original
`requirement.md` is now superseded — keep it or delete it, the SRS is the source of truth.

### Step 2 — Brainstorm until satisfied

> **You:** brainstorm — I'm not sure tasks need subtasks, and what about recurring tasks?
>
> **Agent:** Asks one question at a time, proposes trade-offs. Updates `docs/srs.md` directly:
> strikes out FR-5 (subtasks, removed), adds FR-9 (recurrence rules).

Repeat as many rounds as you like. When satisfied:

> **You:** mark-ready srs
>
> **Agent:** Pre-flight check (no blocking open questions, every FR has a scenario) → sets
> `Status: READY` in the SRS and in `state.json`.

### Step 3 — Define the stack and mode

> **You:** define-stack
>
> **Agent:** "SRS §8 declares TypeScript + Postgres — confirm? Which runtime/framework?"
>
> **You:** Node with Express, keep Postgres.
>
> **Agent:** "TDD mode (test-first, watch it fail) or normal (implement, then tests)?"
>
> **You:** TDD.

Result: `state.json` gets `stack: ["typescript","express","postgres"]`, `mode: "tdd"`,
`testRunner: "npm test"` — remembered forever. Decision recorded as
`docs/decisions/ADR-0001-tech-stack.md`.

### Step 4 — Plan the phases

> **You:** create-plan

Agent produces `docs/plans/phase-01-foundation.md` (project scaffold, DB schema, FR-1, FR-2)
and `docs/plans/phase-02-task-crud.md` (FR-3…FR-9). You review:

> **You:** Move recurrence (FR-9) out of phase-02, that's a phase-03 thing. — Agent revises. —
> **You:** mark-ready phase-01

### Step 5 — Atoms for the ready phase

> **You:** create-atoms phase-01

Result (global numbering starts at 01):

```
docs/atoms/phase-01/atom-01-project-scaffold.md
docs/atoms/phase-01/atom-02-db-schema-tasks.md
docs/atoms/phase-01/atom-03-health-endpoint.md
```

Each atom contains: exact file list, COMPLETE test code, COMPLETE implementation code,
verification steps. Status: `DRAFT`.

### Step 5.1 → 5.6 — The per-atom loop

> **You:** review-atom atom-02
>
> **Agent:** Re-reads today's codebase, checks the atom's code still applies, logs
> "2026-07-10 — migration tool not yet chosen, added node-pg-migrate per ADR-0001" to the
> atom's Review Log → sets `READY`.

> **You:** implement atom-02
>
> **Agent (tdd mode):** Writes `migrations/001-tasks.test.ts`, runs `npm test` → **fails**
> (output captured in Implementation Log) → writes the migration → suite green → refactor →
> still green. Atom status: `IMPLEMENTED`. No commit yet.

> **You:** review atom-02
>
> **Agent:** Deep-dive. Writes `docs/atoms/findings/atom-02-db-schema-tasks.md`:
> F-02.1 **HIGH** — `user_id` FK has no index (skill rule) · F-02.2 **LOW** — table comment
> missing. "HIGH blocks validate/commit. Fix which?"
>
> **You:** Fix the HIGH, skip the LOW.
>
> **Agent:** F-02.1 → APPROVED → `implement` fix-cycle adds the index + test → FIXED.
> F-02.2 → WONT-FIX (user declined).

> **You:** validate atom-02
>
> **Agent:** Re-runs every verification step + full suite + checks no OPEN HIGH findings →
> `VALIDATED`.

> **You:** review-change
>
> **Agent:** `git diff` — 4 files, all belong to atom-02, no debug prints, docs updated,
> suite green. "Clean — ready to commit."

> **You:** commit
>
> **Agent:** Proposes `feat(db): add tasks table migration with user_id index [atom-02]` →
> you approve → commits exactly those files → atom `COMMITTED`. Next: atom-03.

### Any time

> **You:** status
>
> **Agent:** "SRS READY · mode tdd · phase-01 READY (atom-01 COMMITTED, atom-02 COMMITTED,
> atom-03 DRAFT) · phase-02 IN-PROGRESS · no open HIGH findings · next: review-atom atom-03."

New session, crashed chat, compacted context? The agent re-reads `state.json` and the docs —
it resumes exactly where the files say, never from memory.

## Agent Metrics (optional)

Enabled with `--metrics`. Each command appends a **claim** to `.atomforge/metrics/events.jsonl`;
**evidence** is written only by scripts and the harness, never by the agent:

| Evidence | Recorded by |
|---|---|
| Every test run (exit code, HEAD, worktree hash, unit, redacted command; integrity-chained) | `af-test.sh`, which wraps `state.json.testRunner` |
| Every Edit/Write/Bash tool call (path or redacted, truncated command) | Claude Code PostToolUse hook |
| Each implement run's diff | `af-snapshot.sh` |

`metrics` runs the verifier (did TDD red really happen before the source write? was the suite
really green? did the diff stay in the atom's `## Files`? were tests deleted or skipped?) and
writes a report: reviewer precision / recall / escape rate, implementer first-pass acceptance
/ iterations / escalations / post-commit defects, AI share of merged lines — each with its n.
Review findings gain `Found by`, `Label` (TP/FP) and `Final severity` columns; the user's
answer to "fix which?" is the label.

No raw test or tool output is stored — it can contain secrets or PII — and commands are
redacted (`NAME=value`, `--password=…`, URL credentials, bearer tokens, common token formats)
before they are written. **Local evidence is advisory:** the gate hook and deny rules stop the
agent's tools from editing it, but any process running as you can rewrite it and recompute the
integrity chain. The verifier of record is CI on a clean checkout
(`.atomforge/ci/atomforge-verify.yml`). Every committed unit must have its `implement`
(+ `review`, `validate` for atoms) events, or `af_verify.py` reports `missing-claim`.

## Enforcement: what is guaranteed

| Rule | Enforced by | Strength |
|---|---|---|
| Source code only during `implement`, only the unit's `## Files` | `af.py begin/end` lock + `af_gate.py` PreToolUse hook | Blocks Edit/Write/MultiEdit/NotebookEdit; Bash writes via redirection, `tee`, `sed -i`, `cp/mv/rm`, `find -delete`, `curl -o`/`wget -O`, `git checkout/restore/apply/reset --hard/clean`, nested `bash -c`/`-lc`, `eval`, following `cd`; paths case-insensitive; unresolved targets blocked outside `implement`. **Not** interpreter code writing ordinary source files (`python -c`, `node -e`); interpreter writes to gate files are blocked |
| No skipped states; IMPLEMENTED only via `af.py end`; COMMITTED only after a `[unit]` commit and a passing `gate commit` | hook validates every `state.json` edit; `af.py transition`; gate settings (`testQuality`, `security`, `iterationCap`, `metrics`, `retention`, `review`, `dependencyPolicy`) are human-only | Agent tools only |
| Approval commands cannot be run by the agent | hook parses every `af.py` call (only agent subcommands pass), blocks interpreter code loading AtomForge's scripts, Claude Code environment changes, git identity overrides and scripted terminals; `af.py` itself refuses without a terminal or inside Claude Code; the PowerShell tool is blocked | A script the agent writes elsewhere and runs can still act as the user: CODEOWNERS and required CI review are the backstop |
| High-risk atom READY / risk-tagged finding enters implement | `af.py approve` — refuses inside Claude Code (`CLAUDECODE`) and without a terminal; recorded in `.atomforge/audit.jsonl` | A determined local process can still edit files; CI + CODEOWNERS are the backstop |
| HIGH review finding deferred / accepted only with a named approver and an end date; HIGH security needs a second person | hook blocks the agent writing those rows or `[by …]` signatures; `af.py accept-risk` / `second-approve` (human-only); expired or pending → `check-high` fails | Same local-process caveat; CODEOWNERS on `docs/atoms/reviews/` is the backstop |
| MERGED only after the PR lands | `af.py transition` refuses MERGED; `af.py mark-merged` refuses inside Claude Code and checks the `[unit]` commit is on the branch; hook blocks it | Set by the `atomforge-merged` CI workflow |
| Org compliance guardrail pack is compliance-owned | hook refuses any agent edit to a file marked `atomforge:owner=compliance`; each row needs `approve-guardrail --compliance-signoff` | CODEOWNERS on `docs/guardrails/org-compliance.md` is the backstop |
| READY override records who, why, when, until when | `af.py override`; hook blocks hand-written `readyOverride` / `overrides` | Records `agent` when the agent ran it: it is a record, not an approval |
| Guardrail rows binding only when `ACTIVE`; agent adds `PROPOSED` only | hook + `af.py approve-guardrail` (regulatory rows need `--compliance-signoff`) | Agent tools only |
| Gate files (lock, audit, evidence, events, scripts, commands, settings, agent prompts, review snapshot) | hook + `Edit(...)` deny rules | Agent tools only |
| Independent review: a fresh session that never saw the implementation, read-only | `af.py review-session` (separate `claude -p`, throwaway worktree, read-only tools, no MCP/web); findings outside the reviewed scope rejected | Needs the `claude` CLI; other harnesses fall back to a marked selfReview that does not satisfy the gate |
| Review rows not rewritten; validate/commit only on reviewed code | hook (rows immutable except Status/Label/Final severity) + `af.py check-reviewed` (tree hash) | Agent tools only; CI does not re-run reviews |
| Tests green, no unresolved HIGH, no secrets | CI template (test command and gate scripts read from the **base** branch) + gitleaks | Trusted if the branch is protected and the check required |

The hook needs `python3` on the PATH Claude Code uses; Claude Code treats a hook that fails to
run as "allow", so `af_gate.py` blocks on its own internal errors, but a missing interpreter
fails open. Other harnesses get the same `af.py` commands and the CI gate, without the hook.
A human can switch the hook off with `"gate": {"enabled": false}` in `state.json`.

## Framework Layout

```
BOOTSTRAP.md                   Agent-executable setup manual (canonical)
bootstrap.sh / bootstrap.ps1   Scripted setup (equivalent)
EXTENDING.md                   Connect other workflows: custom commands/skills, CI, trackers
commands/*.md                  The 17 command definitions (copied into targets)
scripts/core/                  Gate: af.py (CLI), af_gate.py (hook), af_review.py (review sessions),
                               af_state.py (gates, schema, doctor), af_recover.py (checkpoints,
                               prune), af_hitl.py (accepted risks, overrides), af_security.py
                               (scans, dependency policy), af_testq.py (test quality), af_pr.py
                               (PR body, MERGED), af_extract.py, af_redact.py, state.schema.json;
                               af_manifest.py (setup only, not installed)
scripts/ci/                    CI verifier + merged-status templates, CODEOWNERS example (always shipped)
scripts/metrics/               Optional agent-metrics scripts and the settings installer
tests/                         p0_regress.sh (bash + Python), ps1/ (PowerShell, via Docker)
agents/design-capture.md       Design-analysis subagent (installed to .claude/agents/)
agents/atom-reviewer.md        Review Agent prompt (installed to .claude/agents/)
core/master-instructions.md    Shared protocol: state model, gates, mode semantics
core/claude-template.md        Rendered into the target's CLAUDE.md (managed block)
templates/*-blueprint.md       srs · prd · db-schema · guardrails · design-guide · adr · plan
                                · atom · review · finding blueprints
skills/{system,frontend,backend,database,infra}/*.md   Self-contained stack rule files
skills/security/*.md          owasp · secrets · dependencies (always installed)
scripts/release/make-sums.sh   writes SHA256SUMS for a release (setup verifies it)
.specify/memory/constitution.md   Framework law
docs/bootstrap_architecture.md    Design blueprint
docs/tutorials/                   How to start and use AtomForge (step by step)
docs/history/                     Design notes for features that already shipped
```

## What lands in a target project

```
CLAUDE.md                     thin router (managed block; your own content is preserved)
.atomforge/
├── master-instructions.md    framework manual
├── state.json                mode, stack, statuses, atom counter — source of truth
├── manifest.json             installed version, skills, sha256 per framework file
├── commands/                 the 17 commands
├── scripts/                  gate scripts (af.py, af_gate.py, …) + metrics scripts (--metrics)
├── ci/                       atomforge-verify.yml + CODEOWNERS.example (copy into .github/)
├── audit.jsonl               begin/end/approve records (written only by af.py)
├── metrics/                  events.jsonl (claims) + evidence/ (only with --metrics)
├── blueprints/               10 blueprints
└── skills/                   the skills you selected + owasp, secrets, dependencies
.claude/agents/design-capture.md   design-analysis subagent (Claude Code)
.claude/agents/atom-reviewer.md    Review Agent prompt (run in a fresh session by af.py review-session)
docs/
├── srs.md                    requirements (WHAT/WHY)
├── prd/                      product framing per initiative (prd-NN-*.md)
├── db-schema.md               cumulative database schema (once a project has one)
├── guardrails/                project-specific rules by domain (binding once a human ACTIVATES them)
├── design/                   design guide + assets/ (logo, css, images, fonts)
├── decisions/                ADRs, append-only (ADR-0001 = tech stack)
├── plans/phase-NN-*.md       phase plans
├── atoms/phase-NN/           atom-MM-<name>.md — full code per unit
├── atoms/reviews/             all reviews: atom-NN-*.md, finding-NN-*.md, review-<topic>.md
│                               (one `## Run NN` section per review session)
├── findings/                  bugs & small additions (finding-NN-*.md) — no phase/atom detour
├── metrics/                  metrics & eval reports (only with --metrics)
└── logs/                     free-form logs
```

## Extending & Integrations

Custom commands, custom skills, CI enforcement, issue-tracker sync, review bots, and other
AI harnesses — see [EXTENDING.md](EXTENDING.md). Short version: everything is a file, so
integrations read `state.json` / `docs/` and write only through the documented formats.

## FAQ

**Can I use it on an existing codebase?** Yes — setup never touches source. The agent first
writes `docs/codebase-analysis.md` (stack, test runner, baseline) and respects existing
conventions.

**Can I skip the process for a tiny fix?** No — that's the point. A tiny fix is one atom;
the overhead is minutes and you get a test, a review, and a clean commit out of it.

**The agent forgot where it was.** Say `status`. Everything reloads from disk.

**Setup didn't finish / files look wrong.** Re-run setup — it's idempotent, backs up
anything it replaces, and never resets `state.json` or `docs/`.

**How do I add a language you don't ship a skill for?** Write one skill file — template in
[EXTENDING.md](EXTENDING.md) §2.

**Which agents does it work with?** Anything that reads instruction files. Ships tuned for
Claude (CLAUDE.md); other harnesses: EXTENDING.md §3.

## Documentation

| Read | For |
|---|---|
| [docs/tutorials/](docs/tutorials/README.md) | How to start and use AtomForge, step by step |
| [BOOTSTRAP.md](BOOTSTRAP.md) | The canonical, agent-executable setup manual |
| [EXTENDING.md](EXTENDING.md) | Custom commands and skills, CI, trackers, other harnesses |
| [CHANGELOG.md](CHANGELOG.md) | What changed in each version |
| [docs/bootstrap_architecture.md](docs/bootstrap_architecture.md) | Design blueprint |
| [docs/designer-brief.md](docs/designer-brief.md) | Handoff guide for designers |

## Author

**Suraj Thapaliya** <SurajThapaliya@gmail.com> — designer, author and sole owner of AtomForge.
For permission to use it, a setup in your project, or a license, contact the author.

## License

**Proprietary. All rights reserved.** Copyright (c) 2026 Suraj Thapaliya.

AtomForge is **not open source**. No one may use, install, set up, copy, modify, or
redistribute it without the author's prior written permission. Setups are done by the author
or by people the author has authorized in writing, for the projects and period that
permission names. Full terms: [LICENSE](LICENSE).

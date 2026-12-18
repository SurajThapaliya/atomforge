# AtomForge — Bootstrap Architecture Blueprint

Status: Accepted · Version: 1.0.0 (formerly AIAgentic-v2) · Date: 2026-07-10 · Author: Suraj

## 1. Problem

Teams want an AI agent (Claude in VS Code, or any harness) to follow a disciplined software
delivery lifecycle in *any* target folder — empty or an existing codebase — without installing
an MCP server, plugin, or runtime. The only transport is **files**: setup copies instruction
markdown into the target, and a generated `CLAUDE.md` makes the agent adopt it. The framework
folder is fully standalone.

## 2. Design Synthesis (reference repos)

| Source | Paradigm adopted | Where it lives in v2 |
|---|---|---|
| `github/spec-kit` | Constitution as law; strict separation of requirements (SRS) from technical plans | `.specify/memory/constitution.md`, `docs/srs.md` vs `docs/plans/` |
| `obra/superpowers` | Atomic units with complete code and verification; rigid RED-GREEN-REFACTOR; progressive disclosure (small router, deep files on demand) | atoms, `implement` in tdd mode, thin `CLAUDE.md` |
| `ruvnet/ruflo` | Standardized ADRs as living history; file-based state surviving session loss | `docs/decisions/`, `.atomforge/state.json` |

Deliberate rejections: MCP servers, subagent runtimes, telemetry, monolithic CLAUDE.md.

## 3. The Two Halves

```
┌──────────────────────────────┐        ┌──────────────────────────────────────┐
│  FRAMEWORK (standalone)      │        │  TARGET PROJECT (any folder)         │
│  ├── BOOTSTRAP.md ───────────┼─agent─▶│  CLAUDE.md            (router)       │
│  ├── bootstrap.sh/.ps1 ──────┼─script▶│  .atomforge/                         │
│  ├── core/                   │  copy  │  ├── master-instructions.md          │
│  │   ├── master-instr..md ───┼──────▶ │  ├── state.json   (mode/statuses)    │
│  │   └── claude-template.md  │ render │  ├── manifest.json                   │
│  ├── commands/*.md (17) ─────┼──────▶ │  ├── commands/    (17 commands)      │
│  ├── templates/*.md (10) ────┼──────▶ │  ├── blueprints/  (10 blueprints)    │
│  └── skills/**/*.md ─────────┼─select▶│  └── skills/      (chosen only)      │
│                              │        │  docs/                               │
│                              │        │  ├── srs.md   ├── decisions/         │
│                              │        │  ├── plans/   ├── atoms/{phase-NN,   │
│                              │        │  │          reviews}, findings/      │
│                              │        │  └── logs/                           │
└──────────────────────────────┘        └──────────────────────────────────────┘
```

Setup has two equivalent front doors: **BOOTSTRAP.md** (agent executes it with file
operations — canonical) and the **scripts** (automation). Both are idempotent; re-runs
upgrade managed files with timestamped backups and never touch state, docs, or source.

## 4. Instruction Injection Model (four layers)

1. **Router** — `CLAUDE.md` (~90 lines, always loaded): rules, command table, pointers.
2. **Commands** — `.atomforge/commands/<cmd>.md`: read in full before executing that command.
3. **Manual** — `.atomforge/master-instructions.md`: shared protocol, state model, gate matrix.
4. **Skills/Blueprints** — read on demand; binding once read.

## 5. Lifecycle & State

Pipeline (statuses live in `.atomforge/state.json` + `Status:` lines in the documents):

```
initial-setup → docs/srs.md [IN-PROGRESS] → mark-ready srs [READY]
→ define-stack (stack, tdd|normal mode, testRunner — remembered forever, + ADR-0001)
→ create-plan → docs/plans/phase-NN-*.md [IN-PROGRESS] → mark-ready phase-NN [READY]
→ create-atoms → atoms [DRAFT] → review-atom [READY] → implement [IMPLEMENTED]
→ review (findings H/M/L) → validate [VALIDATED] → review-change → commit [COMMITTED]
```

Atom numbering is global-sequential via `state.json.nextAtom`; numbers are never reused.
`create-plan` / `create-atoms` are usable at any point — they extend, never silently rewrite
READY documents. OPEN HIGH findings block validate & commit.

## 6. Setup Contract

Defined normatively in `BOOTSTRAP.md` (the scripts implement the same contract):
create `.atomforge/{blueprints,commands,skills}` + `docs/{decisions,plans,atoms/reviews,logs}`;
copy 10 blueprints, 17 commands, the manual, selected skills, the gate scripts and two agents; write state.json (never clobber)
and manifest.json (always); render CLAUDE.md into a managed marker block preserving any
existing user content; verify with the checklist in BOOTSTRAP.md §8.

## 7. Existing-Codebase Behavior

Setup never touches source code. For a non-empty target, the agent writes
`docs/codebase-analysis.md` (stack, entry points, test runner, baseline suite result,
conventions) and records `testRunner`/`stack` in state.json before any pipeline work.

## 8. Invariants

- A target with only `.atomforge/`, `docs/`, and `CLAUDE.md` is fully self-sufficient.
- Deleting `.atomforge/` and re-running setup reproduces a working install (docs/ survives).
- No generated file references a path inside the framework folder.
- state.json and document `Status:` lines never disagree (documents win on conflict).

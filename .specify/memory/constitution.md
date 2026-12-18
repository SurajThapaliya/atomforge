# AtomForge Constitution

> Immutable law of the framework. Every file, script, and generated artifact MUST comply.
> Amendments require a version bump in `VERSION` and an entry in `CHANGELOG.md`.

## Article I — Zero External Dependencies & Standalone-ness

1. The framework runs with nothing but a filesystem and (optionally) a POSIX shell or
   PowerShell 5.1+. The canonical setup path, `BOOTSTRAP.md`, needs no shell at all — any
   capable AI agent can execute it with file operations alone.
2. No package managers, no network calls, no MCP servers, no binaries. Enforcement and
   metrics scripts may use the Python 3 standard library and git (nothing installed from a
   package index); the markdown workflow itself stays usable without them.
3. This folder is fully standalone: no file in it may reference a path outside it.

## Article II — Absolute Skill & Command Isolation

1. Each skill and each command is a single, self-contained markdown file, fully usable when
   copied alone into a target project. No file references another framework file by path,
   except references to the target's own `.atomforge/` copies.
2. Skills never leak framework paths; they only describe rules for the target technology.
3. Category directories (`system/`, `frontend/`, `backend/`, `database/`) are organizational
   only — they carry no runtime meaning.

## Article III — Highly Descriptive Markdown

1. Every instruction file is written in explicit, low-context, imperative markdown: short
   sentences, concrete commands, exact file paths.
2. No instruction may assume conversational memory. Everything Claude needs must be
   re-derivable from files on disk.
3. Prefer tables and fenced code blocks over prose when specifying rules Claude must parse.
4. Every MUST / MUST NOT is literal. Softening words ("should", "consider", "ideally") are
   forbidden in rule sections. The one exception is the defined severity keyword `SHOULD`
   in guardrail and skill rows (RFC 2119 sense): a violated `SHOULD` is a MEDIUM finding, a
   violated `MUST` a HIGH finding.

## Article IV — File-Based State, Never Memory

1. All orchestration state lives in `.atomforge/state.json` inside the target project;
   document artifacts live in the target's `docs/` tree.
2. Claude MUST read state from disk at the start of every command and write it back after
   every status change. `Status:` lines in documents and state.json must never disagree.
3. Context compaction, session restarts, and new chats are recoverable purely from disk.

## Article V — Readiness Gates Are Hard Gates

1. No production code except through `implement`, and only for an atom that is READY —
   which requires, upstream: SRS READY → stack+mode defined → phase plan READY.
2. READY is granted by the human via `mark-ready` (sole exception: `review-atom` certifies
   atoms, because verifying implementability is its defined job).
3. Claude never marks its own SRS or plan ready.

## Article VI — Disciplined Implementation, Always

1. The project runs in exactly one remembered mode (`state.json.mode`):
   - `tdd`: failing test first (failure captured as evidence) → minimal code → green → refactor.
   - `normal`: implementation first, but the atom's tests MUST exist and pass before `validate`.
2. In both modes: never weaken, skip, or focus tests to force green; code written outside an
   atom is deleted, not adopted.
3. The native test runner of the target stack is the only oracle.

## Article VII — Idempotent Setup

1. Re-running setup (BOOTSTRAP.md or scripts) must never destroy user-modified files:
   managed regions use explicit markers; everything else is backed up before replacement.
2. `manifest.json` records framework version and installed skills; `state.json` and the
   target's `docs/` are never reset by setup.

## Article VIII — Progressive Disclosure

1. The generated `CLAUDE.md` stays small (a router). Command definitions, the manual, and
   skills live in `.atomforge/` and are read on demand — but are binding once read.
2. Never inject the full text of every command and skill into the always-loaded context.

## Article IX — Append-Only History

1. ADRs are never edited once accepted — they are superseded.
2. Findings files only gain runs; removed SRS requirements are struck through, not deleted;
   atom numbers are never reused.

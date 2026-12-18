# Changelog

> Versions from 1.0.0 upward are AtomForge. The two entries at the bottom (`2.1.0`, `2.0.0`)
> are the predecessor AIAgentic-v2, before the rename reset numbering; they are older than 1.0.0
> and are labelled `legacy-aiagentic-*` so tools that sort by semver do not misread them.

## 1.7.1 — 2026-12-17 (license change, cleanup, tutorials)

- **License: proprietary.** AtomForge is no longer open source. The MIT-with-attribution
  license is replaced by a proprietary, all-rights-reserved license held by Suraj Thapaliya
  <SurajThapaliya@gmail.com>. Use, setup and redistribution need the author's prior written
  permission. README, LICENSE, EXTENDING, both bootstrap script headers, the CLAUDE.md
  template and the master instructions carry the new notice; `BOOTSTRAP.md` tells the setup
  agent that setup is licensed.
- **Docs:** `docs/tutorials/` added: install, first project, the per-atom loop, bugs and
  small additions, human approvals, metrics, existing codebases, troubleshooting.
- **Fixes:** `BOOTSTRAP.md` step 8 now expects 17 command files (was 16; `open-pr` was added
  in 1.7.0) and the 13 gate files from step 3 (was "5 gate scripts").
- **Cleanup:** removed tool caches (`.mypy_cache`, `.ruff_cache`, `__pycache__`), macOS
  `.DS_Store` files and an obsolete pre-1.5.0 backup archive; `.gitignore` now ignores the
  lint caches.

## 1.7.0 — 2026-12-14 (P1: CLI + schema, recovery, team safety, HITL records, retention, provenance, security, test quality, compliance pack, merge, self-tests)

Tests: `bash tests/run_all.sh` (doc_lint, hook_contract, p0_regress, p0_review_fixes,
p1_review, p1_core, p1_review_fixes); `--docker` adds PowerShell 7 + sh/ps1 parity and bash 3.2. Details and
rulings: `.future-improvement/08-p1-implementation.md`.

- **CLI + schema (P1-2)**: `af.py gate | transition | next-id | doctor | status --json | context`,
  `state.schema.json`, `transitions.jsonl` (always on). Status changes only via
  `af.py transition`; the hook blocks hand edits of statuses.
- **Recovery (P1-9)**: `af.py begin` checkpoints (`refs/af/<unit>/run-N` + file snapshot),
  `af.py rollback`, iteration cap → `BLOCKED`, human `unblock` / `repair`.
- **Teams and branches (P1-8)**: branch-safe ids (`next-id --branch-safe`), `af.py rebuild`
  (human; `--preview` for the agent), `.gitattributes` union merge for the append-only logs.
- **HITL records (P1-13)**: `af.py accept-risk` (human; reason + expiry, signed into the row),
  `af.py second-approve` for HIGH security findings, `af.py override` records READY
  overrides with who/why/when/expiry; expired or pending acceptances block again; `status`
  and `doctor` list expiring ones.
- **Retention (P1-12)**: `af.py prune` (preview; `--yes` human-only), never the audit logs;
  metrics evidence git-ignored unless `--commit-evidence`; verifier reports pruned snapshots
  as SKIP.
- **Provenance (P1-7)**: `scripts/release/make-sums.sh` + setup verifies `SHA256SUMS` (exit 5
  on mismatch); `manifest.json` per-file hashes; `doctor` reports locally modified framework
  files (ERROR for gate/reviewer code); events and review records carry prompt hashes.
- **Security (P1-3)**: skills `owasp`, `secrets`, `dependencies` (always installed);
  `af.py scan` (gitleaks / semgrep / osv-scanner / npm audit / pip-audit when installed →
  review rows); `af.py deps-check` + human `af.py approve-dep` (pinned, license allowlist,
  approval); SRS NFR checklist.
- **Test quality (P1-5)**: `af.py test-quality` (Python AST / JS-TS block scan integrity,
  changed-line coverage floor, mutation for Risk: high); `transition … VALIDATED` now
  enforces `gate validate`.
- **Compliance pack (P1-4)**: `templates/compliance-guardrails-template.md` (draft rows for
  legal/compliance), `--guardrail-pack` / `-GuardrailPack`, hook refuses agent edits to
  compliance-owned guardrail files, every row needs `--compliance-signoff`.
- **Merge (P1-10)**: `open-pr` command (17 commands), `af.py pr-body`, `MERGED` status set
  only by `af.py mark-merged` (CI; `atomforge-merged.yml`), branch-protection guidance.
- **Self-tests + CI (P1-6)**: `tests/doc_lint.py`, `tests/hook_contract.sh`,
  `tests/bash32.sh`, sh/ps1 parity in the PowerShell suite, `tests/run_all.sh`,
  `.github/workflows/framework-ci.yml` (shellcheck, ruff, mypy, suites).
- **Fixes found by the new tests**: the gate hook now fails closed on malformed or incomplete
  input (it allowed it before); `bootstrap.ps1 -Skills a,b` works under `pwsh -File`.
- **Independent review fixes** (`tests/p1_review_fixes.sh`):
  - the hook blocks an edit of `state.json`, a review file or a guardrail file whose
    `old_string` does not match the file exactly (it let it through unchecked before);
  - `af.py` calls are checked as commands, not by spelling: only agent subcommands pass
    (quotes, `--root`, variables and `prune --ye` no longer slip through); interpreter code
    loading AtomForge's scripts, Claude Code environment tricks, `GIT_CONFIG_*`,
    `git -c user.*` and scripted terminals are blocked;
  - more Bash write forms are checked: `git mv/rm/switch/read-tree/checkout-index`, hard
    links, `cp/mv/install -t`, `tar`/`unzip`/`cpio`/`7z` extraction;
  - a HIGH row is resolved only by `FIXED`, `WONT-FIX invalid:`, or a signed, unexpired
    `WONT-FIX accepted-risk|deferred:` (misspellings stay unresolved); the agent cannot lower
    a HIGH row's Final severity; only a signature at the end of the status counts; bad
    dates no longer crash `doctor`/`status`; an agent-written expiry must be within a year;
  - `testQuality`, `security`, `iterationCap`, `metrics` (except `testRunnerRaw`),
    `retention` and `review` in `state.json` are human-only; events always go to
    `.atomforge/metrics/events.jsonl` and their prompt hashes cannot be supplied by the caller;
  - `transition … COMMITTED` now runs the commit gate; `deps-check` reads nested manifests,
    flags VCS/URL/custom-index lines and `go.mod replace` (allowed only via the human-only
    `dependencyPolicy.allowedSources`), and takes `--base` (the CI template now runs it for
    the whole PR and copies every gate module from the base branch);
  - setup verifies SHA256SUMS before creating anything, refuses files the release does not
    list, and says when a development checkout is not verified;
  - the PowerShell tool is blocked (use Bash); duplicate review ids are refused; deleted
    test files and `describe.skip` / `xdescribe` fail test integrity; scanner messages are
    redacted before they reach a review row.
- **Re-approval**: none beyond 1.6.0's. **Upgrade**: re-run setup (it adds the new scripts,
  skills, CI templates and the evidence ignore line, and writes file hashes).

## 1.6.0 — 2026-12-14 (P1-1: fresh-session Review Agent)

Tests: `tests/p1_review.sh` (fake `claude` binary; no model calls).

- **`af.py review-session`** (new `scripts/core/af_review.py`): every review runs as a separate
  headless `claude -p` session with the new `atom-reviewer` agent prompt
  (`.claude/agents/atom-reviewer.md`). It never sees the implementer's conversation or
  logs. The session runs in a throwaway `git worktree` with read-only tools (Read, Grep,
  Glob, `git diff/show/grep/log`), with write and web tools disallowed, no MCP servers, a
  turn cap and a timeout, and without the caller's Claude Code environment variables.
  Untracked files outside the unit's `## Files` (e.g. `.env`) are never copied into it.
- **Modes**: post-implement (default), `--pre` (before implement: checks the planned code
  against today's code), `--topic NAME --paths GLOB…` (an area of the repo), and findings
  (bugs) in both modes with a bug checklist: root cause, regression test, the same bug
  elsewhere (the script searches for the pattern), blast radius, escape analysis.
- **Review package built by the script**: unit doc without logs; the recent changes since the
  unit's last review session (a local snapshot in `.atomforge/review-base/`), or since
  `af.py begin`; languages; matching installed skills (binding) and missing ones; manifests
  and their diff; optional scanners (`--scan`); internal dependents of changed/planned
  symbols; upstream services (client calls, env var names only, `.env.example` keys,
  docker-compose services); a best-effort import graph with cycles; ACTIVE guardrails; prior
  findings; a 15-item bottleneck checklist (incl. coupling, circular dependencies, resource
  contention, scalability limits, upstream single points of failure).
- **Storage and links**: findings whose `file:line` is not in scope go to an "Unverifiable"
  list. Each run is appended as `## Run NN` (anchor `run-NN`) to `docs/atoms/reviews/`
  (`atom-NN-*.md`, `finding-NN-*.md`, or `review-<topic>.md`), with the four-point summary
  (session id from the CLI result, checked, bottlenecks, report path + both links
  confirmed). `af.py` writes the unit doc `- Reviews:` and `## Review Log` lines,
  `state.json` `reviews`/`topicReviews`, the Related Atom backlink and `## Related bug`
  pointer, and an audit record (range, tree hash, session id, model, cost).
- **Hand-off and gates**: `af.py begin` prints `reviewItems` (APPROVED, OPEN HIGH and NOTE rows,
  including overlapping topic reviews, which it links). New `af.py check-reviewed <unit>`:
  `validate` and `commit` refuse when there is no review session, the unit was implemented
  again after it, or the code changed since (atoms and risk-tagged findings; replaces
  "review-change required" for risk-tagged findings).
- **Gate hook**: review rows are immutable except Status, Label and Final severity and cannot
  be removed; review files cannot be written from Bash; the reviewer and design-capture
  agent prompts and `.atomforge/review-base/` are protected.
- Recording a review (link lines, `## Review Log`, `## Related Findings`) no longer changes
  the approval hash, so it does not invalidate a human approval. Hashes of documents without
  those sections are unchanged from 1.5.0.
- **Security fixes from the independent P0 review** (`tests/p0_review_fixes.sh`): the gate hook
  compares paths case-insensitively and treats a directory holding gate files as a gate file;
  follows `cd` inside a command; parses `eval`, `bash -lc`, `git checkout <rev> <path>`,
  `curl -o`, `wget -O`, `find -delete`, `git reset --hard`/`clean -f`/`stash`; expands
  `$PWD`/`$CLAUDE_PROJECT_DIR`/`$HOME` and blocks other unresolved targets outside
  `implement`; blocks duplicate guardrail ids and `**ACTIVE**` markup. Fewer false
  positives: inline interpreter code is blocked only when it names a gate file and looks
  like a write; git-ignored paths may be written outside `implement`. `af.py begin` applies
  the risk gate and approval hash to fix-cycles too. `af.py approve` works at a real terminal
  (it could never succeed before). The approval hash now covers only the specification (not
  Status, log sections or review links): **approvals recorded under 1.5.0 need one
  re-approval.**
- `commands/review.md` rewritten around `review-session` (selfReview fallback when the harness
  has no headless CLI: `"review": {"headless": false}`); `implement`, `validate`, `commit`,
  `review-atom`, `review-change`, master-instructions §4/§5/§5b updated; setup ships the
  agent and the script, and ignores `.atomforge/review-base/`.

## 1.5.0 — 2026-12-13 (P0 hardening: enforced gates, human approvals, safe setup)

From the P0 items of the production-readiness review. Regression tests: `tests/p0_regress.sh`
(bash/Python) and `tests/ps1/run.sh` (PowerShell 7 in Docker).

- **Enforced gates (Claude Code)**: new `scripts/core/` — `af.py` (begin/end/abort the
  implement write lock, risk, check-high, status, human-only approve commands) and `af_gate.py`
  (PreToolUse hook). The hook blocks source writes outside `implement` or outside the unit's
  `## Files`, forbidden `state.json` transitions (skips, hand-set IMPLEMENTED, COMMITTED
  without a `[unit]` commit, forged approvals, switching the gate off), guardrail activation,
  writes to gate files, and common Bash write forms. It blocks on its own internal errors.
  Installed on every setup with `--harness claude`, not only with metrics. Verified against
  a live Claude Code session.
- **Human approval for risky work**: atom/finding blueprints gain `Risk:` and `Risk tags:`.
  `review-atom` certifies only low-risk atoms READY; high-risk atoms go to the new `REVIEWED`
  status until a human runs `af.py approve` (refused inside Claude Code and without a
  terminal). Risk-tagged findings need an approval before `implement` and `review-change`
  before `commit`. Approvals are bound to the document hash and logged in
  `.atomforge/audit.jsonl`.
- **Untrusted design inputs**: `capture-design` writes guardrail rows as `PROPOSED`
  (`af.py approve-guardrail` activates; regulatory-looking rows need
  `--compliance-signoff`), PRD/db-schema content goes to "Proposed from capture-design"
  sections, `af_extract.py` replaces ad-hoc unzip (rejects zip-slip, symlinks, encrypted,
  oversize; allowlisted types), and the `design-capture` agent loses its Bash tool and treats
  input as data (`possible-injection`).
- **Metrics honesty**: deny rules use `Edit(...)` (which covers every file-writing tool) for
  evidence and `events.jsonl`; `af_verify.py` adds `missing-claim` coverage checks for every
  committed unit; test runs are tagged with the unit in `implement`; "hash chain"/"tamper"
  wording replaced by "integrity check, local evidence is advisory".
- **No secrets or raw output persisted**: commands are redacted (+ `cmd_sha256`) in
  `af-test.sh` and the tool-call hook; the worktree fingerprint and `af-snapshot.sh` no
  longer write untracked files (e.g. `.env`) into `.git/objects`, and snapshots never store
  the content of unplanned untracked files; `implement` records failing test names and a
  one-line summary instead of pasted output; `review-change` runs gitleaks when available.
- **CI as the verifier of record**: template moved to `.atomforge/ci/` and always shipped,
  with `CODEOWNERS.example`. Test command and gate scripts come from the base branch;
  HIGH findings block while OPEN **or APPROVED**; gitleaks; `permissions: contents: read`.
  `commit` and master-instructions block on OPEN or APPROVED HIGH.
- **Eval harness**: exact test-command allowlist (no wildcard), no web tools, optional
  `AF_EVAL_SANDBOX` container wrapper, trap-based worktree cleanup, the full prompt set
  overlaid, cost/turns/models recorded from the headless JSON.
- **Setup**: bash 3.2 compatible (no `mapfile`); a `CLAUDE.md` with broken markers aborts
  with exit 4 instead of losing content; literal template rendering (`&`, `$1`, `\` safe);
  targets inside the framework rejected before anything is created; skill names validated;
  JSON written without a BOM in PowerShell; managed `.gitignore` block (`*.bak.*`, the lock).
- Protocol: a state/doc status mismatch now stops and asks instead of auto-"correcting"
  state from the document.
- **Bug reviews are stored**: `review-change` on a finding writes to
  `docs/atoms/reviews/finding-NN-<short-name>.md` (new `- Reviews:` header in the finding
  blueprint; linked from the finding, `state.json`, and its Related Atom). Its HIGH rows block
  `commit` via `af.py check-high`.

## 1.4.0 — 2026-12-11 (optional agent metrics & evals)

- **Optional agent metrics**: labels, evidence capture, and two new commands, `metrics` and
  `eval` (16 commands total). Off unless setup runs with `--metrics` / `-Metrics` (or the
  agent-driven setup's new third question); existing projects are unaffected.
- **Claims vs evidence**: commands append claims to `.atomforge/metrics/events.jsonl` via the
  new `af-event.sh` helper (script-stamped millisecond `ts`). Evidence is written only by
  scripts and the harness: `af-test.sh` wraps `state.json.testRunner` and records every test
  run (hash-chained); a Claude Code PostToolUse hook records tool calls; `af-snapshot.sh`
  saves each implement run's diff without touching the git index.
- **`metrics`**: `af_verify.py` checks claims against evidence (suite-green, TDD red-first,
  scope, test integrity, commit exists, green-before-commit, evidence chain);
  `af_metrics.py` writes `docs/metrics/report-<date>.md` — reviewer precision/recall/escape
  rate/severity accuracy, implementer first-pass/iterations/escalation/TDD compliance/scope/
  code survival/post-commit defects/cycle time, AI share of merged lines; every % with its n.
- **`eval`**: `af_eval.sh` runs a golden set (hidden tests, seeded bugs) in throwaway git
  worktrees and gates prompt/model changes on regression thresholds.
- **Review findings**: new `Found by`, `Label` (TP/FP) and `Final severity` columns;
  `WONT-FIX` split into `invalid` (FP) / `deferred` / `accepted-risk` (TP). Older rows untouched.
- **`review-change`** gains a test-integrity check (deleted/skipped tests, trivial asserts →
  HIGH). **`implement`** records start SHA + planned files, snapshots each run, and flags runs
  past `metrics.iterationCap` (default 3) without blocking.
- **Setup**: `scripts/metrics/af_install.py` merges `state.json.metrics`, wraps `testRunner`,
  and merges `.claude/settings.json` (hook + deny rules for evidence and golden hidden tests),
  backing up each file. `--no-metrics` / `-NoMetrics` disables (data kept). CI template at
  `.atomforge/scripts/ci/atomforge-verify.yml`.
- Touched: `master-instructions.md` (§1 protocol rule 8, §2 `metrics` block, §4 gate rows, §5
  columns + WONT-FIX categories, new §8 Agent Metrics), `review-blueprint.md`, `review`,
  `implement`, `validate`, `review-change`, `commit`, `create-plan`, `review-atom`,
  `define-stack`, `status`, `claude-template.md`, BOOTSTRAP.md (question 3, step 10, verify
  counts 16 commands), both bootstrap scripts, README, EXTENDING.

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
  `capture-design`. Living, append-only, never locked — always binding when present; severity
  follows each rule's own `Severity` column (violated `MUST` → HIGH finding, violated `SHOULD`
  → MEDIUM finding).
- **New blueprints**: `prd-blueprint.md`, `db-schema-blueprint.md`, `guardrails-blueprint.md`
  (7th, 8th, and 9th blueprints, bringing the total to 9).
- **State model**: `state.json` gains `nextPrd`/`prds`, `dbSchema`, `guardrails`.
- Touched: `master-instructions.md` (state model, pipeline, gate matrix, two new advisory/
  binding rules), `mark-ready`, `create-plan`, `create-atoms`, `review`, `status`, `specify`,
  `claude-template.md`, BOOTSTRAP.md + both bootstrap scripts (new dirs `docs/prd/`,
  `docs/guardrails/`; verify counts 15 commands / 9 blueprints).

## 1.1.0 — 2026-07-12 (design-input capture)

- **New command `capture-design`** (14th): ingests a claude.ai/design export (extracted
  folder or zip), mock images, loose brand assets (logo, CSS, fonts, palette docs), and/or
  written design requirements → produces `docs/design/design-guide.md` and stores every
  asset under `docs/design/assets/{logo,css,images,fonts}/`. Re-runnable; re-runs merge and
  append to the guide's Capture Log. Independent of the SRS.
- **New agent `agents/design-capture.md`**: the design-analysis procedure as a subagent
  definition; bootstrap installs it to the target's `.claude/agents/` (Claude Code). Other
  harnesses execute the same steps inline via the command file.
- **New blueprint `design-guide-blueprint.md`** (6th): brand/logo, color tokens, typography,
  spacing/layout, components, page blueprints, assets inventory, open questions, capture log.
- **State model**: `state.json.design` (`NONE | IN-PROGRESS | READY`), locked by the human
  via `mark-ready design` (pre-flight: no blocking open questions, every inventory path
  exists on disk).
- **Advisory design gate**: once the guide is READY, UI-touching plans/atoms MUST source
  visual values and asset paths from it; drift is a MEDIUM review finding. Assets are copied
  from `docs/design/assets/` into the app tree only by `implement`. Projects without a
  design guide are unaffected.
- Touched: `master-instructions.md` (state model, pipeline, gate matrix, advisory rule),
  `mark-ready`, `create-plan`, `create-atoms`, `review`, `status`, `specify`,
  `claude-template.md`, BOOTSTRAP.md + both bootstrap scripts (new dirs
  `docs/design/assets/`, `.claude/agents/`; verify counts 14 commands / 6 blueprints).

## 1.0.0 — 2026-07-10 (production release, renamed to **AtomForge**)

- Renamed AIAgentic-v2 → **AtomForge** (by Suraj). Version restarts at 1.0.0.
- Full rebrand: target metadata dir `.aiagentic/` → `.atomforge/`, CLAUDE.md markers
  `AIAGENTIC:*` → `ATOMFORGE:*`, `state.json.framework` = `"atomforge"`.
- License: MIT with attribution — free for anyone to use; visible credit to "Suraj" required.
- New `EXTENDING.md`: custom commands, custom skills, CI enforcement, issue-tracker sync,
  review bots, and other AI harnesses.
- Every command file now includes a worked example; every skill file states when to use it.
- Skills updated to atom-era conventions (commit tag `[atom-NN]`, PR checklist on findings).
- README: production rewrite — pitch, complete end-to-end example, FAQ, licensing.

## legacy-aiagentic-2.1.0 — 2026-07-10 (as AIAgentic-v2)

- **BOOTSTRAP.md**: agent-executable setup manual — pointing an AI agent at this folder and
  naming a target is now the canonical setup path; scripts are the equivalent fast path.
- **commands/**: all 13 workflow commands ship as standalone files, copied into targets
  (`.aiagentic/commands/`): specify, brainstorm, mark-ready, define-stack, create-plan,
  create-atoms, review-atom, implement, review, validate, review-change, commit, status.
- **New pipeline** (replaces per-feature specs + literal approval phrases): project-level
  SRS (`docs/srs.md`, IN-PROGRESS → READY via `mark-ready`) → define-stack (tech stack +
  remembered tdd|normal mode) → phase plans (`docs/plans/`) → atoms.
- **Atoms** replace task lists: `docs/atoms/phase-NN/atom-MM-<name>.md`, globally sequential
  numbering (`state.json.nextAtom`), lifecycle DRAFT → READY → IMPLEMENTED → VALIDATED →
  COMMITTED, full code in the document, per-atom Review/Implementation logs.
- **Findings**: `docs/atoms/findings/atom-MM-*.md`, severities HIGH/MEDIUM/LOW, statuses
  OPEN/APPROVED/FIXED/WONT-FIX; OPEN HIGH blocks validate & commit.
- Blueprints: added atom + finding; plan rewritten phase-wise; SRS updated (status model,
  declared tech stack section); task blueprint removed.
- Both bootstrap scripts create the `docs/` tree and copy commands; state.json schema v2.1.
- Constitution: standalone-ness, command isolation, mode semantics, append-only history.

## legacy-aiagentic-2.0.0 — 2026-07-10

- Initial framework: constitution, bootstrap.sh/.ps1, thin-router CLAUDE.md template,
  master instructions, srs/adr/plan/task blueprints, 10 skills, state.json gates.

# BOOTSTRAP.md — AtomForge Setup Manual (agent-executable)

> **You are an AI agent reading this because a user pointed you at this framework folder and
> asked you to set up / initialize / install AtomForge in a target project.**
> Follow this file top to bottom. It contains EVERYTHING needed — this framework folder is
> fully standalone and depends on nothing outside itself.
>
> Trigger phrases that mean "execute this file": "set up this framework in <folder>",
> "check this folder and setup", "initialize atomforge in <folder>", "install this in my project".
>
> **HARD BOUNDARY — setup is scaffolding only.** This file installs the framework and stops.
> During and after setup you MUST NOT run any workflow command (`initial-setup`,
> `define-stack`, `create-plan`, `create-atoms`, `implement`, …), draft an SRS, or write any
> project/production code — even if the user's setup request also mentioned requirements,
> a requirement.md, or features they want built. Development starts only when the user
> explicitly issues a workflow command after setup is reported complete.
>
> **LICENSED SETUP ONLY.** AtomForge is proprietary software by Suraj Thapaliya
> <SurajThapaliya@gmail.com>, all rights reserved (see `LICENSE`). Setup is allowed only when
> it is performed by the author or for a user who has the author's written permission. If the
> user states they do not have that permission, stop and point them to the author.

## 0. Definitions

- `FRAMEWORK` = the folder containing this BOOTSTRAP.md.
- `TARGET` = the project folder the user wants set up (empty or an existing codebase).
  If the user did not name one, ASK before doing anything.
- `TARGET` must not be `FRAMEWORK` itself or any folder inside it. If `FRAMEWORK` is inside
  `TARGET`, warn the user (its files become visible to the project's git).
- Skill names are lowercase letters, digits and `-` only; refuse anything else.
- **Pre-flight (before touching any file):** if `TARGET/CLAUDE.md` exists, count the lines
  that START with `<!-- ATOMFORGE:BEGIN` and with `<!-- ATOMFORGE:END -->`. Valid: 0 and 0, or
  exactly 1 and 1 with BEGIN before END. Anything else → STOP, change nothing, and tell the
  user to fix the markers by hand (rewriting would delete their content).

## 1. Ask the user (before touching any file)

1. **Skills** — list every file under `FRAMEWORK/skills/*/` by basename (e.g. git, github,
   react, nextjs, typescript, java, spring, laravel, mysql, postgres) and ask which to install.
   Multi-select. "None" is valid; skills can be added later by re-running setup.
2. **AI agent/harness** — ask which AI agent/harness the user is using (Claude Code, or
   other). If Claude Code: also install `commands/*.md` into `TARGET/.claude/commands/`
   (step 3) so `/initial-setup`, `/create-plan`, etc. become real Claude Code slash commands.
   Other harnesses: skip that copy (they have no equivalent mechanism).
3. **Agent metrics (optional, default no)** — ask: "Enable agent metrics? It records test
   runs and tool calls as evidence, lets `metrics` report reviewer/implementer quality, and
   lets `eval` regression-test prompt/model changes. Needs python3 + git (+ bash on
   Windows)." Yes → step 10. On a re-run where `state.json.metrics.enabled` is already
   `true`, don't ask — keep it on and refresh the scripts (step 10).
4. These are the ONLY three setup questions. Tech stack and TDD/normal mode are decided later
   by the `define-stack` command — do NOT ask for them now.

## 2. Create the target structure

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

## 3. Copy framework files into the target

| From (FRAMEWORK) | To (TARGET) |
|---|---|
| `core/master-instructions.md` | `.atomforge/master-instructions.md` |
| `templates/srs-blueprint.md` | `.atomforge/blueprints/srs-blueprint.md` |
| `templates/adr-blueprint.md` | `.atomforge/blueprints/adr-blueprint.md` |
| `templates/plan-blueprint.md` | `.atomforge/blueprints/plan-blueprint.md` |
| `templates/atom-blueprint.md` | `.atomforge/blueprints/atom-blueprint.md` |
| `templates/finding-blueprint.md` | `.atomforge/blueprints/finding-blueprint.md` |
| `templates/review-blueprint.md` | `.atomforge/blueprints/review-blueprint.md` |
| `templates/design-guide-blueprint.md` | `.atomforge/blueprints/design-guide-blueprint.md` |
| `templates/prd-blueprint.md` | `.atomforge/blueprints/prd-blueprint.md` |
| `templates/db-schema-blueprint.md` | `.atomforge/blueprints/db-schema-blueprint.md` |
| `templates/guardrails-blueprint.md` | `.atomforge/blueprints/guardrails-blueprint.md` |
| `commands/*.md` (all) | `.atomforge/commands/`, AND `.claude/commands/` if the harness is Claude Code |
| `skills/<each selected>.md` | `.atomforge/skills/` |
| `agents/design-capture.md` | `.claude/agents/design-capture.md` (Claude Code harness only; other harnesses execute the `capture-design` command inline) |
| `agents/atom-reviewer.md` | `.claude/agents/atom-reviewer.md` (the Review Agent prompt; `af.py review-session` reads it from there) |
| `scripts/core/{af.py,af_lib.py,af_gate.py,af_redact.py,af_extract.py,af_review.py,af_state.py,af_recover.py,af_hitl.py,af_security.py,af_testq.py,af_pr.py,state.schema.json}` | `.atomforge/scripts/` (always; `chmod +x af.py af_gate.py af_extract.py`) |
| `scripts/ci/atomforge-verify.yml`, `scripts/ci/CODEOWNERS.example` | `.atomforge/ci/` (always) |

**`.gitignore` (managed block):** append to `TARGET/.gitignore` (create it if absent), or
replace the existing block in place:
```
# >>> ATOMFORGE:BEGIN (managed by AtomForge setup; edits inside this block are overwritten)
*.bak.*
.atomforge/active.json
.atomforge/*.tmp
.atomforge/review-base/
# <<< ATOMFORGE:END
```

**Gate hook (Claude Code harness only, needs python3):** run
```
python3 FRAMEWORK/scripts/metrics/af_install.py --target TARGET --version <VERSION> \
  --ts <timestamp> --harness claude --gate-only \
  --gate-fragment FRAMEWORK/scripts/core/claude-gate-settings.json
```
It merges into `.claude/settings.json` (backup first, user entries kept) the PreToolUse hook
`python3 "$CLAUDE_PROJECT_DIR"/.atomforge/scripts/af_gate.py` and `Edit(...)` deny rules for
the gate files. No python3 → tell the user plainly that the gate is NOT enforced.

**Obsolete-command cleanup (upgrade path)**: `specify.md` and `brainstorm.md` are superseded
by `initial-setup.md` as of this version. If `TARGET/.atomforge/commands/specify.md` or
`brainstorm.md` exist, back each up (`.bak.<timestamp>`) and delete it — never leave a stale
command file that no longer has a matching framework source.

Copy file contents verbatim — never summarize or rewrite while copying.
If a destination file exists with different content, save it first as `<name>.bak.<timestamp>`.

## 4. Write `.atomforge/state.json` (only if it does not exist)

```json
{
  "framework": "atomforge",
  "version": "<contents of FRAMEWORK/VERSION>",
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

If `state.json` already exists: leave it completely untouched (this is an upgrade, not a reset).

## 5. Write `.atomforge/manifest.json` (always overwrite)

```json
{
  "framework": "atomforge",
  "version": "<contents of FRAMEWORK/VERSION>",
  "installedAt": "<today YYYY-MM-DD>",
  "skills": ["<basenames of every file now in .atomforge/skills/>"]
}
```

## 6. Generate `TARGET/CLAUDE.md`

1. Read `FRAMEWORK/core/claude-template.md`.
2. Replace tokens literally (plain text substitution — characters such as `&`, `$1` or `\`
   in the folder name stay as they are): `{{PROJECT_NAME}}` = target folder name, `{{VERSION}}` = contents of
   `FRAMEWORK/VERSION`, `{{DATE}}` = today, `{{SKILLS_TABLE}}` = a markdown table
   `| Skill | Rules file |` with one row per installed skill pointing to
   `.atomforge/skills/<name>.md` (or the fallback line from the template if none).
3. The rendered content is wrapped in `<!-- ATOMFORGE:BEGIN ... -->` / `<!-- ATOMFORGE:END -->`
   markers (already present in the template). Placement rules:
   - No `CLAUDE.md` in target → write the rendered content as the new file.
   - Existing `CLAUDE.md` WITH markers (validated in the step 0 pre-flight) → replace only
     the lines from BEGIN through END; back up first.
   - Existing `CLAUDE.md` WITHOUT markers → back up, then append the rendered block at the end.

## 7. Existing codebase? Run a one-time analysis

If `TARGET` contains source code (anything beyond what you just created):

1. Detect the stack (`package.json`, `composer.json`, `pom.xml`, `build.gradle`, `tsconfig.json`, …).
2. Detect the native test runner and how to invoke it.
3. Write findings to `docs/codebase-analysis.md` (stack, entry points, architecture shape,
   test runner, baseline test result, conventions to respect).
4. Record the test runner in `state.json.testRunner` and detected stack in `state.json.stack`.
5. NEVER modify existing source code during setup.

## 8. Verify (all must be true before reporting success)

- [ ] `.atomforge/state.json` exists and parses as JSON
- [ ] `.atomforge/commands/` contains 17 files
- [ ] `.atomforge/blueprints/` contains 10 files
- [ ] `.claude/agents/design-capture.md` and `.claude/agents/atom-reviewer.md` exist
- [ ] `.claude/commands/` contains 17 files (Claude Code harness only; absent for other harnesses)
- [ ] `CLAUDE.md` contains exactly one `ATOMFORGE:BEGIN` marker
- [ ] `docs/plans/`, `docs/atoms/reviews/`, `docs/findings/`, `docs/decisions/`,
      `docs/design/assets/`, `docs/prd/`, `docs/guardrails/`, `docs/logs/` exist
- [ ] `docs/atoms/findings/` does NOT exist alongside `docs/atoms/reviews/` (migrated, not
      duplicated) — unless the upgrade path explicitly warned about a manual-reconcile case
- [ ] `.atomforge/commands/specify.md` and `brainstorm.md` do NOT exist (superseded, removed
      with backup on upgrade)
- [ ] No pre-existing user file was overwritten without a `.bak.<timestamp>` copy
- [ ] `.atomforge/scripts/` holds the 13 gate files listed in step 3; `.atomforge/ci/` holds
      `atomforge-verify.yml` and `CODEOWNERS.example`; `.gitignore` has exactly one
      `ATOMFORGE:BEGIN` line
- [ ] Claude Code harness: `.claude/settings.json` parses and contains `af_gate.py` exactly once
- [ ] All JSON files are UTF-8 without a byte-order mark
- [ ] Metrics enabled only: `.atomforge/scripts/` also holds the 7 scripts listed in step 10;
      `state.json.metrics.enabled` is `true`;
      `.atomforge/metrics/evidence/snapshots/` and `docs/metrics/` exist; Claude Code harness:
      `.claude/settings.json` parses and contains `af-toolcall-hook.sh` exactly once

## 9. Report to the user

Tell them setup is complete and show the workflow:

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
4. metrics / eval (only if metrics enabled)        → agent quality report / golden-set run
```

Also tell them:
- The CI verifier template is at `.atomforge/ci/atomforge-verify.yml` — copy it to
  `.github/workflows/`, require it in branch protection, and copy `CODEOWNERS.example` to
  `.github/CODEOWNERS` with real owners. Pin the actions to commit SHAs first.
- Human-only commands, run in their own terminal: `python3 .atomforge/scripts/af.py approve
  <atom-NN|finding-NN>` (high-risk atoms, risk-tagged findings) and
  `af.py approve-guardrail <G-id>`.
- If metrics was enabled: the evidence git policy is theirs to choose (step 10.5).

Then **STOP**. Setup ends here. Do not start step 1 (`initial-setup`) or any other command on
your own — not even if the user's setup request included a requirement file or a feature
description. Instead, close with: *"Ready. When you want to begin, say `initial-setup <your
requirement>`."* and wait for the user.

## 10. Agent metrics (only if the user opted in at step 1.3)

Canonical design: claims (what the agent says, `events.jsonl`) are kept apart from evidence
(what scripts, the harness hook, and git recorded). See `core/master-instructions.md` §8.

1. Check `python3 --version` and `git --version` succeed in `TARGET`. If not, tell the user,
   skip this step, and leave metrics off.
2. Copy into `TARGET/.atomforge/scripts/` (verbatim, `chmod +x`, backup-on-change as in
   step 3): `af-test.sh`, `af-toolcall-hook.sh`, `af-snapshot.sh`, `af-event.sh`,
   `af_verify.py`, `af_metrics.py`, `af_eval.sh` from `FRAMEWORK/scripts/metrics/` (the CI
   template is already in `.atomforge/ci/` from step 3).
3. Run the installer — it is idempotent and backs up each file it changes:
   ```
   python3 FRAMEWORK/scripts/metrics/af_install.py --target TARGET --version <VERSION> \
     --ts <timestamp> --harness <claude|other> \
     --settings-fragment FRAMEWORK/scripts/metrics/claude-settings.json
   ```
   It adds `state.json.metrics` (`enabled`, `iterationCap: 3`, `model: null`,
   `promptVersion: atomforge-<VERSION>`), wraps an already-set `testRunner` in `af-test.sh`
   (keeping the original in `metrics.testRunnerRaw`), creates
   `.atomforge/metrics/evidence/snapshots/` and `docs/metrics/`, and — Claude Code harness
   only — merges into `.claude/settings.json` the PostToolUse hook plus `Edit(...)` deny rules
   (Claude Code applies them to every file-writing tool) protecting
   `.atomforge/metrics/evidence/**`, `.atomforge/metrics/events.jsonl`, and reads of
   `evals/golden/**/{hidden_tests,seeded_bugs}/**`. This is
   the one exception to step 4's "never touch an existing state.json": only the `metrics`
   key and `testRunner` change.
4. Tell the user the honest limits: the gate hook and deny rules stop the agent's tools
   (including common shell writes), not every process running as the user. Local evidence is
   advisory — anything running as the user can rewrite it and recompute the integrity chain;
   CI on a clean checkout is the verifier of record. Non-Claude harnesses get no tool-call
   hook, so `tdd-red-first` reports SKIP.
5. Git policy (user's choice — ask, don't decide): commit `docs/metrics/` (the audit trail).
   Setup git-ignores `.atomforge/metrics/evidence/` by default (CI can then only re-run tests
   and the HIGH gate). To have CI run `af_verify.py --ci`, set up with `--commit-evidence`
   (`-CommitEvidence`); it is kept in `state.json` `retention.commitEvidence`, so re-runs keep
   it. Evidence never contains test or tool output, only exit codes, timestamps, hashes,
   paths, and redacted, truncated commands.
   Retention: `af.py prune --older-than DAYS` previews what is older than DAYS (evidence,
   snapshots, checkpoints and review bases of COMMITTED units, `*.bak.*` backups); the user
   adds `--yes` in their own terminal to delete. Set the default with `state.json`
   `retention.days`. Never pruned: `audit.jsonl`, `transitions.jsonl`, `events.jsonl`,
   review files. Pruned paths go to `.atomforge/metrics/pruned.jsonl`, and `af_verify`
   reports a pruned snapshot as SKIP. ★ The period itself is your compliance team's decision.
6. Turning it off later: `bootstrap.sh TARGET --no-metrics` (or `af_install.py --disable`) —
   sets `enabled: false` and restores the unwrapped `testRunner`; data stays on disk.

## Org compliance guardrail pack

`--guardrail-pack FILE` (`-GuardrailPack FILE`) installs the organization's compliance rules
as `docs/guardrails/org-compliance.md`, once; re-runs never overwrite it (they warn when the
org file differs). Start the org's pack from `templates/compliance-guardrails-template.md`:
its rows are a draft for legal/compliance to replace or confirm (★). The file carries
`<!-- atomforge:owner=compliance -->`: the gate refuses every agent edit to it (and any file
that claims that marker), and every row needs `af.py approve-guardrail <G-id>
--compliance-signoff '<reviewer / ticket>'` before it binds. Assign it to the compliance team
in CODEOWNERS (`scripts/ci/CODEOWNERS.example`).

## Release integrity

A release ships `SHA256SUMS` (made by `scripts/release/make-sums.sh` on the tagged checkout)
and a detached signature from the org's signing key. Verify the signature first; setup then
checks every listed file and refuses with exit code 5 (nothing installed) on any mismatch.
A development checkout has no `SHA256SUMS` and skips the check.

Setup records a sha256 of each installed framework file in `.atomforge/manifest.json`.
`af.py doctor` reports a locally modified or missing file: ERROR for gate scripts, the CI
template and the agents; WARN for commands, blueprints and skills. Metrics events carry
`promptSha`, `instructionsSha` and `promptModified`; review-session audit records carry
`reviewerPromptSha`.

## Alternative: scripted setup

`bootstrap.sh` (bash 3.2+) and `bootstrap.ps1` (PowerShell 5.1+/7) in this folder perform
steps 0 (pre-flight, exit code 4 on broken markers) and 2–6 automatically, plus step 10 with
`--metrics` / `-Metrics`:
`bash bootstrap.sh <target> --skills git,nextjs,postgres --harness claude --metrics`. They are
equivalent; this file is the canonical definition.

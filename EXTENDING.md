# EXTENDING.md — Connecting AtomForge to Other Workflows

AtomForge is deliberately just files. That makes every integration a matter of reading or
writing markdown/JSON — no API, no plugin SDK. This guide covers the four extension surfaces.

## 1. Add a Custom Command

Commands are self-contained markdown files. To add one (e.g. `deploy`):

1. Create `commands/deploy.md` in the framework (or directly in a target's
   `.atomforge/commands/` for a project-local command). Follow the house format:

```markdown
# Command: deploy

Trigger: "deploy", "ship it", "release to staging".
Gate: all atoms of the target phase COMMITTED. Repeatable.

## Steps
1. Read `.atomforge/state.json`; verify the gate.
2. <your exact, imperative steps — commands to run, files to write>
3. Log the deployment in `docs/logs/deployments.md` (date, phase, git hash, result).

## Example
> **User:** deploy phase-01 to staging
> **Agent:** verifies gate → runs the steps → logs → reports URL.
```

2. Add one row to the command table in `core/claude-template.md` (framework-wide) or the
   target's `CLAUDE.md` **outside** the managed block (project-local).
3. Rules for good commands: read state first, one purpose per command, name its gate,
   write results to disk, never write production code (that stays `implement`-only).

## 2. Add a Custom Skill

Skills are stack rulebooks. To support a new technology (e.g. Go, Vue, MongoDB):

1. Create `skills/<category>/<name>.md` — self-contained, no references to other files:

```markdown
# Skill: go

Category: backend · Test runner: `go test ./...`
When to use: read before writing ANY Go code.

## Setup
- <toolchain, module layout rules>

## Code Rules
- <MUST/MUST NOT rules — literal, greppable>

## Testing
- <what good tests look like in this stack>

## Formatting
- <formatter + linter, applied not debated>
```

2. Install it: re-run setup with the skill selected, or copy it into
   `.atomforge/skills/` and add a row to the CLAUDE.md skills table.
3. Keep every rule a testable MUST/MUST NOT; soft advice belongs in a blog, not a skill.

## 3. Connect External Workflows (CI, issue trackers, review bots)

AtomForge's state is machine-readable — external tools integrate by reading it:

**CI (GitHub Actions, GitLab CI, Jenkins)**
- Enforce commit format: reject commits not matching `type(scope): subject [atom-NN]`.
- Gate merges: parse `.atomforge/state.json` and fail the pipeline if any atom in the PR
  is not `VALIDATED`+, or if `python3 .atomforge/scripts/af.py check-high` fails (HIGH
  findings that are OPEN or APPROVED-not-FIXED; the `Final severity` column wins).
- Run the project's `state.json.testRunner` as the canonical test step.
- Every setup ships a ready workflow at `.atomforge/ci/atomforge-verify.yml` (copy to
  `.github/workflows/`, pin the actions to commit SHAs, require the check in branch
  protection): it reads the test command and the gate scripts from the BASE branch (a PR
  cannot weaken its own gate), re-runs the tests on a clean checkout, blocks unresolved HIGH
  findings, runs gitleaks, runs `af_verify.py --ci` when evidence is committed, and posts the
  metrics summary. Pair it with `.atomforge/ci/CODEOWNERS.example`.

**Issue trackers (Jira, Linear, GitHub Issues)**
- Map one issue/ticket ↔ one phase (coarse) or one atom (fine). Put the ticket id in the
  phase plan header (`Ticket: PROJ-123`) so commits inherit traceability.
- A sync script (or an agent command per §1, e.g. `sync-tickets`) can walk
  `state.json.atoms` and post status transitions as ticket comments.

**Code review bots / other AI agents**
- Point them at the atom document + findings file: the atom says what SHOULD exist, the
  diff says what DOES — the delta is the review. Bots should append to the findings file
  in the standard `F-NN.n | severity | evidence | fix | status | found by | label | final
  severity` row format, never a separate report, so `validate`/`commit` gating and the
  metrics keep working.

**Other AI harnesses (non-Claude)**
- Everything is plain markdown: rename `CLAUDE.md` content into your harness's instruction
  file (`AGENTS.md`, `.cursorrules`, etc.) — or symlink/duplicate it. The commands, state,
  and docs are harness-agnostic by design.

## 4. Consume AtomForge Output Downstream

Everything a downstream workflow could want is already structured on disk:

| You want | Read |
|---|---|
| Current project status | `.atomforge/state.json` |
| Requirements + acceptance criteria | `docs/srs.md` (FR/NFR ids, gherkin scenarios) |
| Why decisions were made | `docs/decisions/ADR-*.md` (append-only) |
| Work breakdown / progress | `docs/plans/*.md` + `state.json.atoms` statuses |
| Quality debt | `docs/atoms/reviews/*.md` (WONT-FIX + open MEDIUM/LOW rows) |
| Audit trail | git log (`[atom-NN]` in every message) + atom Implementation Logs |
| Agent quality (metrics on) | `docs/metrics/report-*.md`, `.atomforge/metrics/verify.json` |

Rule of thumb for any integration: **read anything, but write only through the documented
formats** (findings rows, log appends, new commands) so the gates keep functioning.

---

AtomForge by Suraj Thapaliya · proprietary, all rights reserved — see [LICENSE](LICENSE).
Custom commands and skills built for a licensed project stay subject to that license.

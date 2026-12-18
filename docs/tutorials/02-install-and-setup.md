# 2. Install and Set Up

> Setup is done by the author or by someone the author has authorized in writing.

You have the framework folder (say `~/tools/atomforge`) and a project folder (say
`~/work/task-tracker`). The project can be empty or an existing codebase. Setup never
modifies source code.

Don't install AtomForge into its own folder, and don't put the framework folder inside your
project (your project's git would then see its files).

## Option A: agent-driven setup (canonical)

1. Open your project folder in Claude Code.
2. Say:

   > Check `~/tools/atomforge` and set up the system in `~/work/task-tracker`.

3. The agent reads `BOOTSTRAP.md` and asks exactly three questions:
   - **Which skills?** For example `git, typescript, postgres`. The security skills `owasp`,
     `secrets` and `dependencies` are always installed.
   - **Which harness?** Claude Code or another agent.
   - **Enable agent metrics?** The default is no. See [tutorial 8](08-metrics-and-eval.md).
4. It installs everything, verifies it, reports, and **stops**. It won't start writing
   requirements, even if your request mentioned some.

## Option B: scripted setup

macOS / Linux:

```bash
bash ~/tools/atomforge/bootstrap.sh ~/work/task-tracker \
  --skills git,typescript,postgres --harness claude
```

Windows PowerShell:

```powershell
~\tools\atomforge\bootstrap.ps1 C:\work\task-tracker -Skills git,typescript,postgres -Harness claude
```

Useful flags:

| Flag (bash / PowerShell) | Effect |
|---|---|
| `--list-skills` | Show available skills and exit |
| `--dry-run` | Show what would happen, change nothing |
| `--metrics` / `-Metrics` | Turn on agent metrics |
| `--no-metrics` | Turn metrics off (data is kept) |
| `--commit-evidence` / `-CommitEvidence` | Commit metrics evidence instead of git-ignoring it |
| `--guardrail-pack FILE` / `-GuardrailPack FILE` | Install your organization's compliance rules |

Exit codes: `0` ok · `1` bad args · `2` framework files missing · `3` target not writable ·
`4` broken `ATOMFORGE` markers in `CLAUDE.md` (nothing changed) · `5` release checksum
mismatch (nothing installed).

## What setup creates

```
CLAUDE.md                       managed block; your own content is preserved
.atomforge/
  state.json  manifest.json  master-instructions.md
  commands/ (17)  blueprints/ (10)  skills/  scripts/  ci/
.claude/agents/                 design-capture.md, atom-reviewer.md
.claude/commands/               the 17 commands as slash commands (Claude Code)
.claude/settings.json           PreToolUse gate hook + deny rules (Claude Code)
docs/  srs, prd/, design/, guardrails/, decisions/, plans/, atoms/, findings/, logs/
```

## Check it worked

```bash
cd ~/work/task-tracker
python3 .atomforge/scripts/af.py doctor     # schema, docs, markers, hook: should be clean
python3 .atomforge/scripts/af.py status     # lock, pending approvals
```

Then in the agent, say `status`.

## Recommended right after setup

1. Copy `.atomforge/ci/atomforge-verify.yml` to `.github/workflows/`, **pin every action to
   a commit SHA**, and make it a required check in branch protection.
2. Copy `.atomforge/ci/CODEOWNERS.example` to `.github/CODEOWNERS` and put real owners in it.
3. Commit the setup: `git add -A && git commit -m "chore: install AtomForge"`.

## Upgrading or adding skills later

Re-run setup with the same target. It is idempotent: `state.json`, `docs/` and source stay
as they are, and every file it replaces gets a `.bak.<timestamp>` backup.

Next: [Your first project →](03-your-first-project.md)

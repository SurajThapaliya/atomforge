# 1. Before You Start

## What AtomForge is

AtomForge is a set of files (commands, rules, templates and small Python gate scripts) that
you install into a software project. Once installed, your AI coding agent (Claude Code by
default) follows a fixed delivery process:

1. Write down **what** to build (the SRS) and lock it.
2. Choose **how** (tech stack and TDD or normal mode).
3. Break the work into **phases**, then into **atoms**: small units, each with its exact
   files, complete code, tests and verification steps.
4. Build one atom at a time, review it in a separate session, validate it, and commit it as
   one clean commit.

The agent can't skip steps. With Claude Code, a hook blocks source edits outside
`implement`, edits to files the atom does not list, and status changes that skip a gate.

## Vocabulary

| Term | Meaning |
|---|---|
| **Framework folder** | This AtomForge folder. You never develop inside it. |
| **Target** | Your project folder, where AtomForge is installed. |
| **SRS** | `docs/srs.md`: requirements with `FR-n` (functional) and `NFR-n` (non-functional) ids. |
| **Phase** | `docs/plans/phase-NN-*.md`: a shippable slice of work, traced to FR/NFR ids. |
| **Atom** | `docs/atoms/phase-NN/atom-MM-*.md`: one unit of work, one sitting, one commit. |
| **Finding (work item)** | `docs/findings/finding-NN-*.md`: a bug fix or small addition that skips phases and atoms. |
| **Review finding** | A row like `F-02.1 HIGH …` in `docs/atoms/reviews/`. It records a problem the Review Agent found. |
| **Status** | Where a unit is: `DRAFT → REVIEWED → READY → IMPLEMENTED → VALIDATED → COMMITTED → MERGED`. |
| **Gate** | A precondition a command checks before it runs, such as "the atom is READY". |
| **state.json** | `.atomforge/state.json`: mode, stack, statuses and counters. The agent reads it first, every time. |
| **af.py** | `.atomforge/scripts/af.py`: the gate CLI. Some subcommands are agent-usable, some are human-only. |
| **Skill** | A rulebook for one technology (for example `postgres`). Its MUST rules are binding. |

## What you need

| Need | Why | Required? |
|---|---|---|
| Written permission from the author | AtomForge is proprietary | **Yes** |
| An AI coding agent (Claude Code recommended) | Runs the commands | Yes |
| `git` | Commits, diffs, checkpoints | Yes |
| `python3` (standard library only) on the PATH Claude Code uses | Gate hook and `af.py` | Strongly recommended. Without it the gate is **not** enforced. |
| `bash` 3.2+ or PowerShell 5.1+/7 | Scripted setup | Only for scripted setup |
| `claude` CLI | Fresh-session Review Agent (`af.py review-session`) | Recommended |
| gitleaks, semgrep, osv-scanner, npm audit, pip-audit | `af.py scan` uses whichever are installed | Optional |

## Ground rules

- **You drive.** Every step is a command you issue. Finishing one never starts the next.
- **Disk is truth.** If the chat is lost, say `status`. The agent rebuilds its picture from
  `state.json` and `docs/`.
- **People approve.** READY on the SRS and plans comes from `mark-ready`. High-risk approvals
  come from `af.py` commands you run in **your own terminal**, never through the agent.
- **No real secrets or customer data** in requirements, atoms, logs or test fixtures. Use
  synthetic data.

Next: [Install and set up →](02-install-and-setup.md)

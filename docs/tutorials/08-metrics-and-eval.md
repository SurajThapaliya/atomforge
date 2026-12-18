# 8. Metrics and Eval (Optional)

Metrics answers a simple question: **did the agent actually do what it says it did?**

## Turn it on

```bash
bash ~/tools/atomforge/bootstrap.sh ~/work/task-tracker --metrics
```

It needs `python3` and `git`, plus bash on Windows. Re-runs keep it on. `--no-metrics` turns
it off and keeps the data.

## Claims vs evidence

| Kind | File | Written by |
|---|---|---|
| Claims | `.atomforge/metrics/events.jsonl` | The agent, one line per command |
| Evidence: test runs | `.atomforge/metrics/evidence/testruns.jsonl` | `af-test.sh`, which wraps `testRunner` |
| Evidence: tool calls | `.atomforge/metrics/evidence/toolcalls.jsonl` | The Claude Code PostToolUse hook |
| Evidence: diffs | `.atomforge/metrics/evidence/snapshots/*.patch` | `af-snapshot.sh` |

The agent can't write evidence. No raw test or tool output is stored, and commands are
redacted before they are saved.

## Get a report

> **You:** metrics
>
> **You:** metrics since 2026-11-01

The verifier checks things like:

- Did a TDD test really fail before the source write?
- Was the suite really green?
- Did the diff stay inside the atom's `## Files`?
- Were tests deleted or skipped?

The report is written to `docs/metrics/report-<date>.md`:

- **Reviewer:** precision, recall, escape rate
- **Implementer:** first-pass acceptance, iterations, escalations, post-commit defects
- **AI share** of merged lines

Every number comes with its sample size *n*.

## Eval: regression-test a prompt or model change

Before you change the model or edit a command or skill, run the golden set:

> **You:** eval

Tasks live in `evals/golden/task-NN-*/`. Each runs in a throwaway git worktree, never in
your working tree. Hidden tests and seeded bugs are protected from reads.

## Keep in mind

- Local evidence is **advisory**. Any process running as you could rewrite it. The verifier
  of record is CI on a clean checkout.
- Metrics never gate a command. A failed verification is reported, and you decide.
- Evidence is git-ignored by default. Use `--commit-evidence` if CI should run
  `af_verify.py --ci`.
- Retention: `af.py prune --older-than DAYS` previews, and you add `--yes`. Your compliance
  team sets the retention period. Audit logs are never pruned.

Next: [Existing codebases and teams →](09-existing-codebases-and-teams.md)

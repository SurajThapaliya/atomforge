# 5. Bugs and Small Changes (the Finding Path)

A one-line bug fix doesn't need a phase plan and a set of atoms. AtomForge has a shorter path
for it, called a **finding** (work item).

## Create the finding

> **You:** There's a bug: GET /tasks crashes when a task has no due date.

That triggers `create-plan`, which asks: *own phase, or quick bug/small addition?*

> **You:** Quick bug.

The agent asks focused questions (root cause, how to reproduce, blast radius), then writes
`docs/findings/finding-04-null-due-date-crash.md`. The file has the problem, the expected
behaviour, the `## Files`, a regression test and the fix. Status: `DRAFT`.

If the bug is in work that is already committed, the finding records `Related Atom:
atom-07`, and the atom gets a backlink. With metrics on, this counts as a post-commit escape.

## Status flow

```
DRAFT ─► IMPLEMENTED ─► COMMITTED ─► MERGED
```

There is no READY step, because the questions in `create-plan` already vetted it.

## Fix it

> **You:** implement finding-04

It's the same `implement` as for atoms: write lock, scoped files, tdd or normal mode. It
starts with a regression test that fails first in tdd mode.

## Review it

| Finding type | Review |
|---|---|
| Low-risk | `review finding-04` is recommended |
| Risk-tagged (`Risk: high` or any `Risk tags`) | A person runs `af.py approve finding-04` **before** implement, and a post-implement `review` is **required** before commit |

The bug checklist also covers: root cause, the regression test, the same bug elsewhere (the
script searches for the pattern), blast radius, and an escape analysis when the related atom
was already committed.

## Commit it

> **You:** review-change   *(optional, recommended)*
>
> **You:** commit

```
fix(api): handle tasks without a due date [finding-04]
```

## When to use which path

| Use a **finding** when… | Use a **phase + atoms** when… |
|---|---|
| A bug fix or a small addition (a button, a field, a check) | A new capability with several moving parts |
| It fits in one sitting | It needs several units, ordered by dependency |
| It doesn't change the requirements | It adds FR/NFR ids to the SRS |

Next: [Human approvals and risk →](06-human-approvals-and-risk.md)

# 4. The Atom Loop

Each atom goes through the same six steps. Here is atom-02 (the tasks table migration).

```
review-atom → implement → review → validate → review-change → commit   (→ open-pr)
   READY      IMPLEMENTED  findings  VALIDATED     clean diff    COMMITTED   (→ MERGED via CI)
```

## 4.1 `review-atom`: refresh and certify

> **You:** review-atom atom-02

The agent re-reads today's codebase and checks that the atom's code still applies. It fixes
drift and records each change in the atom's Review Log. Then:

- **Low-risk atom** → `READY`.
- **High-risk atom** (`Risk: high`, any `Risk tags`, or flagged by `af.py risk`) →
  `REVIEWED`. Only a person can make it READY, in their own terminal:
  ```bash
  python3 .atomforge/scripts/af.py approve atom-02
  ```

## 4.2 `implement`: the only step that writes code

> **You:** implement atom-02

What happens:

1. `af.py begin atom-02` checks the gate and opens a **write lock** scoped to the atom's
   `## Files`. It saves a checkpoint so the run can be rolled back.
2. In **tdd** mode: write the test, run `testRunner`, watch it **fail**, then write the code
   until the suite is green, then refactor. In **normal** mode: write the code, then the
   tests, and run the full suite until it is green.
3. The agent fills in the Implementation Log: files touched, tests run and the result. It
   never pastes raw test output, because that can contain secrets.
4. `af.py end atom-02` reports out-of-scope changes and sets `IMPLEMENTED`. It doesn't
   commit.

If the hook blocks a write, the agent reports the block. It must not work around it. Fix the
atom's `## Files` (via `review-atom`) or the plan instead.

## 4.3 `review`: a fresh pair of eyes

> **You:** review atom-02

`af.py review-session atom-02` starts a **separate** headless `claude -p` session. That
session has read-only tools, runs in a throwaway worktree, has no MCP or web access, and has
never seen the implementation chat. It checks the code against the skills, dependencies and
upstream code, and looks for bottlenecks. Results are appended to
`docs/atoms/reviews/atom-02-db-schema-tasks.md`:

```
F-02.1 | HIGH | user_id FK has no index | add index + test | OPEN
F-02.2 | LOW  | table comment missing   | add comment     | OPEN
```

The agent then asks you which ones to fix:

> **You:** Fix the HIGH, skip the LOW, it's not worth it.

- F-02.1 → `APPROVED` → `implement atom-02` runs a fix cycle → `FIXED`.
- F-02.2 → `WONT-FIX deferred: …`. You'll be asked which category applies: `invalid`,
  `deferred` or `accepted-risk`.

Your answer is also the label that metrics uses (TP or FP).

Variants: `review atom-04 --pre` reviews before implementing. `review the payments area`
(`--topic`) reviews an area of the code.

## 4.4 `validate`: prove it

> **You:** validate atom-02

The agent re-runs every verification step and the full suite. It also confirms that the last
review session saw the current code (`af.py check-reviewed`), that no HIGH row is unresolved
(`af.py check-high`), and that test quality meets the floor (`af.py test-quality`). If all
pass, the atom is `VALIDATED`.

## 4.5 `review-change`: read the diff

> **You:** review-change

The agent reads `git diff` and checks that every file belongs to the atom, that there are no
debug prints, that the docs are updated and that the suite is green. It also checks new
dependencies (pinned, allowed license, approved). Verdict: clean, or a list of issues.

## 4.6 `commit`: one atom, one commit

> **You:** commit

The agent proposes a message:

```
feat(db): add tasks table migration with user_id index [atom-02]
```

You approve it. The agent commits only the atom's files, `af.py gate commit` passes, and the
atom becomes `COMMITTED`.

## 4.7 `open-pr` (optional)

> **You:** open-pr

`af.py pr-body` builds a PR description with requirements, reviews, accepted risks,
overrides, dependency approvals and the gate result. The agent asks before running `gh`,
because opening a PR publishes the branch. After the merge, the `atomforge-merged` CI
workflow sets `MERGED`. The agent can't set it.

## If something goes wrong mid-implement

| Situation | Do |
|---|---|
| The run went badly | `python3 .atomforge/scripts/af.py rollback atom-02 --yes` restores the begin checkpoint |
| Stop without changing status | `af.py abort atom-02` |
| Too many fix iterations → `BLOCKED` | A person runs `af.py unblock atom-02 --reason "…"` |

Next: [Bugs and small changes →](05-bugs-and-small-changes.md)

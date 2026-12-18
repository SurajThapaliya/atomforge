# Skill: github

Category: system · Test oracle: CI must be green · Applies: pull requests & reviews
When to use: read when opening, reviewing, or merging any pull request.

## Pull Requests

- One branch = one PR. Draft PR as soon as the first atom is committed.
- Title mirrors commit style: `feat(phase-NN): human-readable summary`.
- Body MUST use this template verbatim:

```markdown
## What
One paragraph — the change in plain language.

## Why
Links: SRS `docs/srs.md` (FR ids), ADRs `docs/decisions/ADR-NNNN`, plan `docs/plans/phase-NN`.

## How
Bullet the notable implementation choices (only ones a reviewer would question).

## Testing
- Runner: `<command>`
- New tests: <list>
- Suite result: <n passed / 0 failed>

## Checklist
- [ ] Every atom in this PR is VALIDATED (COMMITTED after merge)
- [ ] No OPEN HIGH findings in docs/atoms/reviews/
- [ ] No skill-file MUST violated
- [ ] No unrelated changes
```

## Reviews

- Respond to every review comment explicitly (fix, or explain why not) — never resolve silently.
- Review feedback that changes design = plan amendment or new ADR first, then code.
- Squash-merge only if the team requires it; otherwise preserve atom-level commits (they are
  the TDD audit trail).

## Branch protection (default branch)

- Require pull requests; block direct pushes and force pushes; include administrators.
- Require status checks: `atomforge-verify` (and your build/test job), up to date with the base.
- Require review from Code Owners (`.atomforge/ci/CODEOWNERS.example` → `.github/CODEOWNERS`):
  guardrails, the org compliance pack, review files and `.atomforge/` need their owners.
- Require conversation resolution; dismiss stale approvals when new commits are pushed.
- `atomforge-merged` (`.atomforge/ci/atomforge-merged.yml`) sets units MERGED after the merge.
  It finds units by the `[atom-NN]` / `[finding-NN]` tag anywhere in a commit message on the
  branch, so a squash merge must keep the per-commit subjects in its message (GitHub's
  default squash message does).

## CI

- A PR with red CI is not reviewable — fix or close.
- Never disable, skip, or `continue-on-error` a failing check to get green.

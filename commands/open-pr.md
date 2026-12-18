# Command: open-pr

Trigger: "open pr", "open a pull request", "raise the PR".
Gate: the units in the PR are COMMITTED (atoms) or COMMITTED (findings); the branch is pushed
or ready to push. Opening a PR publishes the branch: ask the user before running `gh`.
Purpose: a pull request whose description carries the traceability and the human decisions a
reviewer needs.

## Steps

1. Collect the units on this branch: commits since the default branch with `[atom-NN]` /
   `[finding-NN]` in the subject (`git log --format=%s <default>..HEAD`).
2. Build the description: `python3 .atomforge/scripts/af.py pr-body <unit>... --base
   $(git merge-base HEAD origin/<default>) > .atomforge/pr-body.tmp`. It lists the
   requirements (FR/NFR), ADRs and related findings each unit references, every review file
   with its unresolved HIGH count, every accepted or deferred risk with approver, second
   approver and expiry, READY overrides, new dependencies with their approval and license,
   and the commit gate per unit. Read it; add a short "Why" paragraph at the top if the
   commits do not say it already. Never remove the risk, override or dependency sections.
3. Show the user the title and body, and the exact command:
   `gh pr create --base <default> --title "<type(scope): summary>" --body-file .atomforge/pr-body.tmp`
   Run it only after the user says yes. Then delete `.atomforge/pr-body.tmp`.
4. Tell the user what the branch protection should require (see the `github` skill):
   `atomforge-verify` green, code-owner review, no direct pushes. After merge, CI's
   `atomforge-merged` workflow sets the units MERGED; the agent never does.

## Rules

- One PR per phase or coherent feature; do not mix unrelated units.
- A unit with a BLOCKED gate line goes in the PR only if the user says so; the line stays in
  the body.
- Never paste secrets, customer data or full test output into the PR body.

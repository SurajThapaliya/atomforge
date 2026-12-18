# 9. Existing Codebases and Teams

## Bringing AtomForge into an existing codebase

Setup never touches source. When it finds existing code, it does a one-time analysis and
writes `docs/codebase-analysis.md`:

- the stack and entry points,
- the architecture shape,
- the test runner, with a **baseline test result** (tests that were already failing are
  recorded and must not grow),
- conventions to respect.

It also fills `state.json.testRunner` and `state.json.stack`.

Then work as usual. For an existing product, `initial-setup` can describe the **next**
initiative rather than the whole system. Most teams start with findings (bugs, small
additions) and move to phases for bigger features.

## Working on branches with a team

- **Documents are the source of truth.** `state.json` is a cache of them plus settings.
- After a merge, or a conflict in `state.json`:
  ```bash
  python3 .atomforge/scripts/af.py doctor
  python3 .atomforge/scripts/af.py rebuild --preview   # see what would change
  python3 .atomforge/scripts/af.py rebuild             # human, in your terminal
  ```
  `rebuild` restores human approvals only from `.atomforge/audit.jsonl`, never from a
  document's Status line.
- **Branch-safe ids:** set `"ids": {"branchSafe": true}` in `state.json` and new units get
  ids like `atom-07.k3f9`, so two branches never allocate the same number.
- The append-only logs (`audit.jsonl`, `transitions.jsonl`, `events.jsonl`) merge by union
  through a managed `.gitattributes` block.

## CI: the verifier of record

Setup ships `.atomforge/ci/atomforge-verify.yml`. To use it:

1. Copy it to `.github/workflows/`.
2. **Pin every `uses:` to a full commit SHA.**
3. Make it a **required** check in branch protection.

It reads the test command and gate scripts from the **base** branch, so a PR can't weaken its
own gate. It re-runs the tests on a clean checkout, blocks unresolved HIGH findings, runs
gitleaks, runs `af_verify.py --ci` when evidence is committed, and posts a metrics summary.

`scripts/ci/atomforge-merged.yml` sets `MERGED` after a PR lands.

## CODEOWNERS

Copy `.atomforge/ci/CODEOWNERS.example` to `.github/CODEOWNERS` and assign real owners to at
least:

- `.atomforge/` (gate scripts, commands, settings),
- `.claude/settings.json` and `.claude/agents/`,
- `docs/atoms/reviews/` (HIGH acceptances),
- `docs/guardrails/org-compliance.md` (compliance team).

## Other AI harnesses

Everything is plain markdown. Copy the `CLAUDE.md` content into your harness's instruction
file (`AGENTS.md`, `.cursorrules`, …). The commands, state and CI gate work the same. There
is no PreToolUse hook outside Claude Code, so CI and CODEOWNERS carry more of the
enforcement. See `EXTENDING.md` in the framework folder.

Next: [Troubleshooting and FAQ →](10-troubleshooting-and-faq.md)

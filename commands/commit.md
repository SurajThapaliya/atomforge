# Command: commit

Trigger: "commit", "commit this", "generate the commit".
Gate: atom `VALIDATED` + `review-change` verdict clean (recommended flow) — or finding
`IMPLEMENTED` (`review-change` optional for findings, but recommended for extra scrutiny).
Always, with no override:
- no HIGH review finding that is OPEN or APPROVED (approved but not yet FIXED) — run
  `python3 .atomforge/scripts/af.py check-high` and refuse while it exits non-zero;
- the fresh-session Review Agent saw the code being committed — run
  `python3 .atomforge/scripts/af.py check-reviewed <unit>` and refuse while it exits non-zero
  (required for every atom and for risk-tagged findings; it passes with a note for low-risk
  findings that had no review session). Fix: `review` (→ `af.py review-session <unit>`). If
the user insists on committing an atom without a clean `review-change`, warn once, then obey —
record the override in the atom's log.

## Steps

1. Run `git status` + `git diff` to derive the message from what ACTUALLY changed — never
   from memory.
2. Build the message per Conventional Commits:
   - Format: `type(scope): subject [atom-NN]` or `type(scope): subject [finding-NN]`
   - `type` ∈ `feat | fix | test | refactor | docs | chore | perf | build`
   - `scope`: the dominant module/area; subject: imperative, lowercase, ≤ 72 chars, no period.
   - Breaking change → `type(scope)!:` + `BREAKING CHANGE:` footer.
   - Body (when the diff isn't self-evident): 1–3 bullets of WHY.
3. Show the proposed message to the user for approval before committing.
4. On approval:
   - `git add <explicit paths only>` (the atom's or finding's files + its updated docs).
     `git add .` is forbidden.
   - Commit. One atom or finding = one commit; never bundle units.
5. Set the unit's status `COMMITTED` with `python3 .atomforge/scripts/af.py transition <unit>
   COMMITTED` (it updates the doc + `state.json.atoms[...]` or
   `state.json.findings[...]`) — only after the commit exists: the gate hook refuses
   `COMMITTED` until a commit with `[unit]` in its subject is in `git log`. Report the short
   hash.
   - **Metrics** (only if `state.json.metrics.enabled`): append a `commit` event with the
     short `sha` and `override: true` if the user forced it past an unclean `review-change`.
     The event is written after the commit, so `events.jsonl` changes stay out of it — do
     not stage `.atomforge/metrics/` with the unit's files.
6. If the git skill is installed (`.atomforge/skills/git.md`), its rules apply on top of these.

## Example

> **User:** commit
> **Agent:** derives from the diff → proposes
> `feat(db): add tasks table migration with user_id index [atom-02]` → user approves →
> `git add migrations/001-tasks.ts migrations/001-tasks.test.ts docs/atoms/...` → commits →
> "`a1b2c3d` — atom-02 COMMITTED. Next: `review-atom atom-03`."

# Command: define-stack

Trigger: "define stack", "set the tech stack", "we'll use X and Y", or automatically required
before `create-plan` when `state.json.mode` or `state.json.stack` is empty.
Gate: SRS is READY (stack decisions belong after requirements are stable).

## Steps

1. Read `.atomforge/state.json` and `docs/srs.md`.
2. **Stack**: if the SRS declared a stack, present it for confirmation. Otherwise ask the user
   (frontend? backend? database? — one question, multi-part). For an existing codebase, the
   detected stack from `docs/codebase-analysis.md` is the default.
3. **Mode**: defaults to `normal` — do NOT ask. `state.json.mode = "normal"` unless the user
   explicitly requested TDD in this same invocation (e.g. "define-stack tdd", "define-stack
   --tdd", "use TDD for this project"). When defaulting, state it plainly: "Mode: normal
   (default) — say `define-stack tdd` before this to opt into test-first." When TDD was
   requested, confirm: "Mode: tdd (test-first, watch it fail) — as requested."
   - `tdd` — every atom is implemented test-first (RED → GREEN → REFACTOR, failure captured).
   - `normal` — implementation first, tests written in the same atom before it can validate.
4. **Test runner**: derive from the stack (`npm test`, `php artisan test`, `mvn test`, …),
   confirm with the user, store in `state.json.testRunner`.
5. Write `state.json`: `stack`, `mode`, `testRunner`.
   - **Metrics** (only if `state.json.metrics.enabled`): store the confirmed command in
     `metrics.testRunnerRaw`, and set `testRunner` to `.atomforge/scripts/af-test.sh <cmd>`
     (or `.atomforge/scripts/af-test.sh bash -c '<cmd>'` if it contains `&&`, `|`, `;`,
     redirects, or env assignments) so every test run is recorded as evidence. Tell the user.
6. Record the decision as an ADR: instantiate `.atomforge/blueprints/adr-blueprint.md` →
   `docs/decisions/ADR-0001-tech-stack.md` (or next free number) with the options considered.
7. Check `.atomforge/skills/`: if the chosen stack has no matching skill file installed, tell
   the user which skills the framework offers and that they can re-run setup to add them.

## Rules

- Changing stack or mode later = new superseding ADR + explicit user confirmation; existing
  READY plans/atoms affected must be flagged for re-review.

## Example

> **User:** define-stack
> **Agent:** "SRS §8 declares TypeScript + Postgres — confirm? Which backend framework?" →
> user: Express → "Mode: normal (default) — say `define-stack tdd` before this to opt into
> test-first." → writes `state.json` (stack/mode=normal/testRunner) +
> `docs/decisions/ADR-0001-tech-stack.md` → "Remembered. Next: `create-plan`."

> **User:** define-stack tdd
> **Agent:** "SRS §8 declares TypeScript + Postgres — confirm? Which backend framework?" →
> user: Express → "Mode: tdd (test-first, watch it fail) — as requested." → writes
> `state.json` (stack/mode=tdd/testRunner) + ADR-0001 → "Remembered. Next: `create-plan`."

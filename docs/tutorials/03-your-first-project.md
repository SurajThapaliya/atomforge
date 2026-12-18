# 3. Your First Project

The example builds a small **task tracker API** from scratch. You type the lines marked
**You**.

## Step 1: Write requirements (`initial-setup`)

Put a rough idea in `requirement.md` (a paragraph is enough), then:

> **You:** initial-setup requirement.md

The agent drafts `docs/srs.md` from the SRS blueprint: problem statement, actors,
`FR-1…FR-n`, `NFR-1…NFR-n`, acceptance scenarios and open questions. Status:
`IN-PROGRESS`.

You can also start from a plain description (`initial-setup a REST API for team tasks…`) or
from a READY PRD (`initial-setup prd-01`). See [tutorial 7](07-design-prd-guardrails.md).

## Step 2: Iterate until you're satisfied

> **You:** brainstorm. I'm not sure we need subtasks. What about recurring tasks?

The agent asks **one question at a time**, offers trade-offs and edits `docs/srs.md`
directly. Repeat for as many rounds as you need. Edit the file yourself too if you like.

## Step 3: Lock the SRS (`mark-ready srs`)

> **You:** mark-ready srs

Before it locks, the agent checks that no open question blocks the work and that every FR
has an acceptance scenario. Then `Status: READY` goes into the document and `state.json`.
From now on, new scope needs the SRS reopened. That's deliberate.

## Step 4: Choose stack and mode (`define-stack`)

> **You:** define-stack

The agent proposes a stack based on the SRS and asks you to confirm it, then asks for the
mode:

- **normal** (default): implement first, then the atom's tests. Validation refuses if the
  tests are missing or failing.
- **tdd**: write the test, run it, and **watch it fail** for the right reason, then
  implement, then refactor. Code written before its test is deleted.

Result: `state.json` holds `stack`, `mode` and `testRunner` (for example `npm test`), and
`docs/decisions/ADR-0001-tech-stack.md` records the decision.

## Step 5: Plan the phases (`create-plan`)

> **You:** create-plan

The agent first asks: *is this a whole feature (phases), or a quick bug or small addition?*
For a new project it is a feature. It writes 2–6 phase plans, such as
`docs/plans/phase-01-foundation.md` and `docs/plans/phase-02-task-crud.md`. Every item traces
to FR/NFR ids, and every FR lands in exactly one phase.

Review the plans and ask for changes:

> **You:** Move recurrence (FR-9) to a phase-03.

When a phase is right:

> **You:** mark-ready phase-01

## Step 6: Generate atoms (`create-atoms`)

> **You:** create-atoms phase-01

```
docs/atoms/phase-01/atom-01-project-scaffold.md
docs/atoms/phase-01/atom-02-db-schema-tasks.md
docs/atoms/phase-01/atom-03-health-endpoint.md
```

Each atom has a `## Files` list, **complete** test code, **complete** implementation code,
verification steps, a Review Log and an Implementation Log. Status: `DRAFT`.

Atom numbers are global. Phase-02's atoms continue from atom-04.

## Step 7: Check progress at any time

> **You:** status

```
SRS READY · mode tdd · phase-01 READY (atom-01 DRAFT, atom-02 DRAFT, atom-03 DRAFT)
next: review-atom atom-01
```

Next: [The atom loop →](04-the-atom-loop.md)

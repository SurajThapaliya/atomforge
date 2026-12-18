# Command: create-prd

Trigger: "create-prd", "create a PRD for X", "new product requirements for X".
Gate: setup complete only — independent of SRS status. Usable any time: for a brand-new
project's first PRD, or a later major initiative on an already-READY SRS.
Output: `docs/prd/prd-NN-<short-name>.md`.

## Steps

1. Read `.atomforge/state.json`.
2. Ask Socratic questions ONE at a time — problem/opportunity, target users & personas,
   goals & success metrics, user stories, in/out of scope. Prefer multiple-choice; surface at
   least one trade-off or alternative angle the user didn't mention. If the user gives full
   detail upfront, confirm scope back to them instead of re-asking what they already answered.
3. Instantiate `.atomforge/blueprints/prd-blueprint.md` → `docs/prd/prd-NN-<short-name>.md`
   (`NN` from `python3 .atomforge/scripts/af.py next-id prd`, which advances `state.json.nextPrd`). Status
   `IN-PROGRESS`. If `state.json.nextPrd` is absent (project upgraded from a pre-1.2.0
   install), initialize it to 1 before assigning.
4. Register in `state.json.prds`: `"prd-NN-<short-name>": { "status": "IN-PROGRESS",
   "file": "docs/prd/prd-NN-<short-name>.md" }`.
5. Present section by section (≤ 40 lines per chunk).
6. Tell the user: iterate by editing directly or re-running `create-prd`; lock with
   `mark-ready prd-NN`; feed into requirements with `initial-setup prd-NN-<short-name>` (drafts
   the SRS if none exists, or appends new FR/NFR ids if the SRS is already READY).

## Rules

- Never invents goals/metrics/personas — unknowns go to Open Questions.
- This command writes ONLY under `docs/prd/` and `state.json.prds`/`state.json.nextPrd`.

## Example

> **User:** create-prd for a referral program
> **Agent:** asks target users, one question at a time → goals (e.g. +10% signups via
> referral) → user stories → scope → writes `docs/prd/prd-02-referrals.md` (`IN-PROGRESS`) →
> "Lock with `mark-ready prd-02`; feed into requirements with `initial-setup prd-02-referrals`."

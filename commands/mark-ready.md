# Command: mark-ready

Trigger: "mark it ready", "mark-ready srs", "mark-ready design", "mark-ready phase-01",
"mark-ready atom-03", "I'm satisfied, lock it".
Purpose: the ONLY way a document's status becomes READY. Claude never sets READY on its own.

## Steps

1. Identify the target document:
   - `srs` → `docs/srs.md`
   - `design` → `docs/design/design-guide.md`
   - `prd-NN` → the matching file in `docs/prd/`
   - `db-schema` → `docs/db-schema.md`
   - `phase-NN` → the matching file in `docs/plans/`
   - `atom-NN` → the matching file in `docs/atoms/phase-*/`
   **Atoms are special:** a low-risk atom may be marked READY here; a high-risk atom (see
   `python3 .atomforge/scripts/af.py risk atom-NN`) is approved only by the human running
   `python3 .atomforge/scripts/af.py approve atom-NN` in their own terminal — the agent cannot
   do it (the gate hook blocks it). Tell the user that and stop. The same command approves a
   risk-tagged finding before `implement`.
   Guardrails files (`docs/guardrails/*.md`) and findings (`docs/findings/finding-NN-*.md`)
   are NEVER a valid target — guardrails have no document lock, findings have no READY gate at all
   (`DRAFT → IMPLEMENTED → COMMITTED` only). Guardrail rows are activated by a human with
   `af.py approve-guardrail <G-id>`. If ambiguous, ask.
2. Pre-flight check (report failures instead of marking):
   - SRS: no unresolved blocking Open Questions; every FR has ≥ 1 acceptance scenario; every
     line of the §5 NFR checklist is answered (an NFR id, or "n/a — <why>").
   - Design guide: no unresolved blocking Open Questions; every Assets Inventory path
     exists on disk under `docs/design/assets/`.
   - PRD: no unresolved blocking Open Questions; every user story has a goal/metric.
   - DB schema: no unresolved blocking Open Questions.
   - Plan: every phase item traces to an FR/NFR; stack and mode are set in state.json.
   - Atom: complete code blocks (no `...`/TODO placeholders), files listed, verification
     steps present, traces to a plan item.
3. If checks pass: set `Status: READY` in the document header AND update the matching entry
   in `.atomforge/state.json` (`srs.status`, `design.status`, `prds[...].status`,
   `dbSchema.status`, `plans[...]`, or `atoms[...].status`).
4. Confirm to the user what was locked and what the next command is.

## Rules

- READY is a statement by the HUMAN. If Claude finds the document deficient, it says so and
  waits — it does not refuse forever; the user may override with "mark ready anyway"
  — record it with `python3 .atomforge/scripts/af.py override <target> --reason "<the user's
  words>" --expires YYYY-MM-DD` (it stores who ran it, why, when and until when in
  `state.json.overrides`; the hook blocks hand-written `readyOverride` keys). `status` and
  `open-pr` list overrides; `doctor` warns when one expires. This override never applies
  to high-risk atoms: those need `af.py approve`.
- Editing a READY document requires explicit reopening; log the reopen in the document header
  (`Reopened: <date> — <reason>`).

## Example

> **User:** mark-ready phase-01
> **Agent:** pre-flight: every §3 item traces to an FR ✓, stack+mode set ✓ → sets
> `Status: READY` in `docs/plans/phase-01-foundation.md` and `state.json.plans` →
> "phase-01 locked. Next: `create-atoms phase-01`."

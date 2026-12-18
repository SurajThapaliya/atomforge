# PRD — {{INITIATIVE_NAME}}

- Status: IN-PROGRESS | READY
- Date: {{DATE}}  <!-- Reopened: <date> — <reason> (if ever) -->

> RULES: A PRD describes product framing for ONE major initiative — problem, users, goals,
> user stories. It is NOT the SRS: no testable FR/NFR ids live here. Once merged into
> `docs/srs.md` via `initial-setup`, this file's Merge Log records what happened; the PRD itself
> is never deleted — it stays as the initiative's product-level record.

## 1. Problem / Opportunity

One paragraph: what user/business problem this initiative addresses, and why now.

## 2. Target Users & Personas

| Persona | Description | Primary need |
|---|---|---|
| … | … | … |

## 3. Goals & Success Metrics

| Goal | Metric | Target |
|---|---|---|
| … | … | e.g. +15% activation |

## 4. User Stories

- As a {{persona}}, I want to {{action}}, so that {{benefit}}.

## 5. In Scope / Out of Scope

| In scope | Out of scope (explicitly) |
|---|---|
| … | … |

## 6. Open Questions

| # | Question | Blocking? | Resolution |
|---|---|---|---|
| 1 | … | yes/no | … |

All blocking questions MUST be resolved before the PRD can be marked READY.

## 7. Merge Log (append-only)

| Date | Merged into | FR/NFR ids produced |
|---|---|---|
| {{DATE}} | docs/srs.md | FR-12…FR-15 |

## 8. Readiness

- [ ] User ran `mark-ready prd-{{NN}}` (status set by that command only — never by the author)

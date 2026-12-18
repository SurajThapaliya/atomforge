# Database Schema — {{PROJECT_NAME}}

- Status: NONE | IN-PROGRESS | READY
- Date: {{DATE}}  <!-- Reopened: <date> — <reason> (if ever) -->

> RULES: This document is the single cumulative source of truth for the database schema.
> Every table/column/relationship traces to the phase or atom that introduced it. Once
> `state.json.dbSchema.status` is READY, any plan or atom touching persistence MUST source
> table/column definitions from here — a schema value not traceable to this file is a review
> finding (MEDIUM).

## 1. Tables

### {{table_name}}

| Column | Type | Constraints | Notes |
|---|---|---|---|
| id | {{type}} | PRIMARY KEY | … |

Relationships: {{e.g. belongs_to users via user_id}}
Indexes: {{e.g. index on user_id}}
Introduced by: {{phase-NN or atom-NN}}

## 2. Open Questions

| # | Question | Blocking? | Resolution |
|---|---|---|---|
| 1 | … | yes/no | … |

All blocking questions MUST be resolved before this document can be marked READY.

## 3. Change Log (append-only)

| Date | Phase/atom | What changed |
|---|---|---|
| {{DATE}} | phase-01 | Initial `users` table |

## 4. Readiness

- [ ] User ran `mark-ready db-schema` (status set by that command only — never by the author)

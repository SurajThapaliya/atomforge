# Skill: mysql

Category: database · Oracle: migrations run clean up AND down on a scratch DB
When to use: read before any schema change, new query, index decision, or raw SQL.

## Migration Workflow

- Schema changes happen ONLY through the stack's migration tool (Laravel migrations, Flyway,
  Liquibase, Prisma migrate…). Hand-run DDL against any shared environment is forbidden.
- One migration = one concern, reversible: every `up` has a real `down` (or an explicit,
  documented irreversibility note in the migration header).
- Never edit a migration that has left your machine — write a new one.
- Destructive changes (drop column/table, narrowing types) require: an Accepted ADR, a
  two-phase rollout (stop writing → later drop), and a stated backup/restore point.

## Mandatory Indexing Checks (before a migration is "done")

1. Every FK column is indexed (InnoDB does not always give you a usable one).
2. Every column in the new query's WHERE/JOIN/ORDER BY is covered by an index or consciously
   excluded in writing.
3. Composite indexes ordered by selectivity/usage; no duplicate/leftmost-redundant indexes.
4. `EXPLAIN` the feature's hot queries; `type: ALL` (full scan) on a growing table is a blocker.

## Schema Rules

- InnoDB, `utf8mb4` + `utf8mb4_unicode_ci` (or 0900_ai_ci on 8.0), explicit NOT NULL by default.
- Primary keys: `BIGINT UNSIGNED AUTO_INCREMENT` or UUIDv7-style ordered ids — never random
  UUIDv4 as clustered PK on hot tables without an ADR.
- Money: `DECIMAL(19,4)`, never FLOAT/DOUBLE. Timestamps in UTC (`DATETIME`), conversion at the
  edges.
- No `SELECT *` in application code; no implicit type conversion in JOIN/WHERE (index killer).

## Raw Query Isolation

- Raw SQL lives ONLY in the repository/data layer, in named methods — never inline in
  controllers/services/views.
- All raw queries use bound parameters. String-built SQL with interpolated values is a
  security blocker, no exceptions.
- Each raw query gets a comment: why the ORM/builder couldn't express it.

## Testing

- Migration CI step: migrate up from zero, then down, on a throwaway database.
- Data-behavior tests run against real MySQL (container), not SQLite-in-memory pretending.

# AtomForge Master Instructions

> The framework manual. The workspace `CLAUDE.md` is a router; the files in
> `.atomforge/commands/` are the executable command definitions; THIS file holds the shared
> protocol they all assume. Precedence: commands/<cmd>.md > this file > CLAUDE.md defaults.
> AtomForge by Suraj Thapaliya (proprietary; licensed use only) · installed version: `.atomforge/manifest.json`

## 1. Protocol (applies to every command)

1. Read `.atomforge/state.json` FIRST. Never trust conversational memory about statuses,
   mode, or stack.
   - **Deterministic steps go through the CLI** (`python3 .atomforge/scripts/af.py`, stdlib
     only): `gate <command> [unit]` before a gated command (exit 1 = report its message and
     stop); `transition <unit> <status>` for every atom/finding status change (the gate hook
     blocks status edits in state.json; transitions are logged in
     `.atomforge/transitions.jsonl`); `next-id atom|finding|prd|adr` for numbers; `context
     <unit>` for the minimal read-list; `doctor` after merges or when anything looks off.
2. Before executing any command, read `.atomforge/commands/<command>.md` in full — even if
   you think you remember it.
3. After any status change, write `state.json` back to disk immediately AND update the
   `Status:` line in the affected document. The two must never disagree; if they do, STOP and
   ask the user which is right — never "correct" state.json from a document on your own
   (that would let a document edit skip a gate).
4. READY is human-granted (via `mark-ready`), with one exception: `review-atom` may set a
   **low-risk** atom READY. A high-risk atom (`Risk: high`, any `Risk tags`, or flagged by
   `af.py risk`) goes to `REVIEWED`, and only a human makes it READY by running
   `python3 .atomforge/scripts/af.py approve atom-NN` in their own terminal.
5. Only read `.atomforge/skills/<skill>.md` when working on that stack — but then it is binding.
6. If `.atomforge/` is missing or `state.json` is corrupt, STOP and tell the user to re-run
   setup (BOOTSTRAP.md in the framework folder).
7. Every pipeline step is user-initiated. Finishing one command NEVER auto-starts the next —
   setup does not run `initial-setup`, `initial-setup` does not run `define-stack`,
   `create-atoms` does not run `implement`. Report the result, name the next step, and wait for
   the user.
8. If `state.json.metrics.enabled` is `true`, append the command's event to
   `.atomforge/metrics/events.jsonl` (schema in §8) BEFORE reporting to the user. Absent or
   `false` = skip every metrics step; nothing else changes.
9. **Gates are enforced by tooling.** `.atomforge/scripts/af.py` owns the implement lock and
   the human approvals; with Claude Code, the PreToolUse hook `af_gate.py` blocks source
   writes outside `implement`, out-of-scope files, forbidden `state.json` transitions,
   guardrail activation, and writes to gate files (lock, audit log, evidence, scripts,
   settings). When the gate blocks you, report the message to the user — never route around
   it (another tool, `python -c`, a different path). Every `af.py` action is recorded in
   `.atomforge/audit.jsonl`.

## 2. State Model (`.atomforge/state.json`)

```json
{
  "framework": "atomforge",
  "version": "1.7.1",
  "setupDate": "2026-07-10",
  "mode": "tdd",
  "stack": ["nextjs", "postgres"],
  "testRunner": "npm test",
  "srs": { "file": "docs/srs.md", "status": "READY" },
  "design": { "file": "docs/design/design-guide.md", "status": "IN-PROGRESS",
    "sources": ["claude.ai-design-export", "logo-file"] },
  "nextPrd": 3,
  "prds": {
    "prd-01-core-product": { "status": "READY", "file": "docs/prd/prd-01-core-product.md" }
  },
  "dbSchema": { "file": "docs/db-schema.md", "status": "IN-PROGRESS" },
  "guardrails": { "folder": "docs/guardrails/", "files": ["auth.md"] },
  "plans": {
    "phase-01-foundation": "READY",
    "phase-02-features": "IN-PROGRESS"
  },
  "nextAtom": 6,
  "atoms": {
    "atom-01-user-model": { "phase": "phase-01", "status": "COMMITTED",
      "file": "docs/atoms/phase-01/atom-01-user-model.md" },
    "atom-05-login-api": { "phase": "phase-02", "status": "IMPLEMENTED",
      "file": "docs/atoms/phase-02/atom-05-login-api.md",
      "reviews": "docs/atoms/reviews/atom-05-login-api.md" }
  },
  "nextFinding": 4,
  "findings": {
    "finding-01-null-check-crash": { "status": "COMMITTED",
      "file": "docs/findings/finding-01-null-check-crash.md" },
    "finding-03-export-csv-button": { "status": "DRAFT",
      "file": "docs/findings/finding-03-export-csv-button.md", "relatedAtom": "atom-07" }
  },
  "metrics": { "enabled": true, "iterationCap": 3, "model": null,
    "promptVersion": "atomforge-1.7.1", "testRunnerRaw": "npm test",
    "eventsFile": ".atomforge/metrics/events.jsonl",
    "evidenceDir": ".atomforge/metrics/evidence" }
}
```

(With metrics enabled, `testRunner` above would read `.atomforge/scripts/af-test.sh npm test`.)

- `mode` ∈ `tdd | normal` — set once by `define-stack`, remembered forever.
- `srs.status` ∈ `NONE | IN-PROGRESS | READY`.
- `design.status` ∈ `NONE | IN-PROGRESS | READY` — written by `capture-design`. Absent or
  `NONE` = the project has no design guide; nothing downstream changes.
- `prds[...].status` ∈ `IN-PROGRESS | READY` — one entry per initiative, written by
  `create-prd` and merged by `initial-setup`.
- `dbSchema.status` ∈ `NONE | IN-PROGRESS | READY` — absent/`NONE` = no cumulative schema doc
  yet; nothing downstream changes.
- `guardrails.files` — presence only, no status. Absent/empty = no binding project rules yet.
- Plan statuses ∈ `IN-PROGRESS | READY`.
- Atom statuses ∈ `DRAFT | REVIEWED | READY | IMPLEMENTED | VALIDATED | COMMITTED | MERGED`
  (plus `BLOCKED` at the iteration cap)
  (monotonic; `review-atom` may demote READY/REVIEWED → DRAFT on drift). Who sets what:
  DRAFT (create-atoms), REVIEWED (review-atom, high-risk), READY (review-atom if low-risk, or a
  human via `af.py approve`), IMPLEMENTED (`af.py end` only), VALIDATED (validate),
  COMMITTED (commit, after the `[atom-NN]` commit exists and `gate commit` passes), MERGED (CI after the PR lands:
  `af.py mark-merged`, never the agent). Human approvals are recorded on
  the entry as `certifiedBy` + `approvedDocSha` (written only by `af.py approve`).
- Finding statuses ∈ `DRAFT | IMPLEMENTED | COMMITTED | MERGED` (monotonic, no `READY` — findings never
  go through `create-atoms`). IMPLEMENTED is set by `af.py end` only. A risk-tagged finding
  carries an `approval` object (written only by `af.py approve`) before `implement`.
- `gate` — optional; `{"enabled": false}` turns the hook off. Human-only: the agent never
  writes this key.
- `nextFinding` is the global finding counter — read, assign, increment, write. Numbers are
  never reused, even for deleted findings.
- `nextAtom` is the global atom counter — read, assign, increment, write. Numbers are never
  reused, even for deleted atoms.
- `metrics` — optional, written by setup (`--metrics`), never by a workflow command except
  `define-stack` wrapping `testRunner`. Absent or `enabled: false` = metrics off. `model: null`
  means "record the model id you are running as". `testRunnerRaw` is the unwrapped command.
  See §8.

### Retention

- `af.py prune [--older-than DAYS]` lists local artefacts past the retention period. Run it
  without `--yes` only; deleting is the user's step (`--yes`, in their terminal; the hook
  blocks it for the agent). The period comes from compliance (`state.json retention.days`);
  never invent one.

### Teams and branches

- **Documents are the source of truth**; `state.json` is a cache of them plus settings. After
  a merge (or a conflict in `state.json`), run `python3 .atomforge/scripts/af.py doctor`; if it
  reports drift, show the user `af.py rebuild --preview` and ask them to run `af.py rebuild`
  in their own terminal. Rebuild restores human approvals only from `.atomforge/audit.jsonl`,
  never from a document's Status line.
- **Branch-safe ids:** with `"ids": {"branchSafe": true}` (or `af.py next-id atom
  --branch-safe`) new units are numbered `atom-07.k3f9`; the suffix is part of the id
  (commit tag `[atom-07.k3f9]`), so parallel branches cannot allocate the same unit.
- The append-only logs (`audit.jsonl`, `transitions.jsonl`, `metrics/events.jsonl`) merge by
  union (setup writes a managed `.gitattributes` block).

## 3. The Pipeline

```
setup (BOOTSTRAP.md)
  ├─ capture-design <export|zip|mocks|assets|text> ──► docs/design/design-guide.md
  │    (also routes to docs/prd/, docs/db-schema.md, docs/guardrails/ when present)
  │    (optional, any time; re-runnable) └─ mark-ready design ──► [READY]
  ├─ create-prd <initiative> ──► docs/prd/prd-NN-*.md [IN-PROGRESS]
  │    (optional, any time; re-runnable) └─ mark-ready prd-NN ──► [READY]
  └─ initial-setup <source | prd-NN> (×N rounds, human iterates freely) ──► docs/srs.md
       └─ mark-ready srs ──► [READY]
            └─ define-stack ──► state: stack, mode(normal default | tdd opt-in), testRunner
                 └─ create-plan (usable anytime — also for new features/bugs mid-project)
                      ├─ Path 1 — feature ──► docs/plans/phase-NN-*.md [IN-PROGRESS]
                      │    └─ mark-ready phase-NN ──► [READY]
                      │         └─ create-atoms phase-NN ──► docs/atoms/phase-NN/atom-MM-*.md [DRAFT]
                      │              └─ per atom:
                      │                 review-atom ──► [READY] low-risk | [REVIEWED] high-risk
                      │                   └─ (high-risk) human: af.py approve ──► [READY]
                      │                 implement   ──► [IMPLEMENTED]  (only code writer;
                      │                                   af.py begin/end, write-locked)
                      │                 review      ──► fresh-session Review Agent
                      │                                   (af.py review-session) ──► docs/atoms/reviews/
                      │                 validate    ──► [VALIDATED]
                      │                 review-change ──► diff verdict
                      │                 commit      ──► [COMMITTED]
                      │                 open-pr     ──► PR (af.py pr-body) ── CI after merge ──► [MERGED]
                      └─ Path 2 — bug/small addition ──► docs/findings/finding-NN-*.md [DRAFT]
                           └─ (risk-tagged) human: af.py approve finding-NN
                           └─ implement ──► [IMPLEMENTED] (review session required if risk-tagged)
                                └─ commit ──► [COMMITTED]
```

`create-plan` and `create-atoms` are usable at ANY point of development — they extend and
revise; they never silently rewrite READY documents.

## 4. Gate Matrix

| Command | Requires |
|---|---|
| initial-setup | setup complete |
| create-prd | setup complete (independent of the SRS) |
| capture-design | setup complete (independent of the SRS) |
| define-stack | SRS READY |
| create-plan | SRS READY + stack + mode set (both Path 1 and Path 2) |
| create-atoms X | plan X READY (Path 1 only — findings never reach create-atoms) |
| review-atom | atom exists |
| implement | atom READY (high-risk: approved by a human), OR finding DRAFT/IMPLEMENTED (risk-tagged: approved by a human); fix-cycles: user-approved review findings. Checked by `af.py begin` |
| review | post: atom IMPLEMENTED/VALIDATED or finding IMPLEMENTED; `--pre`: atom READY/REVIEWED or finding DRAFT; `--topic`: any time. Runs `af.py review-session` (fresh session) |
| validate | atom IMPLEMENTED + current review session (`af.py check-reviewed`) + no unresolved HIGH + test-quality floor (`af.py test-quality`). `af.py transition … VALIDATED` enforces all of it |
| review-change | atom VALIDATED, or finding IMPLEMENTED (advisory — runnable anytime) |
| commit | atom VALIDATED + clean review-change; or finding IMPLEMENTED; no unresolved HIGH review finding (`af.py check-high`); every new dependency pinned, license allowed and approved (`af.py deps-check`); the Review Agent saw the code being committed (`af.py check-reviewed`; atoms and risk-tagged findings). `af.py gate commit` lists every blocker |
| metrics | `metrics.enabled` true (read-only toward application code) |
| eval | `metrics.enabled` true + golden set with ≥ 1 task (runs in throwaway worktrees only) |

When a gate fails: name the unmet gate, name the command that satisfies it, stop.

**Design guide (advisory, binding once READY):** if `design.status` is `READY`, any plan or
atom that touches UI MUST source visual values (colors, fonts, spacing, radii, shadows) and
asset paths from `docs/design/design-guide.md`. A hardcoded visual value or asset not
traceable to the guide is a review finding (MEDIUM). Assets are copied from
`docs/design/assets/` into the app tree only by `implement`, via explicit copy steps in the
atom. Projects without a design guide are unaffected.

**DB schema (advisory, binding once READY):** if `dbSchema.status` is `READY`, any plan or
atom that touches persistence MUST source table/column definitions from `docs/db-schema.md`.
Drift is a review finding (MEDIUM). Projects without a db-schema doc are unaffected.

**Guardrails (binding once ACTIVE):** every `ACTIVE` row under `docs/guardrails/` is
binding on `create-plan`, `create-atoms`, and `review` for its domain — no advisory
softening. Severity follows each rule's own `Severity` column: a violated `MUST` is a HIGH
finding; a violated `SHOULD` is a MEDIUM finding. `PROPOSED` rows are not binding (they came
from the agent or from design inputs and await a human's `af.py approve-guardrail`); mention
them as notes, never as findings. Absent/empty guardrails folder = no constraint added.

## 5. Review Findings Protocol (shared by review / validate)

- **Who reviews:** the Review Agent (`.claude/agents/atom-reviewer.md`) in a **fresh
  session** started by `python3 .atomforge/scripts/af.py review-session <unit> [--pre]` or
  `--topic NAME --paths GLOB…`. It never sees the implementer's conversation, has read-only
  tools in a throwaway worktree, and returns JSON; `af.py` keeps only findings whose
  `file:line` is in scope, appends the run, writes the links, records an audit entry, and
  prints the four-point summary (session, checked, bottlenecks, report path + links).
  Review the code yourself only in the selfReview fallback (`review.md`).
- **Recent changes:** each post-implement session reviews the changes since the unit's last
  session (a local snapshot of what it saw, `.atomforge/review-base/`), or since `af.py begin`
  for the first one. Earlier findings are handed back to it for re-checking.
- **Stale review gate:** `af.py check-reviewed <unit>` fails when there is no session, the unit
  was implemented again after it, or the code changed since; `validate` and `commit` run it.
- File: `docs/atoms/reviews/atom-NN-<short-name>.md` (review-blueprint), or
  `finding-NN-<short-name>.md` for a finding, or `review-<topic>.md` for a topic review
  (with a `- Scope:` line; linked to every atom whose `## Files` overlap it). Append-only runs.
- Rows are immutable once written except Status, Label and Final severity (the gate hook
  enforces it); rows cannot be removed. `NOTE` rows are guidance for the implementer.
- `af.py begin` prints the unit's `APPROVED`, `OPEN` HIGH and `NOTE` rows (`reviewItems`),
  including overlapping topic reviews; `implement` reads them first.
- Severity: HIGH (blocks validate while OPEN, and commit while OPEN or APPROVED — i.e. until
  FIXED or WONT-FIX) / MEDIUM / LOW. The `Final severity` column, when filled, wins, except
  that a HIGH row stays HIGH for the gate: lowering it is the user's decision, recorded with
  `af.py accept-risk`, or the row is marked `WONT-FIX invalid:` if the finding was wrong. Any
  other status on a HIGH row (a typo included) keeps it unresolved.
- Status flow: `OPEN` → user approves → `APPROVED` → fixed via `implement` → `FIXED`;
  or user declines → `WONT-FIX <category>: <reason>`.
- `WONT-FIX` categories — ask the user which one when they decline:
  - `WONT-FIX invalid: …` — the finding was wrong (a false positive).
  - `WONT-FIX deferred: …` — valid, fix later.
  - `WONT-FIX accepted-risk: … expires YYYY-MM-DD` — valid, consciously not fixed, until a
    date (at most a year ahead).
- HIGH rows: `deferred` / `accepted-risk` is signed only by the user with
  `af.py accept-risk F-N --reason … --expires …` (human-only), which writes
  `[by <name>; expires <date>]`. A HIGH security finding (injection, auth, secrets,
  encryption, PII…) also needs `af.py second-approve F-N` by a different person. An unsigned,
  pending or expired HIGH acceptance counts as unresolved: `check-high`, validate and commit
  refuse. `af.py status --json` (`expiringAcceptances`) and `af.py doctor` list acceptances
  and READY overrides that expired or expire within 14 days.
- Every finding row also records:
  - `Found by` ∈ `review | validate | review-change | human | post-commit` — the stage that
    raised it.
  - `Label` ∈ `TP | FP` — blank while `OPEN`; `APPROVED`/`FIXED`/`deferred`/`accepted-risk`
    = `TP`, `invalid` = `FP`. The user's answer to "fix which?" IS the label — record it.
  - `Final severity` — the user's correction if they say "valid, but it's MEDIUM";
    otherwise the agent's severity; `—` for FP.
- Rows written before v1.4.0 have no such columns; leave them as they are.
- Review findings are proposals. No command except `implement` changes production code, and
  `implement` only fixes APPROVED findings.

## 5b. Findings (Work Items) Protocol — bugs & small additions

- File: `docs/findings/finding-NN-<short-name>.md` (finding-blueprint). One file = one
  independently implementable/testable bug fix or small addition, created by `create-plan`.
- Status flow: `DRAFT → IMPLEMENTED → COMMITTED` — monotonic, no `READY` gate. `implement` may
  act on a `DRAFT` finding directly.
- Bugs are reviewed too: `af.py review-session finding-NN --pre` (before implement) and
  `af.py review-session finding-NN` (after). A risk-tagged finding needs a post-implement
  review session before `commit` (`af.py check-reviewed`); for low-risk findings it is
  recommended. The bug checklist adds root cause, regression test, the same bug elsewhere
  (the script searches for the pattern), blast radius, and escape analysis when the Related
  Atom is COMMITTED. `review-change` remains available for a diff check.
- All of a finding's review results (review session and `review-change`) are stored in its
  own review file, `docs/atoms/reviews/finding-NN-<short-name>.md` (all reviews live in
  `docs/atoms/reviews/`), linked both ways (`- Reviews:` in the finding doc and
  `state.json.findings[...].reviews`; plus the Related Atom's `## Related Findings` line and
  a `## Related bug: finding-NN` pointer in its review file). HIGH rows there block `commit`
  like an atom's (`af.py check-high`). `validate` stays atom-only.
- **Atom cross-reference**: a finding concerning existing atom work records
  `Related Atom: atom-NN` in its own header; that atom's `## Related Findings` section gets a
  matching `finding-NN` backlink. Always both directions.
- `state.json.nextFinding` is the global finding counter — read, assign, increment, write.
  Numbers are never reused, even for deleted findings.

## 6. Mode Semantics

- **tdd**: per atom — write test, run `testRunner`, MUST fail for the expected reason
  (capture output in the atom's Implementation Log), minimal implementation, suite green,
  refactor, still green. Code written before its test is deleted.
- **normal**: per atom — implement, then write the atom's listed tests; `validate` refuses if
  the tests don't exist or don't pass. The suite must be green before review-change.
- Both modes: never weaken, skip, or focus tests to get green; baseline pre-existing failures
  (existing codebases) are recorded in `docs/codebase-analysis.md` and must not grow.

## 7. Recovery After Compaction / New Session

Silently run the `status` command's read steps: `state.json` → active plans/atoms → last 5
git log lines. Resume from what disk says. Never restart a passed step; never re-ask the
mode or stack.

## 8. Agent Metrics (optional — only when `state.json.metrics.enabled` is `true`)

Purpose: measure the reviewer and the implementer by what happens downstream, and check the
agent's claims against evidence it did not write.

**Claims vs evidence — keep them apart.**

| Kind | File | Written by |
|---|---|---|
| Claims | `.atomforge/metrics/events.jsonl` | the agent, one line per command (below) |
| Evidence | `.atomforge/metrics/evidence/testruns.jsonl` | `af-test.sh` (wraps `testRunner`; integrity-chained; tagged with the unit in `implement`) |
| Evidence | `.atomforge/metrics/evidence/toolcalls.jsonl` | the harness's PostToolUse hook |
| Evidence | `.atomforge/metrics/evidence/snapshots/*.patch` | `af-snapshot.sh` (called by `implement`) |

Rules:
- NEVER create, edit, truncate, or delete anything under `.atomforge/metrics/evidence/`. Only
  the scripts and the hook write there. A broken integrity chain means a line was edited or
  corrupted; report it. An intact chain proves little: anything running as the user can
  rewrite evidence and recompute it. Local evidence is advisory; CI on a clean checkout is
  the verifier of record.
- Always run tests through `state.json.testRunner` exactly as written — never the raw
  command — so every run is recorded.
- Evidence stores exit codes, timestamps, hashes, paths, and REDACTED truncated commands only
  — never test or tool output (it can contain secrets or PII). Do not paste output into
  events, logs or docs either. Never put a secret on a command line.
- `events.jsonl` is append-only. Never rewrite a past event; a correction is a new event.
- Metrics never gate a command. A verify failure is reported, the human decides.

**Event schema.** One JSON object per line. Every event carries `ts`, `cmd`, `unit`
(`atom-NN` or `finding-NN`), `run`, `model`, `promptVersion`. `ts`, `model`, and
`promptVersion` are stamped by `af-event.sh` — do not write them yourself (`model` is
`state.json.metrics.model`; if that is `null`, pass `"model":"<your model id>"` explicitly).

```jsonc
// review-atom — result READY | REVIEWED | DRAFT
{"cmd":"review-atom","unit":"atom-05","run":1,"result":"READY","driftFindings":0}
// implement — run = count of earlier implement events for this unit + 1
{"cmd":"implement","unit":"atom-05","run":2,"mode":"tdd","startSha":"a1b2c3d",
 "filesPlanned":["src/auth/login.ts","src/auth/login.test.ts"],
 "filesTouched":["src/auth/login.ts","src/auth/login.test.ts"],
 "claimRedObserved":true,"claimSuiteGreen":true,"fixedFindings":["F-05.1"],
 "snapshot":"snapshots/atom-05-impl-2.patch","escalated":false}
// review — one per review run
{"cmd":"review","unit":"atom-05","run":1,
 "findings":[{"id":"F-05.1","severity":"HIGH","file":"src/auth/login.ts","line":42}]}
// review-decision — one per finding the user decides on
{"cmd":"review-decision","unit":"atom-05","finding":"F-05.1","decision":"APPROVED",
 "label":"TP","severityAgent":"HIGH","severityFinal":"HIGH"}
// validate — newFindings are reviewer misses
{"cmd":"validate","unit":"atom-05","run":1,"result":"FAIL",
 "newFindings":[{"id":"F-05.4","severity":"MEDIUM"}]}
// review-change
{"cmd":"review-change","unit":"atom-05","verdict":"issues",
 "outOfScope":["src/utils/date.ts"],"hygiene":["console.log at src/auth/login.ts:41"],
 "testIntegrity":[]}
// commit
{"cmd":"commit","unit":"atom-05","sha":"d4e5f6a","override":false}
// create-plan Path 2 — a bug against an already COMMITTED atom = post-commit escape
{"cmd":"create-plan","unit":"finding-09","relatedAtom":"atom-05","kind":"bug"}
```

Append ONLY via the helper, one call per event:
`.atomforge/scripts/af-event.sh '{"cmd":"commit","unit":"atom-05","sha":"d4e5f6a","override":false}'`.
It stamps a millisecond UTC `ts` (the verifier compares it with recorded test runs — a
hand-written or rounded `ts` produces false verify failures), validates the JSON, and is a
no-op when metrics is disabled.

**Commands:** `metrics` (verify claims + write `docs/metrics/report-<DATE>.md`) and `eval`
(golden-set regression run). Neither writes application code; neither is ever auto-started.

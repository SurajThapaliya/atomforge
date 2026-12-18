# AtomForge Cheat Sheet

## Agent commands (type these in your AI agent)

| Command | Gate | Result |
|---|---|---|
| `status` | none | Where you are and what's next (read-only) |
| `initial-setup <file \| text \| prd-NN>` | setup done | Draft or iterate `docs/srs.md` |
| `create-prd <initiative>` | setup done | `docs/prd/prd-NN-*.md` |
| `capture-design <export \| zip \| mocks \| text>` | setup done | Design guide + assets (+ PRD/schema/guardrails from stated copy) |
| `mark-ready srs \| design \| prd-NN \| phase-NN` | pre-flight checks | Locks the document as READY |
| `define-stack` | SRS READY | Stack, mode (normal/tdd), testRunner, ADR-0001 |
| `create-plan` | SRS READY + stack + mode | Phase plans **or** a finding |
| `create-atoms phase-NN` | phase READY | Atoms with complete code (DRAFT) |
| `review-atom atom-NN` | atom exists | READY (low-risk) or REVIEWED (high-risk) |
| `implement atom-NN \| finding-NN` | atom READY / finding DRAFT | The only code writer → IMPLEMENTED |
| `review <unit> [--pre] \| <topic>` | see gate matrix | Fresh-session Review Agent → review rows |
| `validate atom-NN` | IMPLEMENTED + reviewed + no HIGH | VALIDATED |
| `review-change` | VALIDATED / finding IMPLEMENTED | Diff verdict |
| `commit` | all of the above | One `[unit]` commit → COMMITTED |
| `open-pr` | COMMITTED | PR with traceability body (asks before `gh`) |
| `metrics` / `eval` | metrics on | Report / golden-set run |

## `af.py` (run as `python3 .atomforge/scripts/af.py …`)

**Agent-usable:** `begin` `end` `abort` `risk` `status [--json]` `gate` `transition`
`next-id` `doctor` `context` `review-session` `check-reviewed` `check-high` `scan`
`deps-check` `test-quality` `pr-body` `override` `rollback … --yes` `rebuild --preview`
`prune` (preview only)

**Human-only (your terminal):** `approve` `approve-guardrail` `retire-guardrail` `unblock`
`rebuild` `repair` `prune --yes` `accept-risk` `second-approve` `approve-dep`

**CI-only:** `mark-merged`

## Statuses

```
Atom:     DRAFT → REVIEWED → READY → IMPLEMENTED → VALIDATED → COMMITTED → MERGED   (+ BLOCKED)
Finding:  DRAFT → IMPLEMENTED → COMMITTED → MERGED
Review row: OPEN → APPROVED → FIXED   |   WONT-FIX invalid / deferred / accepted-risk
Guardrail:  PROPOSED → ACTIVE → SUPERSEDED (retire-guardrail)
```

## Commit format

```
type(scope): subject [atom-NN]        feat, fix, refactor, test, docs, chore …
```

## Where things live

```
.atomforge/state.json        truth for statuses and settings
docs/srs.md                  requirements
docs/plans/                  phases
docs/atoms/phase-NN/         atoms
docs/findings/               bugs / small additions
docs/atoms/reviews/          every review run and finding row
docs/decisions/              ADRs (append-only)
.atomforge/audit.jsonl       every af.py action
```

# finding-{{NN}}-{{short-name}}

- Status: DRAFT | IMPLEMENTED | COMMITTED
- Risk: low | high
- Risk tags: [] (any of: auth, pii, money, migration, crypto, infra, external; any tag → Risk: high)
- Kind: bug | small-addition
- Related Atom: atom-{{MM}} (or "none")
- Reviews: none (set by `review-change`: `docs/atoms/reviews/finding-{{NN}}-{{short-name}}.md`)
- Mode: tdd | normal (from state.json — do not choose per finding)
- Created: {{DATE}}

> RULES: A finding is one small, independently implementable and testable bug fix or addition —
> lighter-weight than an atom, no phase/create-atoms detour, no READY gate. Code blocks are
> COMPLETE — no `...`, no "similar to above", no TODOs. If it turns out to need multiple
> independently testable pieces, it should have been escalated to a phase during `create-plan`
> — flag it and stop rather than force it through. A risk-tagged finding needs a human
> approval (`af.py approve finding-NN`) before `implement` and `review-change` before `commit`.

## Description

1–3 sentences: what's broken or missing, and what exists once this is done.

## Root Cause / Rationale

For a bug: what actually causes it (file:line if known). For an addition: why this is needed.

## Files

| Path | Action |
|---|---|
| `exact/path/file.ts` | create / modify |
| `exact/path/file.test.ts` | create / modify |

## Tests ({{tdd: write & fail FIRST | normal: must exist before commit}})

```{{lang}}
// complete test code — runnable as-is
```

Expected first run ({{tdd mode}}): FAILS with `{{exact expected failure}}`

## Implementation

```{{lang}}
// complete implementation code — runnable as-is
```

Notes: only what a junior implementer would trip on (gotchas, ordering, imports).

## Verification

1. Run `{{testRunner}}` → full suite green.
2. {{observable check: command + expected output, endpoint + expected response, UI state}}

## Implementation Log

<!-- implement appends here: <date> — files touched — tests run — result — deviations -->

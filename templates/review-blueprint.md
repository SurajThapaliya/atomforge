# Review Findings — atom-{{NN}}-{{short-name}} (or finding-{{NN}}-{{short-name}})

- Atom: `docs/atoms/phase-{{NN}}/atom-{{NN}}-{{short-name}}.md`
  (for a finding's review file use instead: `- Finding: docs/findings/finding-{{NN}}-{{short-name}}.md`
  and `- Related Atom: atom-{{MM}}` or `none`)
- Append-only: new review/validation runs ADD sections; never delete or rewrite old findings.

> Severity: **HIGH** = correctness/security/data-loss — blocks `validate` and `commit` while
> OPEN. **MEDIUM** = should fix before phase ends. **LOW** = polish/improvement.
> Status: `OPEN` → (`APPROVED` → `FIXED`) | `WONT-FIX invalid: <reason>` |
> `WONT-FIX deferred: <reason>` | `WONT-FIX accepted-risk: <reason> expires YYYY-MM-DD`.
> HIGH rows: deferred / accepted-risk only via `af.py accept-risk` (human; security HIGH also
> `af.py second-approve`), which appends `[by <name>; expires <date>]`.
> Found by: `review | validate | review-change | human | post-commit`.
> Label: blank while OPEN; `TP` for APPROVED / FIXED / deferred / accepted-risk; `FP` for
> `WONT-FIX invalid`. Final severity: the user's correction, else the agent's; `—` for FP.

## Run: {{DATE}} — source: review | validate | review-change

| ID | Severity | Finding (with evidence: file:line) | Suggested fix | Status | Found by | Label | Final severity |
|---|---|---|---|---|---|---|---|
| F-{{NN}}.1 | HIGH | … | … | OPEN | review | | |
| F-{{NN}}.2 | MEDIUM | … | … | OPEN | review | | |
| F-{{NN}}.3 | LOW | … | … | OPEN | review | | |

Notes: {{anything that isn't a discrete finding — observations, deferred questions}}

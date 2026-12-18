# 6. Human Approvals and Risk

Some decisions must be made by a person. AtomForge enforces this. These `af.py` subcommands:

- refuse to run inside Claude Code (they detect `CLAUDECODE`),
- refuse to run without an interactive terminal,
- are blocked by the gate hook if the agent tries them,
- are recorded in `.atomforge/audit.jsonl` with your name, the time and `HEAD`.

Run them **in your own terminal** from the project root.

## The human-only commands

| Command | When |
|---|---|
| `af.py approve atom-NN` | A high-risk atom is `REVIEWED` and you have read it → `READY` |
| `af.py approve finding-NN` | A risk-tagged finding needs approval before `implement` |
| `af.py accept-risk F-N --reason "…" --expires YYYY-MM-DD [--kind deferred]` | You decide not to fix a HIGH review row now. The expiry is at most a year away. |
| `af.py second-approve F-N` | A HIGH **security** acceptance needs a second, different person |
| `af.py approve-guardrail G-ID [--compliance-signoff "…"]` | A `PROPOSED` guardrail rule becomes binding (`ACTIVE`). Regulatory rows need compliance sign-off. |
| `af.py retire-guardrail G-ID --reason "…"` | Retire a rule (its status becomes `SUPERSEDED <date>`) |
| `af.py approve-dep name@version --reason "…" [--license SPDX] [--license-exception]` | Approve a new dependency (it must be pinned; the license is checked) |
| `af.py unblock unit --reason "…"` | The unit hit the iteration cap (`BLOCKED`) |
| `af.py repair unit --use doc\|state --reason "…"` | `state.json` and the document disagree on a status |
| `af.py rebuild` | Rebuild `state.json` from the docs after a merge (`--preview` is agent-usable) |
| `af.py prune --older-than DAYS --yes` | Delete old evidence, snapshots and backups. Without `--yes` it only previews. |

Prefix each with `python3 .atomforge/scripts/`.

## How risk is decided

`af.py risk atom-NN` prints `low` or `high` and the reasons. A unit is high-risk when its
document says `Risk: high`, has any `Risk tags` (for example auth, payments, PII, migration),
or the script flags its files or content.

## What happens if you approve and then the doc changes?

`af.py approve` records `approvedDocSha`. If the document changes after approval,
`af.py begin` refuses, and you approve again. You approve the plan you actually read.

## HIGH review findings: the rules

- A HIGH row blocks `validate` while it is `OPEN`, and blocks `commit` while it is `OPEN` or
  `APPROVED`.
- It is resolved only by `FIXED`, `WONT-FIX invalid: …`, or a **signed, unexpired**
  `WONT-FIX accepted-risk|deferred: …`.
- The agent can't lower a HIGH row's Final severity. Lowering it is your decision, recorded
  through `accept-risk`.
- Expired acceptances block again. `af.py status --json` and `af.py doctor` list the ones
  that expire within 14 days.

## Overrides

`af.py override <target> --reason "…" --expires YYYY-MM-DD` records a READY override: who,
why, when and until when. If the agent ran it, the record says `agent`. An override is a
record, not an approval.

## The honest limit

The hook stops the agent's tools. It can't stop a script that the agent writes elsewhere and
runs as you. That is why the CI verifier (reading gate scripts from the **base** branch),
branch protection and CODEOWNERS are the backstop. See
[tutorial 9](09-existing-codebases-and-teams.md).

Next: [Design, PRDs and guardrails →](07-design-prd-guardrails.md)

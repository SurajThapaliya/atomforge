# Guardrails — {{DOMAIN_NAME}}

- Domain: {{domain}} (file: `docs/guardrails/{{domain}}.md`)
- Date: {{DATE}} (first captured)

> RULES: Guardrails are project-specific binding rules and validation constraints — treated as
> binding MUSTs by `create-plan`, `create-atoms`, and `review`, exactly like a skill file —
> but ONLY rows whose Status is `ACTIVE`. The agent (including `capture-design`) adds rows as
> `PROPOSED`; a human makes them `ACTIVE` with `python3 .atomforge/scripts/af.py
> approve-guardrail <G-id>` (rows that read as regulatory — TRID, ECOA/Reg B, HMDA, FCRA, APR,
> disclosures, licensing… — also need `--compliance-signoff`). Rows are append-only: the agent
> never edits or removes an ACTIVE row (the gate hook refuses it); a human retires one with
> `af.py retire-guardrail <G-id> --reason …`, which marks it `SUPERSEDED <date>`.

## Rules

| ID | Statement | Severity | Source | Status |
|---|---|---|---|---|
| G-{{NN}}.1 | {{e.g. Passwords MUST be 12+ characters}} | MUST | capture-design run {{DATE}} | PROPOSED |

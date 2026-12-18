# 7. Design, PRDs and Guardrails

These inputs are optional. They can be added at any time, and the rest of the pipeline uses
them once they are READY or ACTIVE.

## PRDs: product framing (`create-prd`)

> **You:** create-prd customer self-service portal

This writes `docs/prd/prd-01-customer-portal.md` with the problem, personas, goals, user
stories and scope. When it's right:

> **You:** mark-ready prd-01
>
> **You:** initial-setup prd-01

The SRS is drafted from the PRD. A later initiative gets `prd-02`, and `initial-setup prd-02`
merges it into the existing SRS (reopening it if needed).

## Design (`capture-design`)

> **You:** capture-design ~/Downloads/portal-design-export.zip

Inputs can be a design export (folder or zip), mock images, a logo, brand CSS, fonts, or a
written description. The design-capture subagent writes:

- `docs/design/design-guide.md`: tokens (colors, type, spacing, radii, shadows),
  components and page blueprints,
- `docs/design/assets/`: logo, CSS, images and fonts,
- and, **only from copy the design actually states**: a PRD, `docs/db-schema.md` tables and
  `docs/guardrails/` rules.

> **You:** mark-ready design

Once the design is READY, UI atoms must take their visual values and asset paths from the
guide. A hardcoded color is a MEDIUM review finding. If you work with designers, give them
[designer-brief.md](../designer-brief.md) so their exports carry real copy, data fields and
rules.

## Database schema

`docs/db-schema.md` is cumulative. `create-plan` merges each phase's schema changes into it.
Once READY, persistence atoms must use its table and column names. Drift is a MEDIUM
finding.

## Guardrails: project rules that bind

`docs/guardrails/<domain>.md` holds rules like:

```
| G-AUTH-1 | MUST | Passwords hashed with a memory-hard KDF | ACTIVE |
| G-AUTH-2 | SHOULD | Lock account after N failed logins   | PROPOSED |
```

- The agent may only **propose** rules (`PROPOSED`). They aren't binding.
- A person activates them: `af.py approve-guardrail G-AUTH-2`.
- `ACTIVE` rules bind `create-plan`, `create-atoms` and `review`. A broken MUST is a HIGH
  finding and a broken SHOULD is a MEDIUM finding.

### Organization compliance pack

For regulated teams, start from `templates/compliance-guardrails-template.md` in the
framework folder. Have legal and compliance replace or confirm every row, then install it:

```bash
bash ~/tools/atomforge/bootstrap.sh ~/work/portal --guardrail-pack ./org-compliance.md
```

It lands at `docs/guardrails/org-compliance.md`, marked as owned by compliance. The agent
can't edit it, each row needs `approve-guardrail … --compliance-signoff "<reviewer/ticket>"`,
and the file should be assigned to compliance in CODEOWNERS.

Next: [Metrics and eval →](08-metrics-and-eval.md)

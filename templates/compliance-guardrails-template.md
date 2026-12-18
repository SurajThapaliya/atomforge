<!-- atomforge:owner=compliance -->
# Guardrails — Organization compliance pack

- Owner: {{COMPLIANCE_TEAM}} (CODEOWNERS: `/docs/guardrails/org-compliance.md`)
- Version: {{PACK_VERSION}} · Approved: {{APPROVAL_TICKET}} · Date: {{DATE}}
- Installed by: `bootstrap.sh --guardrail-pack <file>` / `bootstrap.ps1 -GuardrailPack <file>`

> OWNERSHIP: this file belongs to the organization's security/compliance team. The agent never
> edits it (the gate hook refuses any change, including new PROPOSED rows); project-specific
> rules go in another file under `docs/guardrails/`. Every row needs
> `af.py approve-guardrail <G-id> --compliance-signoff '<reviewer / ticket>'` before it binds.
>
> TEMPLATE: the statements below are a STARTING DRAFT for legal/compliance to replace or
> confirm. They are not legal advice and are not binding until compliance signs them off.
> Replace every `{{…}}` placeholder; delete rows that do not apply.

## Rules

| ID | Statement | Severity | Source | Status |
|---|---|---|---|---|
| G-ORG.1 | Nonpublic personal information (NPI) MUST NOT appear in logs, URLs, error messages, analytics events, or test fixtures; use masked or synthetic values (GLBA). | MUST | org pack {{PACK_VERSION}} | PROPOSED |
| G-ORG.2 | Security-relevant events (sign-in, failed sign-in, permission denied, data export, admin changes) MUST be logged with actor, action, target, time and outcome, and without NPI or secrets. | MUST | org pack {{PACK_VERSION}} | PROPOSED |
| G-ORG.3 | Service accounts, database users and API tokens MUST have only the permissions the feature needs (least privilege); no shared admin credentials in application code or config. | MUST | org pack {{PACK_VERSION}} | PROPOSED |
| G-ORG.4 | Credentials MUST be read at runtime from {{APPROVED_SECRETS_MANAGER}}; never committed, logged, or passed on command lines. | MUST | org pack {{PACK_VERSION}} | PROPOSED |
| G-ORG.5 | NPI MUST be encrypted in transit (TLS {{MIN_TLS_VERSION}} or later) and at rest with keys managed by {{APPROVED_KMS}}. | MUST | org pack {{PACK_VERSION}} | PROPOSED |
| G-ORG.6 | Data retention and deletion MUST follow {{RETENTION_SCHEDULE}} for each data class; code MUST NOT keep NPI longer than the schedule allows. | MUST | org pack {{PACK_VERSION}} | PROPOSED |
| G-ORG.7 | Sending customer data to a new third-party service MUST have a completed vendor risk assessment ({{VENDOR_RISK_PROCESS}}) before the code is merged. | MUST | org pack {{PACK_VERSION}} | PROPOSED |
| G-ORG.8 | Access to production data from development tools (including AI agents) MUST follow {{PROD_DATA_ACCESS_POLICY}}; non-production environments use synthetic or masked data. | MUST | org pack {{PACK_VERSION}} | PROPOSED |

# Skill: secrets

Category: security · Test oracle: `gitleaks` (local and CI) · Applies: every file, config
and command.
When to use: before writing config, connection code, tests with credentials, CI files or
docs; before `review-change` and `commit`. Installed in every project by default.

## Rules

- No secret in code, config, tests, docs, commit messages, logs or command lines: API keys,
  passwords, tokens, private keys, connection strings with credentials, signed URLs.
- Read secrets at runtime from environment variables populated by the org's approved secrets
  manager, or from the platform's secret store. The code names the variable, never the value.
- `.env` files are local only: `.env*` in `.gitignore`, a committed `.env.example` with
  placeholder values (`DB_PASSWORD=changeme-placeholder`).
- Tests use obviously fake values (`test-token-not-real`) or a test secret store.
- Never print a secret to find a bug. Log that a value is present (`token set: yes`), not the
  value. Redact before writing evidence or logs.
- Hostnames, IPs and account ids of real environments are configuration too: placeholders in
  code and docs (`db.example.internal`).

## If a secret was committed

1. Stop. Tell the user. Do not try to rewrite history yourself.
2. The secret owner rotates it first (removing it from git does not make it safe).
3. Then history cleanup and a security incident record, per the org's process.

## Checks

- `review-change` runs `af.py scan <unit>`, which calls `gitleaks` (with `--redact`) on the
  unit's files when it is installed; every hit is a HIGH row. The CI template runs gitleaks
  on every PR.
- A finding row records rule id and `file:line` only; never the matched value.

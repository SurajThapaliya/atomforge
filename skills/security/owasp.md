# Skill: owasp

Category: security · Test oracle: a failing test per finding (negative test) · Applies: every
atom that handles input, auth, sessions, files, outbound calls or customer data.
When to use: read before writing or reviewing any code on a request path, and before
`review`, `validate` and `review-change`. Installed in every project by default.

This is a checklist, not a substitute for the org's security standards. Where a guardrail in
`docs/guardrails/` is stricter, the guardrail wins.

## Input and output (OWASP A03 Injection, A10 SSRF)

- Database access uses parameterized queries or the ORM's bound parameters. No string
  concatenation or template literals into SQL, LDAP, XPath, shell or `eval`.
- Shell: avoid it. If unavoidable, pass an argument array (no `shell=True`, no
  `exec(string)`), and allowlist the command.
- Validate every external input at the boundary: type, length, range, format, allowlist of
  values. Reject, do not "clean".
- Output encoding by context (HTML, attribute, JS, URL). Framework auto-escaping stays on;
  `dangerouslySetInnerHTML`, `v-html`, `{!! !!}`, `|safe` need a review note.
- Outbound HTTP to a URL built from input: allowlist hosts, block private/link-local ranges,
  no redirects to other hosts.

## Authentication and sessions (A07)

- Use the platform's identity provider or framework auth; never hand-rolled password
  hashing (if unavoidable: argon2id / bcrypt with a cost the org sets).
- Sessions: `Secure`, `HttpOnly`, `SameSite` cookies; rotate on login and privilege change;
  server-side expiry.
- Rate-limit login, password reset and OTP endpoints; same response for "no such user" and
  "wrong password".

## Authorization (A01 Broken access control)

- Every endpoint and every data query checks the caller's right to THAT record (object-level
  authorization), not just "is logged in".
- Deny by default; least privilege for service accounts and DB users.
- IDs from the client are untrusted: look the record up scoped to the caller.

## Cryptography and data (A02)

- TLS for every connection that leaves the process (DB, queues, HTTP). No
  `verify=False`, `rejectUnauthorized: false`, `InsecureSkipVerify`.
- Use the platform KMS / approved library; no custom crypto, no ECB, no MD5/SHA-1 for
  security, random from a CSPRNG.
- Customer data (NPI/PII: names, SSNs, account and loan numbers, income, credit data) is
  never logged, never put in URLs, never sent to third parties unless an approved data flow
  says so. Mask in logs (`***-**-1234`).

## Errors, logging, monitoring (A09)

- Errors to clients are generic; details go to server logs with a correlation id.
- Security events are logged (login success/failure, permission denied, admin actions) with
  who / what / when, and without secrets or customer data.

## Configuration and components (A05, A06)

- No default credentials, debug endpoints or verbose errors in non-dev builds.
- Security headers per the framework's guide (CSP, HSTS, X-Content-Type-Options).
- New dependencies follow the `dependencies` skill.

## Review rule

- Each item above that the diff violates is a finding: HIGH when it is exploitable from
  outside or exposes customer data, MEDIUM otherwise. Mark the finding text with the
  OWASP id (e.g. "A03 injection") so `af.py accept-risk` treats it as a security finding.

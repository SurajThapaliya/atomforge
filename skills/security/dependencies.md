# Skill: dependencies

Category: security · Test oracle: `af.py deps-check`, `osv-scanner` / `npm audit` /
`pip-audit` · Applies: any change to a dependency manifest or lockfile.
When to use: before adding, upgrading or removing a package; before `review-change` and
`commit`. Installed in every project by default.

## Adding a dependency

1. Prefer the standard library or an already-approved package. Every new package is supply
   chain risk and vendor risk.
2. Pin an exact version: `"left-pad": "1.3.0"` (no `^`, `~`, `*`, ranges or tags);
   `requests==2.32.3`; Go modules are pinned by `go.mod` + `go.sum`. Commit the lockfile.
3. Check the license against `state.json dependencyPolicy.allowedLicenses` (default: MIT,
   Apache-2.0, BSD-2-Clause, BSD-3-Clause, ISC; the real list is legal's decision).
4. Check known vulnerabilities: `af.py scan <unit>` runs `osv-scanner`, `npm audit` or
   `pip-audit` when installed.
5. A human approves it: `af.py approve-dep <name>@<version> --reason "…"` in their own
   terminal (`--license X` when the license cannot be read locally,
   `--license-exception` for a license outside the allowed list, with legal's ticket in the
   reason). `af.py deps-check` and `af.py gate commit` refuse until every new or changed
   dependency is pinned and approved.

## Upgrading

- Same rules for the new version (approval is per `name@version`).
- Read the changelog for breaking and security changes; run the full suite.

## Removing

- Remove the import and the manifest entry in the same atom; regenerate the lockfile.

## Never

- Install from a URL, git branch or local tarball without a pinned commit and approval.
- Disable lockfile integrity checks or audit warnings to make a build pass.

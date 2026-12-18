#!/usr/bin/env bash
# make-sums.sh: write SHA256SUMS over the files a release ships (P1-7).
# Run from a clean checkout of the tag being released; bootstrap.sh / bootstrap.ps1 verify
# every listed file before installing and refuse on a mismatch.
# Signing: publish SHA256SUMS with a detached signature made with the org's approved
# signing key (e.g. `minisign -Sm SHA256SUMS` or `gpg --detach-sign SHA256SUMS`); setup does
# not check signatures itself — verify SHA256SUMS.sig before running setup.
set -euo pipefail
FW="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$FW"
if command -v sha256sum >/dev/null 2>&1; then SUM="sha256sum"; else SUM="shasum -a 256"; fi
{
  for f in bootstrap.sh bootstrap.ps1 VERSION LICENSE README.md BOOTSTRAP.md CHANGELOG.md EXTENDING.md; do
    [ -f "$f" ] && echo "$f"
  done
  find agents commands core scripts skills templates -type f \
    ! -name '*.pyc' ! -path '*/__pycache__/*' ! -name '.DS_Store' ! -name '*.bak.*' | LC_ALL=C sort
} | while IFS= read -r f; do $SUM "$f"; done > SHA256SUMS.tmp
mv SHA256SUMS.tmp SHA256SUMS
echo "SHA256SUMS: $(wc -l < SHA256SUMS | tr -d ' ') files"

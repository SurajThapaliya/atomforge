#!/usr/bin/env bash
# run_all.sh: every framework test suite (P1-6). Exit 0 = all green.
#   bash tests/run_all.sh            fast suites (no Docker): lint, contract, P0, P1
#   bash tests/run_all.sh --docker   also PowerShell 7 (incl. sh/ps1 parity) and bash 3.2
# The pty-based human-approval tests use BSD `script` syntax: run on macOS (CI: macos job).
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOG="$(mktemp -d)"; trap 'rm -rf "$LOG"' EXIT
FAILED=()
run() {  # name command...
  local name="$1"; shift
  if "$@" >"$LOG/$name.log" 2>&1; then
    printf '  pass  %-18s %s\n' "$name" "$(tail -1 "$LOG/$name.log")"
  else
    printf '  FAIL  %-18s %s\n' "$name" "$(tail -1 "$LOG/$name.log")"
    grep -E '^\s+FAIL|DOC-LINT' "$LOG/$name.log" | head -10 | sed 's/^/        /'
    FAILED+=("$name")
  fi
}
run doc_lint         python3 "$HERE/doc_lint.py"
run hook_contract    bash "$HERE/hook_contract.sh"
run p0_regress       bash "$HERE/p0_regress.sh"
run p0_review_fixes  bash "$HERE/p0_review_fixes.sh"
run p1_review        bash "$HERE/p1_review.sh"
run p1_core          bash "$HERE/p1_core.sh"
run p1_review_fixes  bash "$HERE/p1_review_fixes.sh"
if [ "${1:-}" = "--docker" ]; then
  run ps1_parity     bash "$HERE/ps1/run.sh"
  run bash32         bash "$HERE/bash32.sh"
fi
if [ "${#FAILED[@]}" -eq 0 ]; then echo "all suites green"; exit 0; fi
echo "failed: ${FAILED[*]}"; exit 1

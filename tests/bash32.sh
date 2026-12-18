#!/usr/bin/env bash
# bash32.sh: bootstrap.sh under bash 3.2 (stock macOS) in Docker (P1-6). Needs Docker.
# The bash:3.2 image has no python3 or git: this checks the shell itself, and that setup
# degrades with warnings (no gate hook, no file hashes) instead of failing.
set -euo pipefail
FW="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
docker run --rm -v "$FW:/fw:ro" bash:3.2 bash -c '
  set -u; P=0; F=0
  ok(){ P=$((P+1)); echo "  ok   $1"; }; bad(){ F=$((F+1)); echo "  FAIL $1"; [ -n "${2:-}" ] && echo "       $2"; }
  bash --version | head -1
  mkdir -p /t && bash /fw/bootstrap.sh /t --skills git,typescript --harness claude >/tmp/o.txt 2>&1; RC=$?
  [ "$RC" = 0 ] && ok "fresh install exit 0 under bash 3.2" || bad "fresh install" "$RC $(tail -5 /tmp/o.txt)"
  [ -f /t/.atomforge/state.json ] && [ -f /t/.atomforge/skills/owasp.md ] && [ -f /t/.atomforge/skills/typescript.md ] \
    && ok "state, stack skill and security skills installed" || bad "files installed"
  grep -q "python3 not found" /tmp/o.txt && ok "warns that the gate needs python3" || bad "python3 warning" "$(cat /tmp/o.txt | tail -5)"
  bash /fw/bootstrap.sh /t --skills git --harness claude >/tmp/o2.txt 2>&1 && [ "$(grep -c "ATOMFORGE:BEGIN" /t/CLAUDE.md)" = 1 ] \
    && ok "re-run idempotent under bash 3.2" || bad "re-run" "$(tail -3 /tmp/o2.txt)"
  echo "bash32: $P passed, $F failed"; [ "$F" -eq 0 ]'

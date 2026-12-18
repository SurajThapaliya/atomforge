#!/usr/bin/env bash
# af-snapshot.sh — save the cumulative diff of an implement run (startSha → current worktree)
# WITHOUT touching the real index and WITHOUT writing anything into .git/objects.
# Usage: af-snapshot.sh <unit> <run> <startSha> [planned-file ...]
#   Planned files default to the `files` list in .atomforge/active.json (written by
#   `af.py begin`), so call it before `af.py end`.
#
# Content recorded:
#   - tracked files: `git diff <startSha>` (committed history already holds their content)
#   - untracked files IN the plan: full content (they are the unit's new code)
#   - untracked files NOT in the plan: path only, never content (could be .env, dumps, …),
#     so the scope check still sees them
# Framework-managed paths (.atomforge, docs, .claude, CLAUDE.md, *.bak.*) are excluded.
set -euo pipefail
UNIT="$1"; RUN="$2"; START="$3"; shift 3
ROOT="$(git rev-parse --show-toplevel)"
OUT="$ROOT/.atomforge/metrics/evidence/snapshots"
PATCH="$OUT/$UNIT-impl-$RUN.patch"
mkdir -p "$OUT"
cd "$ROOT"

PLANNED="$(if [ $# -gt 0 ]; then printf '%s\n' "$@"; else
  python3 -c 'import json;print("\n".join(json.load(open(".atomforge/active.json",encoding="utf-8-sig")).get("files",[])))' 2>/dev/null || true
fi)"
is_planned() { printf '%s\n' "$PLANNED" | grep -qxF -- "$1"; }

EXCL=(':(exclude).atomforge' ':(exclude)docs' ':(exclude).claude' ':(exclude)CLAUDE.md' ':(exclude,glob)**/*.bak.*')
{
  git diff --unified=0 "$START" -- . "${EXCL[@]}"
  git ls-files -o --exclude-standard -- . "${EXCL[@]}" | while IFS= read -r f; do
    if is_planned "$f"; then
      git diff --no-index --unified=0 -- /dev/null "$f" || true      # exit 1 = differences
    else
      printf 'diff --git a/%s b/%s\nnew file (content not recorded: not in the unit'\''s ## Files)\n' "$f" "$f"
    fi
  done
} > "$PATCH"
echo "snapshots/$UNIT-impl-$RUN.patch"

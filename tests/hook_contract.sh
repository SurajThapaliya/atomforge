#!/usr/bin/env bash
# hook_contract.sh: the PreToolUse payload contract af_gate.py relies on (P1-6).
# Claude Code sends JSON on stdin: {"tool_name", "tool_input", "cwd", ...}; exit 2 blocks
# (stderr goes to the model), exit 0 allows. These fixtures pin the field names and the
# fail-closed behaviour so a payload change shows up here first. Synthetic data only.
set -u
FW="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
S="$(mktemp -d)"; trap 'rm -rf "$S"' EXIT
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); printf '  ok   %s\n' "$1"; }
bad() { FAIL=$((FAIL+1)); printf '  FAIL %s (exit %s, want %s)\n' "$1" "$2" "$3"; }
T="$S/t"; mkdir -p "$T"; (cd "$T" && git init -q)
bash "$FW/bootstrap.sh" "$T" --skills git --harness claude >/dev/null 2>&1
hook() { (cd "$T" && printf '%s' "$1" | CLAUDE_PROJECT_DIR="$T" CLAUDECODE=1 python3 .atomforge/scripts/af_gate.py >/dev/null 2>&1); echo $?; }
want() { local got; got=$(hook "$2"); [ "$got" = "$3" ] && ok "$1" || bad "$1" "$got" "$3"; }

echo "== hook payload contract"
want "Write to source with no unit in implement → block" \
  "{\"tool_name\":\"Write\",\"cwd\":\"$T\",\"tool_input\":{\"file_path\":\"$T/src/a.ts\",\"content\":\"x\"}}" 2
want "Edit (file_path/old_string/new_string) to a doc → allow" \
  "{\"tool_name\":\"Edit\",\"cwd\":\"$T\",\"tool_input\":{\"file_path\":\"$T/docs/notes.md\",\"old_string\":\"\",\"new_string\":\"x\"}}" 0
want "MultiEdit (edits[]) to source → block" \
  "{\"tool_name\":\"MultiEdit\",\"cwd\":\"$T\",\"tool_input\":{\"file_path\":\"$T/src/a.ts\",\"edits\":[{\"old_string\":\"a\",\"new_string\":\"b\"}]}}" 2
want "NotebookEdit (notebook_path) to source → block" \
  "{\"tool_name\":\"NotebookEdit\",\"cwd\":\"$T\",\"tool_input\":{\"notebook_path\":\"$T/src/n.ipynb\",\"new_source\":\"x\"}}" 2
want "Bash (command) write to source → block" \
  "{\"tool_name\":\"Bash\",\"cwd\":\"$T\",\"tool_input\":{\"command\":\"echo x > src/a.ts\"}}" 2
want "Bash read-only command → allow" \
  "{\"tool_name\":\"Bash\",\"cwd\":\"$T\",\"tool_input\":{\"command\":\"git status\"}}" 0
want "Read tool → allow (not gated)" \
  "{\"tool_name\":\"Read\",\"cwd\":\"$T\",\"tool_input\":{\"file_path\":\"$T/.atomforge/state.json\"}}" 0
want "relative file_path resolved against cwd → block" \
  "{\"tool_name\":\"Write\",\"cwd\":\"$T\",\"tool_input\":{\"file_path\":\"src/b.ts\",\"content\":\"x\"}}" 2
want "malformed JSON → block (fail closed)" "{not json" 2
want "missing tool_input → block (fail closed)" "{\"tool_name\":\"Write\",\"cwd\":\"$T\"}" 2
want "write outside the project → allow" \
  "{\"tool_name\":\"Write\",\"cwd\":\"$T\",\"tool_input\":{\"file_path\":\"$S/elsewhere.txt\",\"content\":\"x\"}}" 0
echo
echo "hook_contract: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]

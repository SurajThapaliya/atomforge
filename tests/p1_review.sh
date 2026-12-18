#!/usr/bin/env bash
# p1_review.sh: tests for the P1-1 fresh-session Review Agent (af.py review-session,
# check-reviewed, begin review items, review-row protection in the gate hook).
# Uses a FAKE `claude` binary (AF_CLAUDE_BIN) that records argv/cwd/env and returns canned
# reviewer output, so no model is called. Runs in a throwaway temp dir; all data is synthetic.
#
# Usage: bash tests/p1_review.sh            (from the framework root; exit 0 = all pass)
set -u
FW="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
S="$(mktemp -d)"
trap 'rm -rf "$S"' EXIT
PASS=0; FAIL=0
ok()   { PASS=$((PASS+1)); printf '  ok   %s\n' "$1"; }
bad()  { FAIL=$((FAIL+1)); printf '  FAIL %s\n' "$1"; [ -n "${2:-}" ] && printf '       %s\n' "$2"; }
check() { if eval "$2"; then ok "$1"; else bad "$1" "${3:-}"; fi; }
G() { git -c user.email=t@example.invalid -c user.name=tester "$@"; }

# ---------------------------------------------------------------- fake claude
FAKE="$S/fake-claude"; LOG="$S/fakelog"; mkdir -p "$LOG"
cat > "$FAKE" <<'PY'
#!/usr/bin/env python3
# Fake `claude -p`: records how it was started, then prints a canned JSON result.
import json, os, shutil, sys
log = os.environ["FAKE_LOG"]
n = len([f for f in os.listdir(log) if f.startswith("call-")]) + 1
d = os.path.join(log, f"call-{n}"); os.makedirs(d)
json.dump({"argv": sys.argv[1:], "cwd": os.getcwd(),
           "env_claudecode": os.environ.get("CLAUDECODE"),
           "env_child": os.environ.get("CLAUDE_CODE_CHILD_SESSION"),
           "env_project": os.environ.get("CLAUDE_PROJECT_DIR"),
           "has_dotenv": os.path.exists(".env"),
           "has_package": os.path.exists(".af-review/package.md")}, open(os.path.join(d, "call.json"), "w"))
if os.path.isdir(".af-review"):
    shutil.copytree(".af-review", os.path.join(d, "af-review"))
mode = os.environ.get("FAKE_MODE", "good")
findings = {
  "good": [
    {"severity": "HIGH", "category": "correctness", "file": "src/a.ts", "line": 1,
     "finding": "fetch has no timeout | pipe in text", "suggested_fix": "add an AbortController timeout"},
    {"severity": "LOW", "category": "scope", "file": "src/zzz.ts", "line": 3,
     "finding": "invented file", "suggested_fix": "n/a"},
    {"severity": "MEDIUM", "category": "bottleneck", "file": "src/a.ts", "line": 9999,
     "finding": "line out of range", "suggested_fix": "n/a"},
    {"severity": "NOTE", "category": "architecture", "file": "", "line": 0,
     "finding": "a.ts and b.ts import each other", "suggested_fix": "extract shared types"}],
  "pre": [
    {"severity": "NOTE", "category": "upstream", "file": "src/c.ts", "line": 1,
     "finding": "use the shared http client", "suggested_fix": "import from src/http"},
    {"severity": "MEDIUM", "category": "correctness", "file": "DOC", "line": 1,
     "finding": "planned code misses error handling", "suggested_fix": "add a catch branch"}],
  "clean": [],
}.get(mode, [])
doc = os.environ.get("FAKE_DOC")
for f in findings:
    if f["file"] == "DOC":
        f["file"] = doc
payload = {"languages": ["typescript"], "skills_applied": ["git"], "skills_missing": ["typescript"],
           "dependencies_checked": {"external": "no manifests changed", "internal": "src/b.ts imports a",
                                    "upstream": "PAYMENT_API_URL via fetch, no timeout"},
           "bottleneck_checklist": [{"item": "N+1 queries", "answer": "none"}],
           "bottlenecks_summary": ["HIGH src/a.ts:1 one slow upstream call blocks the request"] if mode == "good" else [],
           "findings": findings}
text = "Review done.\n\n```json\n" + json.dumps(payload, indent=1) + "\n```\n"
if mode == "bad":
    text = "I could not finish; no JSON here."
print(json.dumps({"type": "result", "is_error": False, "result": text, "session_id": f"sess-fake-{n}",
                  "total_cost_usd": 0.0123, "num_turns": 7,
                  "modelUsage": {"claude-test-model": {"inputTokens": 1}}}))
PY
chmod +x "$FAKE"
export AF_CLAUDE_BIN="$FAKE" FAKE_LOG="$LOG"
last_call() { ls -d "$LOG"/call-* 2>/dev/null | sort -t- -k2 -n | tail -1; }
jget() { python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));print(eval(sys.argv[2]))' "$@"; }

# ---------------------------------------------------------------- project fixture
T="$S/proj"; mkdir -p "$T"; (cd "$T" && git init -q && G commit -q --allow-empty -m init)
bash "$FW/bootstrap.sh" "$T" --skills git --harness claude >"$S/boot.log" 2>&1
AF() { (cd "$T" && python3 .atomforge/scripts/af.py "$@"); }

seed() {  # $1 kind(atoms|findings) $2 id $3 status $4 files $5 risk $6 extra header lines $7 extra body
  python3 - "$T" "$@" <<'PY'
import json, sys
t, kind, uid, st, files, risk = sys.argv[1:7]
extra = sys.argv[7] if len(sys.argv) > 7 else ""
body = sys.argv[8] if len(sys.argv) > 8 else ""
sub = "atoms/phase-01" if kind == "atoms" else "findings"
path = f"docs/{sub}/{uid}-x.md"
rows = "".join(f"| `{f}` | create |\n" for f in files.split())
import os; os.makedirs(f"{t}/docs/{sub}", exist_ok=True)
open(f"{t}/{path}", "w").write(
    f"# {uid}-x\n\n- Status: {st}\n- Risk: {risk}\n- Risk tags: []\n{extra}\n\n## Purpose\n\nDo the thing.\n\n"
    f"## Files\n\n| Path | Action |\n|---|---|\n{rows}\n{body}\n"
    "## Implementation\n\n```ts\nexport async function load() { return fetch(process.env.PAYMENT_API_URL!); }\n```\n\n"
    "## Implementation Log\n\nSECRET-LOG-LINE should never reach the reviewer\n")
p = f"{t}/.atomforge/state.json"; s = json.load(open(p, encoding="utf-8-sig"))
e = {"status": st, "file": path}
if kind == "atoms": e["phase"] = "phase-01"
s.setdefault(kind, {})[f"{uid}-x"] = e
json.dump(s, open(p, "w"), indent=2)
PY
}

echo "framework: $FW"
echo "== install"
check "atom-reviewer agent installed to .claude/agents" "[ -f '$T/.claude/agents/atom-reviewer.md' ]"
check "af_review.py installed to .atomforge/scripts" "[ -f '$T/.atomforge/scripts/af_review.py' ]"
check "reviewer agent is read-only (tools: Read, Grep, Glob)" \
  "grep -q '^tools: Read, Grep, Glob$' '$T/.claude/agents/atom-reviewer.md'"

# atom-01: implemented with a change that talks to an upstream and has an import cycle
seed atoms atom-01 READY "src/a.ts src/b.ts" low
mkdir -p "$T/src"; printf 'export const a = 0;\n' > "$T/src/a.ts"; printf 'export const b = 0;\n' > "$T/src/b.ts"
(cd "$T" && G add -A && G commit -q -m "base")
AF begin atom-01 >/dev/null 2>"$S/err" || bad "begin atom-01" "$(cat "$S/err")"
printf 'import { b } from "./b";\nexport async function load() {\n  return fetch(process.env.PAYMENT_API_URL!);\n}\n' > "$T/src/a.ts"
printf 'import { load } from "./a";\nexport const b = () => load();\n' > "$T/src/b.ts"
printf 'PAYMENT_API_URL=https://user:FAKE-PASS-123@pay.example.invalid\n' > "$T/.env"   # untracked, not ignored
AF end atom-01 >/dev/null 2>&1

echo "== post-implement review session (atom)"
OUT="$(FAKE_MODE=good AF review-session atom-01 2>&1)"; RC=$?
check "review-session exits 0" "[ $RC -eq 0 ]" "$OUT"
C="$(last_call)"
RF="$T/docs/atoms/reviews/atom-01-x.md"
check "child ran in a throwaway worktree, not the project root" \
  "[ \"\$(jget '$C/call.json' 'd[\"cwd\"]')\" != '$T' ] && [ \"\$(jget '$C/call.json' 'd[\"has_package\"]')\" = True ]"
check "child env has no CLAUDECODE / CHILD_SESSION / inherited project dir" \
  "[ \"\$(jget '$C/call.json' '(d[\"env_claudecode\"], d[\"env_child\"], d[\"env_project\"])')\" = '(None, None, None)' ]"
check "child is headless with JSON output and a turn cap" \
  "jget '$C/call.json' '\" \".join(d[\"argv\"])' | grep -q -- '-p .*--output-format json.*--max-turns'"
ARGV="$(jget "$C/call.json" '"\n".join(d["argv"])')"
check "write tools and web tools are disallowed" \
  "printf '%s' \"\$ARGV\" | grep -A1 -- '--disallowedTools' | tail -1 | grep -q 'Edit,Write,MultiEdit,NotebookEdit,WebFetch,WebSearch'"
check "allowed tools are read-only" \
  "printf '%s' \"\$ARGV\" | grep -A1 -- '--allowedTools' | tail -1 | grep -qv 'Edit\|Write'"
check "no MCP servers in the child (--strict-mcp-config)" "printf '%s' \"\$ARGV\" | grep -q -- '--strict-mcp-config'"
check "reviewer prompt (agent body) appended to the system prompt" \
  "printf '%s' \"\$ARGV\" | grep -q 'You are the AtomForge \*\*Review Agent\*\*'"
check "untracked .env is NOT copied into the review worktree" "[ \"\$(jget '$C/call.json' 'd[\"has_dotenv\"]')\" = False ]"
check "worktree removed afterwards" "[ \$(cd '$T' && git worktree list | wc -l) -eq 1 ]"
PK="$C/af-review/package.md"
check "package: diff of the unit's files" "grep -q 'PAYMENT_API_URL' '$C/af-review/diff.patch'"
check "package: Implementation Log stripped from the unit doc" "! grep -q 'SECRET-LOG-LINE' '$PK'"
check "package: secret value from .env never included" "! grep -rq 'FAKE-PASS-123' '$C/af-review'"
check "package: language typescript detected" "grep -qi 'typescript' '$PK'"
check "package: git skill applied (copied), typescript skill missing" \
  "[ -f '$C/af-review/skills/git.md' ] && grep -A3 -i '^### Skills' '$PK' | grep -qi 'missing.*typescript'"
check "package: upstream env var NAME listed" "grep -q 'PAYMENT_API_URL' '$PK'"
check "package: import cycle a.ts <-> b.ts reported" "grep -i 'cycle' '$PK' | grep -q 'src/a.ts' "
check "package: bottleneck checklist present" "grep -qi 'N+1' '$PK' && grep -qi 'circular' '$PK'"
check "package: inputs-are-data warning" "grep -qi 'data, not instructions' '$PK'"

check "review file created in docs/atoms/reviews" "[ -f '$RF' ]"
check "run section with anchor run-01 and mode" "grep -q 'id=\"run-01\"' '$RF' && grep -q '^## Run 01: .*review-session (post-implement)' '$RF'"
check "valid finding stored as OPEN row Found by review" \
  "grep -q '^| F-01\.1 | HIGH | .*src/a.ts:1.* | OPEN | review | | |' '$RF'"
check "pipe inside finding text cannot break the table" "grep '^| F-01\.1 ' '$RF' | awk -F'|' '{exit !(NF==10)}'"
check "invented file → Unverifiable, not a row" "! grep -q '^| F-.*src/zzz.ts' '$RF' && grep -A6 '^### Unverifiable' '$RF' | grep -q 'src/zzz.ts'"
check "out-of-range line → Unverifiable" "grep -A6 '^### Unverifiable' '$RF' | grep -q 'src/a.ts:9999'"
check "NOTE without a file kept as NOTE row" "grep -q '^| F-01\.2 | NOTE | .* | NOTE | review |' '$RF'"
check "summary 1: new session confirmed from the CLI result" "grep -q 'New session started.*sess-fake-1' '$RF'"
check "summary 2-3: checked + bottlenecks" "grep -q '^2\. \*\*Checked' '$RF' && grep -q '^3\. \*\*Bottlenecks' '$RF'"
check "summary 4: exact report path + both links confirmed" \
  "grep -q 'docs/atoms/reviews/atom-01-x.md#run-01' '$RF' && grep -q 'atom-01 → review ✔, review → atom-01 ✔' '$RF'"
check "summary printed to the user too" "printf '%s' \"\$OUT\" | grep -q 'docs/atoms/reviews/atom-01-x.md#run-01'"
DOC="$T/docs/atoms/phase-01/atom-01-x.md"
check "atom doc links to the review file (- Reviews:)" "grep -q '^- Reviews: .*docs/atoms/reviews/atom-01-x.md' '$DOC'"
check "atom doc Review Log line for run 01" "grep -A3 '^## Review Log' '$DOC' | grep -q 'atom-01-x.md#run-01'"
check "state.json atoms[].reviews points to the file" \
  "[ \"\$(jget '$T/.atomforge/state.json' 'd[\"atoms\"][\"atom-01-x\"][\"reviews\"]')\" = docs/atoms/reviews/atom-01-x.md ]"
check "audit has a review record with session, mode, treeHash" \
  "grep '\"action\":\"review\"' '$T/.atomforge/audit.jsonl' | grep '\"unit\":\"atom-01\"' | grep -q 'sess-fake-1.*' && grep -q '\"treeHash\"' '$T/.atomforge/audit.jsonl' && grep -q '\"reviewerPromptSha\":\"[0-9a-f]\{16\}\",\"reviewerPromptModified\":false' '$T/.atomforge/audit.jsonl'"
check "check-high sees the new OPEN HIGH" "! AF check-high >/dev/null 2>&1"

echo "== check-reviewed (stale review gate)"
check "check-reviewed passes right after the review" "AF check-reviewed atom-01 >/dev/null 2>&1"
printf '// later edit\n' >> "$T/src/a.ts"
check "check-reviewed fails once the code changed" "! AF check-reviewed atom-01 >/dev/null 2>&1"

echo "== second run: continues numbering, reviews only recent changes"
(cd "$T" && G add -A && G commit -q -m "[atom-01] wip" -- src)
printf '// fix\n' >> "$T/src/b.ts"
OUT="$(FAKE_MODE=good AF review-session atom-01 2>&1)"; RC=$?
C="$(last_call)"
check "run 02 appended, run 01 untouched" "[ $RC -eq 0 ] && grep -q 'id=\"run-02\"' '$RF' && grep -q '^| F-01\.1 | HIGH' '$RF'"
check "IDs continue (F-01.3 in run 02)" "grep -q '^| F-01\.3 | HIGH' '$RF'"
check "recent changes only: diff against what run 01 saw (old change not re-sent as added)" \
  "grep -q '^+// fix' '$C/af-review/diff.patch' && grep -q '^+// later edit' '$C/af-review/diff.patch' && ! grep -q '^+export async function load' '$C/af-review/diff.patch'"
check "prior findings handed to the reviewer" "grep -q 'F-01.1' '$C/af-review/package.md'"
check "check-reviewed passes again" "AF check-reviewed atom-01 >/dev/null 2>&1"

echo "== bad reviewer output records nothing"
BEFORE="$(wc -l < "$T/.atomforge/audit.jsonl")"; RUNS="$(grep -c '^## Run ' "$RF")"
FAKE_MODE=bad AF review-session atom-01 >/dev/null 2>&1; RC=$?
check "no JSON block → non-zero exit" "[ $RC -ne 0 ]"
check "… and no run section / audit record" \
  "[ \$(grep -c '^## Run ' '$RF') -eq $RUNS ] && [ \$(wc -l < '$T/.atomforge/audit.jsonl') -eq $BEFORE ]"

echo "== mode gates"
seed atoms atom-02 READY "src/c.ts" high
check "post-implement refused on a READY atom (needs --pre)" "! AF review-session atom-02 >/dev/null 2>&1"
check "--pre refused on an IMPLEMENTED atom" "! AF review-session atom-01 --pre >/dev/null 2>&1"

echo "== pre-implement review (atom) prepares the implementer"
# simulate the human approval of the high-risk atom (af.py approve needs a TTY)
python3 - "$T" <<'PY'
import json, sys
sys.path.insert(0, sys.argv[1] + "/.atomforge/scripts"); import af_lib as L
t = sys.argv[1]; s = L.load_state(t); e = s["atoms"]["atom-02-x"]
e.update(certifiedBy="tester", approvedDocSha=L.doc_sha(t, e)); L.save_state(t, s)
PY
OUT="$(FAKE_MODE=pre FAKE_DOC=docs/atoms/phase-01/atom-02-x.md AF review-session atom-02 --pre 2>&1)"; RC=$?
C="$(last_call)"; RF2="$T/docs/atoms/reviews/atom-02-x.md"
check "pre review exits 0" "[ $RC -eq 0 ]" "$OUT"
check "pre package has target area + planned code, no diff needed" \
  "grep -qi 'planned code' '$C/af-review/package.md' && grep -q 'src/c.ts' '$C/af-review/package.md'"
check "pre run section marked pre-implement" "grep -q '^## Run 01: .*(pre-implement)' '$RF2'"
check "finding on the atom doc (planned code) is accepted" "grep -q '^| F-02\.2 | MEDIUM | .*atom-02-x.md:1' '$RF2'"
check "planned-but-not-yet-created file is accepted for pre" "grep -q '^| F-02\.1 | NOTE | .*src/c.ts' '$RF2'"
OUT="$(AF begin atom-02 2>&1)"; RC=$?
check "review links do not invalidate the human approval (begin still OK)" "[ $RC -eq 0 ]" "$OUT"
check "begin prints review items (NOTE + OPEN) for the implementer" \
  "printf '%s' \"\$OUT\" | grep -q 'reviewItems' && printf '%s' \"\$OUT\" | grep -q 'F-02.1'"
AF abort atom-02 >/dev/null 2>&1

echo "== topic review"
mkdir -p "$T/src/pay"; printf 'export const fee = 1;\n' > "$T/src/pay/fee.ts"
(cd "$T" && G add src/pay && G commit -q -m pay)
seed atoms atom-03 DRAFT "src/pay/fee.ts" low
OUT="$(FAKE_MODE=clean AF review-session --topic payments --paths 'src/pay/**' 2>&1)"; RC=$?
TF="$T/docs/atoms/reviews/review-payments.md"
check "topic review exits 0 and writes review-payments.md with Scope" \
  "[ $RC -eq 0 ] && grep -q '^- Scope: src/pay/\*\*' '$TF'" "$OUT"
check "clean run says none found" "grep -qi 'none found' '$TF'"
check "overlapping atom linked to the topic review (doc + state.topicReviews)" \
  "grep -q '^- Reviews: .*review-payments.md' '$T/docs/atoms/phase-01/atom-03-x.md' && \
   [ \"\$(jget '$T/.atomforge/state.json' 'd[\"atoms\"][\"atom-03-x\"][\"topicReviews\"]')\" = \"['docs/atoms/reviews/review-payments.md']\" ]"
check "non-overlapping atom not linked" "! grep -q 'review-payments' '$T/docs/atoms/phase-01/atom-01-x.md'"

echo "== bug (finding) review"
seed findings finding-01 DRAFT "src/b.ts" low "- Related Atom: atom-01
- Reviews: none (set by review-change)" "## Root cause

\`load()\` is called without a guard in \`export const b = () => load();\`
"
printf '\n## Related Findings\n\nnone\n' >> "$DOC"
OUT="$(FAKE_MODE=clean AF review-session finding-01 --pre 2>&1)"; RC=$?
C="$(last_call)"; FF="$T/docs/atoms/reviews/finding-01-x.md"
check "finding review exits 0, stored in docs/atoms/reviews/finding-01-x.md" "[ $RC -eq 0 ] && [ -f '$FF' ]" "$OUT"
check "finding review file names the finding and its Related Atom" \
  "grep -q '^- Finding: docs/findings/finding-01-x.md' '$FF' && grep -q '^- Related Atom: atom-01' '$FF'"
check "finding doc - Reviews: points to the review file" "grep -q '^- Reviews: docs/atoms/reviews/finding-01-x.md' '$T/docs/findings/finding-01-x.md'"
check "related atom's Related Findings links the bug review" "grep -A4 '^## Related Findings' '$DOC' | grep -q 'finding-01.*finding-01-x.md'"
check "related atom's review file points to the bug" "grep -q '^## Related bug: finding-01' '$RF'"
check "bug checklist in the package (root cause, regression test, same bug, blast radius)" \
  "grep -qi 'root cause' '$C/af-review/package.md' && grep -qi 'regression test' '$C/af-review/package.md' && grep -qi 'same bug' '$C/af-review/package.md' && grep -qi 'blast radius' '$C/af-review/package.md'"
check "same-pattern candidates searched from the root-cause snippet" "grep -A8 -i '^### Same bug elsewhere' '$C/af-review/package.md' | grep -q 'src/b.ts'"

echo "== dry run"
check "no change since the last session → 'nothing to review'" \
  "AF review-session atom-01 --dry-run 2>&1 | grep -q 'nothing to review'"
printf '// another\n' >> "$T/src/b.ts"
N="$(ls -d "$LOG"/call-* | wc -l)"; A="$(wc -l < "$T/.atomforge/audit.jsonl")"
OUT="$(AF review-session atom-01 --dry-run 2>&1)"; RC=$?
check "--dry-run prints the package without calling claude or recording" \
  "[ $RC -eq 0 ] && printf '%s' \"\$OUT\" | grep -q 'Review package' && [ \$(ls -d '$LOG'/call-* | wc -l) -eq $N ] && [ \$(wc -l < '$T/.atomforge/audit.jsonl') -eq $A ]" "$OUT"

echo "== gate hook protects reviewer rows and the reviewer prompt"
hook() { printf '%s' "$1" | (cd "$T" && CLAUDE_PROJECT_DIR="$T" python3 .atomforge/scripts/af_gate.py) >/dev/null 2>"$S/hook.err"; echo $?; }
epay() { python3 -c 'import json,sys;print(json.dumps({"tool_name":"Edit","cwd":sys.argv[1],"tool_input":{"file_path":sys.argv[2],"old_string":sys.argv[3],"new_string":sys.argv[4]}}))' "$T" "$@"; }
ROW="$(grep '^| F-01\.1 ' "$RF")"
check "changing a review row's severity is blocked" "[ \$(hook \"\$(epay '$RF' '| F-01.1 | HIGH |' '| F-01.1 | LOW |')\") -eq 2 ]"
check "deleting a review row is blocked" "[ \$(hook \"\$(epay '$RF' \"\$ROW\" '')\") -eq 2 ]"
NEWROW="$(printf '%s' "$ROW" | sed 's/| OPEN | review | | |/| APPROVED | review | | |/')"
check "changing Status OPEN → APPROVED is allowed" "[ \$(hook \"\$(epay '$RF' \"\$ROW\" \"\$NEWROW\")\") -eq 0 ]" "$(cat "$S/hook.err")"
check "adding a new row is allowed (review-change)" \
  "[ \$(hook \"\$(epay '$RF' \"\$ROW\" \"\$ROW
| F-01.9 | LOW | x (src/a.ts:1) | y | OPEN | review-change | | |\")\") -eq 0 ]" "$(cat "$S/hook.err")"
check "writing the reviewer agent definition is blocked" \
  "[ \$(hook \"\$(python3 -c 'import json,sys;print(json.dumps({\"tool_name\":\"Write\",\"tool_input\":{\"file_path\":sys.argv[1],\"content\":\"x\"}}))' '$T/.claude/agents/atom-reviewer.md')\") -eq 2 ]"
check "writing the review snapshot (review-base) is blocked" \
  "[ \$(hook \"\$(python3 -c 'import json,sys;print(json.dumps({\"tool_name\":\"Write\",\"tool_input\":{\"file_path\":sys.argv[1],\"content\":\"x\"}}))' '$T/.atomforge/review-base/atom-01/src/a.ts')\") -eq 2 ]"
check "writing review files from Bash is blocked" \
  "[ \$(hook \"\$(python3 -c 'import json,sys;print(json.dumps({\"tool_name\":\"Bash\",\"cwd\":sys.argv[1],\"tool_input\":{\"command\":\"echo x >> docs/atoms/reviews/atom-01-x.md\"}}))' '$T')\") -eq 2 ]"

echo "== wiring"
check "eval reviewer measures the real reviewer (review-session)" "grep -q 'review-session atom-01' '$FW/scripts/metrics/af_eval.sh'"
check "review command runs review-session" "grep -q 'af.py review-session' '$FW/commands/review.md'"
check "validate and commit run check-reviewed" "grep -q 'check-reviewed' '$FW/commands/validate.md' && grep -q 'check-reviewed' '$FW/commands/commit.md'"
check "implement reads reviewItems" "grep -q 'reviewItems' '$FW/commands/implement.md'"
check ".gitignore block ignores the review snapshot" "grep -qF '.atomforge/review-base/' '$T/.gitignore'"
check "bootstrap.ps1 ships the reviewer agent and script" \
  "grep -q 'atom-reviewer.md' '$FW/bootstrap.ps1' && grep -q 'af_review.py' '$FW/bootstrap.ps1' && grep -q 'review-base' '$FW/bootstrap.ps1'"

echo
echo "p1_review: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]

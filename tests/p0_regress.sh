#!/usr/bin/env bash
# p0_regress.sh: regression tests for the P0 fixes (R1-R9 from the review + gate/approval/
# extraction behaviour). Runs entirely in a throwaway temp dir; never touches a real project.
# Every "secret" below is a fake placeholder.
#
# Usage: bash tests/p0_regress.sh            (from the framework root; exit 0 = all pass)
set -u
FW="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
S="$(mktemp -d)"
trap 'rm -rf "$S"' EXIT
PASS=0; FAIL=0
ok()   { PASS=$((PASS+1)); printf '  ok   %s\n' "$1"; }
bad()  { FAIL=$((FAIL+1)); printf '  FAIL %s\n' "$1"; [ -n "${2:-}" ] && printf '       %s\n' "$2"; }
check() { if eval "$2"; then ok "$1"; else bad "$1" "${3:-}"; fi; }
G() { git -c user.email=t@example.invalid -c user.name=tester "$@"; }

new_target() {  # $1 = dir; bootstraps a git repo with harness claude (+ extra args)
  local d="$1"; shift
  mkdir -p "$d"; (cd "$d" && git init -q && G commit -q --allow-empty -m init)
  bash "$FW/bootstrap.sh" "$d" --skills git --harness claude "$@" >"$d.log" 2>&1
}
hook() {  # $1 = target, $2 = payload json → prints exit code of the gate hook (127 = not installed)
  [ -f "$1/.atomforge/scripts/af_gate.py" ] || { echo 127; return; }
  printf '%s' "$2" | (cd "$1" && CLAUDE_PROJECT_DIR="$1" python3 .atomforge/scripts/af_gate.py) >/dev/null 2>"$S/hook.err"
  echo $?
}
wpay()  { printf '{"tool_name":"Write","cwd":"%s","tool_input":{"file_path":"%s","content":%s}}' "$1" "$2" "${3:-\"x\"}"; }
bpay()  { python3 -c 'import json,sys;print(json.dumps({"tool_name":"Bash","cwd":sys.argv[1],"tool_input":{"command":sys.argv[2]}}))' "$1" "$2"; }

seed_atom() {  # $1 target, $2 atom id (atom-01), $3 status, $4 files (space-separated), $5 extra header lines
  local t="$1" id="$2" st="$3" files="$4" extra="${5:-}"
  mkdir -p "$t/docs/atoms/phase-01"
  { printf '# %s-x\n\n- Status: %s\n- Risk: low\n- Risk tags: []\n%s\n\n## Files\n\n| Path | Action |\n|---|---|\n' "$id" "$st" "$extra"
    for f in $files; do printf '| `%s` | create |\n' "$f"; done
    printf '\n## Implementation\n\n```ts\nexport const a = 1;\n```\n'; } > "$t/docs/atoms/phase-01/$id-x.md"
  python3 - "$t" "$id" "$st" <<'PY'
import json, sys
t, uid, st = sys.argv[1:4]
p = f"{t}/.atomforge/state.json"; s = json.load(open(p, encoding="utf-8-sig"))
s.setdefault("atoms", {})[f"{uid}-x"] = {"phase": "phase-01", "status": st,
                                         "file": f"docs/atoms/phase-01/{uid}-x.md"}
json.dump(s, open(p, "w"), indent=2)
PY
}

echo "framework: $FW"
echo "== P0-2 setup: non-destructive and portable"
check "R1 bootstrap.sh does not use bash-4-only mapfile/readarray" \
  "! grep -nE '^[^#]*\b(mapfile|readarray)\b' '$FW/bootstrap.sh' >/dev/null"
mkdir -p "$S/r1"
OUT="$(printf '1\n' | script -q /dev/null /bin/bash "$FW/bootstrap.sh" "$S/r1" --dry-run 2>&1)"
check "R1 interactive picker runs on /bin/bash 3.2" "! printf '%s' \"\$OUT\" | grep -q 'mapfile\|command not found'" "$OUT"

mkdir -p "$S/r2"; printf '# My notes\n<!-- ATOMFORGE:BEGIN old\nold block\n## Team runbook (user content)\nDo not lose this.\n' > "$S/r2/CLAUDE.md"
cp "$S/r2/CLAUDE.md" "$S/r2.orig"
bash "$FW/bootstrap.sh" "$S/r2" --skills git >/dev/null 2>&1; RC=$?
check "R2 BEGIN without END aborts with exit 4" "[ $RC -eq 4 ]" "exit=$RC"
check "R2 CLAUDE.md left byte-identical" "cmp -s '$S/r2/CLAUDE.md' '$S/r2.orig'"

mkdir -p "$S/R&D\\1-app"; bash "$FW/bootstrap.sh" "$S/R&D\\1-app" --skills git >/dev/null 2>&1
check "R3 '&' and backslash in project name render literally" \
  "grep -qF '# CLAUDE.md — R&D\\1-app' '$S/R&D\\1-app/CLAUDE.md'" "$(grep -m1 '^# CLAUDE.md' "$S/R&D\\1-app/CLAUDE.md" 2>/dev/null)"

bash "$FW/bootstrap.sh" "$FW/templates/inner" --skills git >/dev/null 2>&1; RC=$?
check "target inside the framework is rejected" "[ $RC -eq 1 ] && [ ! -d '$FW/templates/inner' ]" "exit=$RC"
rm -rf "$FW/templates/inner"
bash "$FW/bootstrap.sh" "$S/b2" --skills '../../etc/passwd' >/dev/null 2>&1; RC=$?
check "skill name with path characters is rejected" "[ $RC -eq 1 ]" "exit=$RC"

T="$S/t"; new_target "$T" --metrics
check "target .gitignore has managed block ignoring *.bak.* and active.json" \
  "grep -qF '*.bak.*' '$T/.gitignore' && grep -qF '.atomforge/active.json' '$T/.gitignore'"
check "CI template shipped" "[ -f '$T/.atomforge/ci/atomforge-verify.yml' ]"
check "CODEOWNERS example shipped" "[ -f '$T/.atomforge/ci/CODEOWNERS.example' ]"
# re-run is idempotent for .gitignore (block not duplicated)
bash "$FW/bootstrap.sh" "$T" --skills git --harness claude >/dev/null 2>&1
check ".gitignore managed block not duplicated on re-run" "[ \$(grep -c 'ATOMFORGE:BEGIN' '$T/.gitignore') -eq 1 ]"

echo "== P0-5 deny rules / P0-1 hook install"
DENY="$(python3 -c "import json;print(json.load(open('$T/.claude/settings.json'))['permissions']['deny'])")"
# Claude Code applies Edit(path) rules to every file-writing tool (Write, MultiEdit,
# NotebookEdit); Write(path)-style rules match nothing, so only Edit(...) rules are shipped.
for r in 'Edit(.atomforge/metrics/evidence/**)' 'Edit(.atomforge/metrics/events.jsonl)' \
         'Edit(.atomforge/active.json)' 'Edit(.atomforge/audit.jsonl)' 'Edit(.atomforge/scripts/**)'; do
  check "R4 deny contains $r" "printf '%s' \"\$DENY\" | grep -qF '$r'" "$DENY"
done
check "R4 no no-op Write(...)/MultiEdit(...) deny rules" "! printf '%s' \"\$DENY\" | grep -qE \"'(Write|MultiEdit|NotebookEdit)\\(\""
check "PreToolUse gate hook installed (Bash is covered by the hook, not deny rules)" \
  "python3 -c \"import json,sys;h=json.load(open('$T/.claude/settings.json'))['hooks']['PreToolUse'];sys.exit(0 if any('af_gate.py' in x['command'] and 'Bash' in e['matcher'] for e in h for x in e['hooks']) else 1)\""
T0="$S/t0"; new_target "$T0"
check "gate hook installed without --metrics too" "grep -q 'af_gate.py' '$T0/.claude/settings.json'"

echo "== P0-6 secrets / raw output"
cd "$T" || exit 1
.atomforge/scripts/af-test.sh env DB_PASSWORD=FAKE-PLACEHOLDER-1 true >/dev/null 2>&1
.atomforge/scripts/af-test.sh true --password=FAKE-PLACEHOLDER-2 >/dev/null 2>&1
.atomforge/scripts/af-test.sh curl -s https://user:FAKE-PLACEHOLDER-3@example.invalid -H 'Authorization: Bearer FAKE-PLACEHOLDER-4' >/dev/null 2>&1
check "R5 no placeholder secret persisted in testruns" "! grep -q 'FAKE-PLACEHOLDER' .atomforge/metrics/evidence/testruns.jsonl" \
  "$(grep FAKE .atomforge/metrics/evidence/testruns.jsonl | head -2)"
check "R5 testruns carry cmd_sha256" "tail -1 .atomforge/metrics/evidence/testruns.jsonl | grep -q cmd_sha256"
printf '%s' '{"tool_name":"Bash","session_id":"s","tool_input":{"command":"export API_TOKEN=FAKE-PLACEHOLDER-5 && make"}}' \
  | CLAUDE_PROJECT_DIR="$T" .atomforge/scripts/af-toolcall-hook.sh
check "R5 tool-call hook redacts commands" "! grep -q 'FAKE-PLACEHOLDER' .atomforge/metrics/evidence/toolcalls.jsonl"

echo "API_KEY=FAKE-PLACEHOLDER-6" > .env
.atomforge/scripts/af-test.sh true >/dev/null 2>&1
check "R8 af-test.sh does not write untracked .env into .git/objects" \
  "! git cat-file -e \"\$(git hash-object .env)\" 2>/dev/null"
.atomforge/scripts/af-snapshot.sh atom-09 1 "$(git rev-parse --short HEAD)" >/dev/null 2>&1
check "R8 af-snapshot.sh does not write untracked .env into .git/objects" \
  "! git cat-file -e \"\$(git hash-object .env)\" 2>/dev/null"
check "R8 snapshot never contains unplanned file content" \
  "! grep -q FAKE-PLACEHOLDER-6 .atomforge/metrics/evidence/snapshots/atom-09-impl-1.patch"
rm -f .env
check "S6 implement.md no longer says to paste failure output" "! grep -qi 'paste the failure output' '$FW/commands/implement.md'"

echo "== P0-5 verify coverage"
echo x > a.txt; git add a.txt; G commit -qm "feat(x): add a [atom-01]"
.atomforge/scripts/af-event.sh "{\"cmd\":\"commit\",\"unit\":\"atom-01\",\"sha\":\"$(git rev-parse --short HEAD)\",\"override\":false}" >/dev/null
python3 .atomforge/scripts/af_verify.py --ci >"$S/v.out" 2>&1; RC=$?
check "R7 commit with no implement/review/validate events fails verify --ci" "[ $RC -ne 0 ] && grep -q missing-claim '$S/v.out'" "$(tail -3 "$S/v.out")"
cd "$S" || exit 1

echo "== P0-7 CI / HIGH gate"
Y="$T/.atomforge/ci/atomforge-verify.yml"
check "CI reads testRunner from the base branch" "grep -q 'base_ref' '$Y' && ! grep -q \"open('.atomforge/state.json')\" '$Y'"
check "CI runs a secret scan" "grep -qi gitleaks '$Y'"
check "CI does not request pull-requests: write" "! grep -q 'pull-requests: write' '$Y'"
mkdir -p "$S/h/docs/atoms/reviews"
echo '| F-01.1 | HIGH | SQL injection at src/a.ts:4 | bind params | APPROVED | review | TP | HIGH |' > "$S/h/docs/atoms/reviews/atom-01-x.md"
python3 "$T/.atomforge/scripts/af.py" --root "$S/h" check-high >/dev/null 2>&1; RC=$?
check "R9 APPROVED-but-unfixed HIGH is blocked" "[ $RC -ne 0 ]" "exit=$RC"
echo '| F-01.2 | MEDIUM | x at src/a.ts:4 | y | OPEN | review | | HIGH |' > "$S/h/docs/atoms/reviews/atom-01-x.md"
python3 "$T/.atomforge/scripts/af.py" --root "$S/h" check-high >/dev/null 2>&1; RC=$?
check "R9 finding upgraded to HIGH by the user (Final severity) is blocked" "[ $RC -ne 0 ]" "exit=$RC"
echo '| F-01.1 | HIGH | x | y | FIXED | review | TP | HIGH |' > "$S/h/docs/atoms/reviews/atom-01-x.md"
python3 "$T/.atomforge/scripts/af.py" --root "$S/h" check-high >/dev/null 2>&1; RC=$?
check "FIXED HIGH passes the gate" "[ $RC -eq 0 ]" "exit=$RC"
check "review-change stores finding reviews in docs/atoms/reviews/finding-NN" \
  "grep -q 'docs/atoms/reviews/finding-NN-<short-name>.md' '$FW/commands/review-change.md' && grep -q '^- Reviews:' '$FW/templates/finding-blueprint.md'"
mkdir -p "$S/h2/docs/atoms/reviews"
echo '| F-01.1 | HIGH | leak at src/x.ts:3 | fix | OPEN | review-change | | |' > "$S/h2/docs/atoms/reviews/finding-01-x.md"
python3 "$T/.atomforge/scripts/af.py" --root "$S/h2" check-high >/dev/null 2>&1; RC=$?
check "HIGH in a finding's review file blocks commit" "[ $RC -ne 0 ]" "exit=$RC"
check "commit gate wording covers APPROVED HIGH" "grep -q 'OPEN or APPROVED' '$FW/core/master-instructions.md' && grep -q 'OPEN or APPROVED' '$FW/commands/commit.md'"

echo "== P0-1 gate hook"
G2="$S/g"; new_target "$G2"
seed_atom "$G2" atom-01 READY "src/a.ts src/a.test.ts"
seed_atom "$G2" atom-02 DRAFT "src/b.ts"
seed_atom "$G2" atom-03 DRAFT "src/auth/login.ts"
check "source write with no unit in implement is blocked" "[ \$(hook '$G2' \"\$(wpay '$G2' '$G2/src/a.ts')\") -eq 2 ]"
check "docs write is allowed"                            "[ \$(hook '$G2' \"\$(wpay '$G2' '$G2/docs/notes.md')\") -eq 0 ]"
check "evidence write is blocked"                        "[ \$(hook '$G2' \"\$(wpay '$G2' '$G2/.atomforge/metrics/evidence/x.jsonl')\") -eq 2 ]"
check "edit of the gate scripts is blocked"              "[ \$(hook '$G2' \"\$(wpay '$G2' '$G2/.atomforge/scripts/af_gate.py')\") -eq 2 ]"
check "edit of .claude/settings.json is blocked"         "[ \$(hook '$G2' \"\$(wpay '$G2' '$G2/.claude/settings.json')\") -eq 2 ]"
check "Bash redirect into source without a lock is blocked" "[ \$(hook '$G2' \"\$(bpay '$G2' 'echo x > src/a.ts')\") -eq 2 ]"
check "Bash sed -i on source without a lock is blocked"     "[ \$(hook '$G2' \"\$(bpay '$G2' \"sed -i '' s/a/b/ src/a.ts\")\") -eq 2 ]"
check "Bash test run with redirect to /tmp is allowed"      "[ \$(hook '$G2' \"\$(bpay '$G2' 'npm test > /tmp/out.txt 2>&1')\") -eq 0 ]"
check "Bash read of events.jsonl is allowed"                "[ \$(hook '$G2' \"\$(bpay '$G2' 'grep -c implement .atomforge/metrics/events.jsonl')\") -eq 0 ]"
check "Bash write into evidence is blocked"                 "[ \$(hook '$G2' \"\$(bpay '$G2' 'echo {} >> .atomforge/metrics/evidence/testruns.jsonl')\") -eq 2 ]"
check "Bash 'af approve' by the agent is blocked"           "[ \$(hook '$G2' \"\$(bpay '$G2' 'python3 .atomforge/scripts/af.py approve atom-03')\") -eq 2 ]"

# state.json transitions through the Write tool
state_with() {  # $1 target, $2 python expr mutating s → prints new JSON
  python3 - "$1" "$2" <<'PY'
import json, sys
s = json.load(open(sys.argv[1] + "/.atomforge/state.json", encoding="utf-8-sig"))
exec(sys.argv[2])
print(json.dumps(json.dumps(s, indent=2)))
PY
}
# Status changes go through `af.py transition` (P1-2); the same transition rules apply there.
TR() { (cd "$G2" && python3 .atomforge/scripts/af.py transition "$@") >"$S/tr.out" 2>&1; }
check "agent DRAFT->READY on a low-risk atom is allowed (af transition)" "TR atom-02 READY && TR atom-02 DRAFT" "$(cat "$S/tr.out")"
check "agent DRAFT->READY on a high-risk atom (src/auth/) is blocked" "! TR atom-03 READY && grep -q high-risk '$S/tr.out'"
check "agent DRAFT->IMPLEMENTED (skip) is blocked" "! TR atom-02 IMPLEMENTED"
check "agent READY->IMPLEMENTED by hand (not via af end) is blocked" "! TR atom-01 IMPLEMENTED && grep -q 'af.py end' '$S/tr.out'"
NEW="$(state_with "$G2" "s['atoms']['atom-02-x']['status']='READY'")"
check "status edits through the file tools are blocked (use af transition)" \
  "[ \$(hook '$G2' \"\$(wpay '$G2' '$G2/.atomforge/state.json' \"\$NEW\")\") -eq 2 ] && grep -q 'af.py transition' '$S/hook.err'"
NEW="$(state_with "$G2" "s['gate']={'enabled': False}")"
check "agent cannot switch the gate off in state.json" "[ \$(hook '$G2' \"\$(wpay '$G2' '$G2/.atomforge/state.json' \"\$NEW\")\") -eq 2 ]"
NEW="$(state_with "$G2" "s['atoms']['atom-09-new']={'phase':'phase-01','status':'DRAFT','file':'docs/atoms/phase-01/atom-09-new.md'}")"
check "registering a new DRAFT atom through the file tools is allowed" "[ \$(hook '$G2' \"\$(wpay '$G2' '$G2/.atomforge/state.json' \"\$NEW\")\") -eq 0 ]" "$(cat "$S/hook.err")"
EPAY="$(python3 -c 'import json,sys;print(json.dumps({"tool_name":"Edit","cwd":sys.argv[1],"tool_input":{"file_path":sys.argv[1]+"/.atomforge/state.json","old_string":"\"status\": \"DRAFT\",\n      \"file\": \"docs/atoms/phase-01/atom-03","new_string":"\"status\": \"READY\",\n      \"file\": \"docs/atoms/phase-01/atom-03"}}))' "$G2")"
check "Edit-tool DRAFT->READY on high-risk atom is blocked too" "[ \$(hook '$G2' \"\$EPAY\") -eq 2 ]"
check "agent DRAFT->REVIEWED on a high-risk atom is allowed (af transition)" "TR atom-03 REVIEWED" "$(cat "$S/tr.out")"
check "transitions are recorded in transitions.jsonl with actor and from/to" \
  "grep -q '\"unit\":\"atom-03\",\"from\":\"DRAFT\",\"to\":\"REVIEWED\"' '$G2/.atomforge/transitions.jsonl'"
check "transition also updates the doc's Status line" "grep -q '^- Status: REVIEWED' '$G2/docs/atoms/phase-01/atom-03-x.md'"

cd "$G2" || exit 1
python3 .atomforge/scripts/af.py begin atom-02 >/dev/null 2>&1; RC=$?
check "af begin refuses a DRAFT atom" "[ $RC -ne 0 ] && [ ! -f .atomforge/active.json ]"
python3 .atomforge/scripts/af.py begin atom-01 >"$S/begin.out" 2>&1; RC=$?
check "af begin accepts a READY atom and writes the lock" "[ $RC -eq 0 ] && [ -f .atomforge/active.json ]" "$(cat "$S/begin.out")"
check "in-scope write with the lock is allowed"  "[ \$(hook '$G2' \"\$(wpay '$G2' '$G2/src/a.ts')\") -eq 0 ]"
check "out-of-scope write with the lock is blocked" "[ \$(hook '$G2' \"\$(wpay '$G2' '$G2/src/other.ts')\") -eq 2 ]"
check "the lock file itself is protected" "[ \$(hook '$G2' \"\$(wpay '$G2' '$G2/.atomforge/active.json')\") -eq 2 ]"
mkdir -p src; echo 'export const a = 1;' > src/a.ts
python3 .atomforge/scripts/af.py end atom-01 >"$S/end.out" 2>&1; RC=$?
ST="$(python3 -c "import json;print(json.load(open('.atomforge/state.json'))['atoms']['atom-01-x']['status'])")"
check "af end sets IMPLEMENTED (state + doc) and drops the lock" \
  "[ $RC -eq 0 ] && [ '$ST' = IMPLEMENTED ] && grep -q 'Status: IMPLEMENTED' docs/atoms/phase-01/atom-01-x.md && [ ! -f .atomforge/active.json ]" "$(cat "$S/end.out")"
check "audit log records begin/end" "grep -q '\"begin\"' .atomforge/audit.jsonl && grep -q '\"end\"' .atomforge/audit.jsonl"
check "agent IMPLEMENTED->VALIDATED without a review session is refused (gate validate, 1.7.0)" \
  "! TR atom-01 VALIDATED && grep -qi 'review' '$S/tr.out'" "$(cat "$S/tr.out")"
# test setup (not the agent): mark it VALIDATED directly to exercise the COMMITTED rule
python3 -c "import json;p='.atomforge/state.json';s=json.load(open(p));s['atoms']['atom-01-x']['status']='VALIDATED';json.dump(s,open(p,'w'),indent=2)"
sed -i.tmp 's/^- Status: IMPLEMENTED/- Status: VALIDATED/' docs/atoms/phase-01/atom-01-x.md && rm -f docs/atoms/phase-01/atom-01-x.md.tmp
check "COMMITTED without a [atom-01] commit is blocked" "! TR atom-01 COMMITTED"
git add src/a.ts && G commit -qm "feat(a): add a [atom-01]"
# 1.7.0: COMMITTED also runs the commit gate (review session, HIGH rows, dependency policy).
check "COMMITTED after a [atom-01] commit still needs the commit gate (no review session yet)" \
  "! TR atom-01 COMMITTED && grep -q 'commit gate' '$S/tr.out'" "$(cat "$S/tr.out")"
# a clean fresh-session review (fake `claude -p`, no findings) satisfies the gate → COMMITTED
cat > "$S/clean-claude" <<'PY'
#!/usr/bin/env python3
import json
p = {"languages": ["typescript"], "skills_applied": [], "skills_missing": [], "dependencies_checked": {},
     "bottleneck_checklist": [], "bottlenecks_summary": [], "findings": []}
print(json.dumps({"type": "result", "is_error": False, "session_id": "sess-clean", "total_cost_usd": 0.0,
                  "num_turns": 1, "result": "done\n```json\n" + json.dumps(p) + "\n```\n"}))
PY
chmod +x "$S/clean-claude"
(cd "$G2" && AF_CLAUDE_BIN="$S/clean-claude" python3 .atomforge/scripts/af.py review-session atom-01) >"$S/rs.out" 2>&1
check "COMMITTED after a [atom-01] commit and a clean review session is allowed" "TR atom-01 COMMITTED" "$(tail -3 "$S/rs.out"; cat "$S/tr.out")"
check "af end recorded READY->IMPLEMENTED in transitions.jsonl" "grep -q '\"via\":\"end\"' .atomforge/transitions.jsonl"

echo "== P0-3 human approval"
# CLAUDECODE=1 is what Claude Code sets in its Bash tool; it also keeps this test from
# opening /dev/tty and waiting for input when run from a real terminal.
CLAUDECODE=1 python3 .atomforge/scripts/af.py approve atom-03 </dev/null >"$S/ap.out" 2>&1; RC=$?
check "af approve from inside Claude Code is refused" "[ $RC -ne 0 ] && ! grep -q '\"approve\"' .atomforge/audit.jsonl" "$(cat "$S/ap.out")"
check "af approve refusal names the reason" "grep -qi 'own terminal' '$S/ap.out'" "$(cat "$S/ap.out")"
python3 .atomforge/scripts/af.py risk atom-03 >"$S/risk.out" 2>&1
check "af risk reports high for src/auth/ paths" "grep -q '^high' '$S/risk.out'" "$(cat "$S/risk.out")"
check "atom blueprint has Risk fields" "grep -q '^- Risk:' '$FW/templates/atom-blueprint.md' && grep -q '^- Risk tags:' '$FW/templates/atom-blueprint.md'"
check "finding blueprint has Risk fields" "grep -q '^- Risk:' '$FW/templates/finding-blueprint.md'"
check "review-atom no longer certifies high-risk atoms READY" "grep -q 'REVIEWED' '$FW/commands/review-atom.md'"

echo "== P0-4 untrusted design inputs"
check "design-capture agent has no Bash tool" "! grep -E '^tools:.*Bash' '$FW/agents/design-capture.md' >/dev/null"
check "design-capture agent treats input as data" "grep -qi 'possible-injection' '$FW/agents/design-capture.md'"
check "guardrails blueprint defaults to PROPOSED" "grep -q 'PROPOSED' '$FW/templates/guardrails-blueprint.md'"
mkdir -p docs/guardrails
printf '| ID | Statement | Severity | Source | Status |\n|---|---|---|---|---|\n| G-01.1 | Passwords MUST be 12+ chars | MUST | capture-design | PROPOSED |\n' > docs/guardrails/auth.md
GNEW="$(python3 -c 'import json;print(json.dumps(open("docs/guardrails/auth.md").read().replace("PROPOSED","ACTIVE")))')"
check "agent cannot flip a guardrail PROPOSED->ACTIVE" "[ \$(hook '$G2' \"\$(wpay '$G2' '$G2/docs/guardrails/auth.md' \"\$GNEW\")\") -eq 2 ]"
GNEW="$(python3 -c 'import json;print(json.dumps(open("docs/guardrails/auth.md").read()+"| G-01.2 | Sessions SHOULD expire | SHOULD | capture-design | ACTIVE |\n"))')"
check "agent cannot add a guardrail directly as ACTIVE" "[ \$(hook '$G2' \"\$(wpay '$G2' '$G2/docs/guardrails/auth.md' \"\$GNEW\")\") -eq 2 ]"
GNEW="$(python3 -c 'import json;print(json.dumps(open("docs/guardrails/auth.md").read()+"| G-01.2 | Sessions SHOULD expire | SHOULD | capture-design | PROPOSED |\n"))')"
check "agent may add a PROPOSED guardrail" "[ \$(hook '$G2' \"\$(wpay '$G2' '$G2/docs/guardrails/auth.md' \"\$GNEW\")\") -eq 0 ]"

Z="$S/zips"; mkdir -p "$Z"
python3 - "$Z" <<'PY'
import sys, zipfile, os
z = sys.argv[1]
with zipfile.ZipFile(f"{z}/good.zip", "w") as f:
    f.writestr("site/index.html", "<html></html>"); f.writestr("site/styles.css", ":root{--a:#fff}")
    f.writestr("site/run.sh", "echo pwned")
with zipfile.ZipFile(f"{z}/slip.zip", "w") as f:
    f.writestr("../../evil.html", "x")
with zipfile.ZipFile(f"{z}/abs.zip", "w") as f:
    f.writestr("/tmp/evil.html", "x")
zi = zipfile.ZipInfo("link.html"); zi.external_attr = (0o120777 << 16)
with zipfile.ZipFile(f"{z}/sym.zip", "w") as f:
    f.writestr(zi, "/etc/passwd")
with zipfile.ZipFile(f"{z}/big.zip", "w", zipfile.ZIP_DEFLATED) as f:
    f.writestr("big.html", "a" * (60 * 1024 * 1024))
PY
OUTD="$(python3 .atomforge/scripts/af_extract.py "$Z/good.zip" 2>"$S/ex.err")"; RC=$?
check "safe zip extracts outside the project" "[ $RC -eq 0 ] && [ -f \"\$OUTD/site/index.html\" ] && case \"\$OUTD\" in '$G2'*) false;; *) true;; esac" "$(cat "$S/ex.err")"
check "disallowed extensions (.sh) are not extracted" "[ ! -e \"\$OUTD/site/run.sh\" ]"
for zz in slip abs sym big; do
  python3 .atomforge/scripts/af_extract.py "$Z/$zz.zip" >/dev/null 2>&1; RC=$?
  check "unsafe zip ($zz) is rejected" "[ $RC -ne 0 ]"
done
[ ! -e "$S/evil.html" ] && [ ! -e /tmp/evil.html ] || bad "zip-slip wrote outside the temp dir"

echo "== P0-8 eval harness"
E="$FW/scripts/metrics/af_eval.sh"
check "eval does not allowlist af-test.sh with a wildcard" "! grep -q 'af-test.sh:\*' '$E'"
check "eval cleans up worktrees via trap" "grep -q '^trap ' '$E'"
check "eval overlays master-instructions/blueprints/skills/CLAUDE.md" "grep -q 'master-instructions.md' '$E' && grep -q 'blueprints' '$E' && grep -q 'CLAUDE.md' '$E'"
check "eval records cost/usage from claude JSON" "grep -q 'total_cost_usd' '$E'"
check "eval has no dangling 04-eval-process.md reference" "! grep -q '04-eval-process' '$E'"
check "af_eval.sh parses" "bash -n '$E'"

echo
echo "passed: $PASS  failed: $FAIL"
[ "$FAIL" -eq 0 ]

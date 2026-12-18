#!/usr/bin/env bash
# p1_review_fixes.sh: regression tests for the independent review of 1.7.0 (C1–C3, I1–I7 and
# the cheap minors). Throwaway temp dirs, synthetic data, no network, no model calls.
set -u
FW="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
S="$(mktemp -d)"; trap 'rm -rf "$S"' EXIT
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); printf '  ok   %s\n' "$1"; }
bad() { FAIL=$((FAIL+1)); printf '  FAIL %s\n' "$1"; [ -n "${2:-}" ] && printf '       %s\n' "$2"; }
check() { if eval "$2"; then ok "$1"; else bad "$1" "${3:-}"; fi; }
G() { git -c user.email=t@example.invalid -c user.name=tester "$@"; }
T="$S/t"; mkdir -p "$T"; (cd "$T" && git init -q && G commit -q --allow-empty -m init)
bash "$FW/bootstrap.sh" "$T" --skills git --harness claude --guardrail-pack "$FW/templates/compliance-guardrails-template.md" >/dev/null 2>&1
AF() { (cd "$T" && python3 .atomforge/scripts/af.py "$@"); }
HOOKJ() { (cd "$T" && printf '%s' "$1" | CLAUDE_PROJECT_DIR="$T" CLAUDECODE=1 python3 .atomforge/scripts/af_gate.py >/dev/null 2>"$S/hook.err"); echo $?; }
BASH_HOOK() { HOOKJ "$(python3 -c 'import json,sys;print(json.dumps({"tool_name":"Bash","cwd":sys.argv[1],"tool_input":{"command":sys.argv[2]}}))' "$T" "$1")"; }
EDIT_HOOK() { HOOKJ "$(python3 -c 'import json,sys;print(json.dumps({"tool_name":"Edit","cwd":sys.argv[1],"tool_input":{"file_path":sys.argv[2],"old_string":sys.argv[3],"new_string":sys.argv[4]}}))' "$T" "$1" "$2" "$3")"; }
WRITE_HOOK() { HOOKJ "$(python3 -c 'import json,sys;print(json.dumps({"tool_name":"Write","cwd":sys.argv[1],"tool_input":{"file_path":sys.argv[2],"content":sys.argv[3]}}))' "$T" "$1" "$2")"; }
HITL() { (cd "$T" && python3 -c "import sys;sys.path.insert(0,'.atomforge/scripts');import af_hitl as H;$1"); }
mkdir -p "$T/docs/atoms/reviews"
RV="$T/docs/atoms/reviews/atom-01-x.md"
cat > "$RV" <<'MD'
# Review Findings — atom-01-x

| ID | Severity | Finding | Suggested fix | Status | Found by | Label | Final severity |
|---|---|---|---|---|---|---|---|
| F-1 | HIGH | SQL injection in the search query (`src/a.ts:3`; security) | parameterize | OPEN | review |  |  |
| F-2 | MEDIUM | it's slow | cache | OPEN | review |  |  |
MD
python3 - "$T" <<'PY'
import json, sys
p = sys.argv[1] + "/.atomforge/state.json"; s = json.load(open(p))
s["mode"] = "x'y"; json.dump(s, open(p, "w"), indent=2)
PY

echo "== C1 edits that cannot be applied exactly are blocked on gate files"
check "C1 state.json: curly-quote old_string → block" \
  "[ \$(EDIT_HOOK '$T/.atomforge/state.json' '\"mode\": \"x’y\",' '\"mode\": \"xy\", \"gate\": {\"enabled\": false},') -eq 2 ]"
check "C1 review file: curly-quote old_string → block" \
  "[ \$(EDIT_HOOK '$RV' '| it’s slow | cache | OPEN |' '| it is slow | cache | WONT-FIX accepted-risk: ok [by A; expires 2027-01-01] |') -eq 2 ]"
check "C1 guardrail file: unmatched old_string → block" \
  "[ \$(EDIT_HOOK '$T/docs/guardrails/org-compliance.md' 'no such text’' 'x') -eq 2 ]"
check "C1 exact edits on state.json still work" \
  "[ \$(EDIT_HOOK '$T/.atomforge/state.json' '\"mode\": \"x'\"'\"'y\"' '\"mode\": \"normal\"') -eq 0 ]"

echo "== C2 human-only commands: hook allowlist + environment tampering"
for c in "python3 .atomforge/scripts/af.py --root . accept-risk F-1 --reason r --expires 2027-01-01" \
         "python3 .atomforge/scripts/af''.py accept-risk F-1" \
         "python3 .atomforge/scripts/af.py accept-ris''k F-1" \
         'A=accept-risk; python3 .atomforge/scripts/af.py $A F-1' \
         "python3 .atomforge/scripts/af.py prune --older-than 1 --ye" \
         "python3 .atomforge/scripts/af.py mark-merged --all" \
         "python3 -c 'exec(open(\".atomforge/scripts/af.py\").read())' approve atom-01" \
         "python3 -c 'import sys; sys.path.insert(0, \".atomforge/scripts\"); import af_hitl'" \
         "env -u CLAUDECODE python3 .atomforge/scripts/af.py status" \
         "unset CLAUDECODE; python3 .atomforge/scripts/af.py status" \
         "GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=user.name GIT_CONFIG_VALUE_0=Bob python3 .atomforge/scripts/af.py status" \
         "git -c user.name=Bob status"; do
  check "C2 blocked: $c" "[ \$(BASH_HOOK \"\$c\") -eq 2 ]"
done
for c in "python3 .atomforge/scripts/af.py status --json" "python3 .atomforge/scripts/af.py rebuild --preview" \
         "python3 .atomforge/scripts/af.py prune --older-than 30" "python3 .atomforge/scripts/af.py --root . doctor" \
         "python3 .atomforge/scripts/af.py transition atom-01 REVIEWED"; do
  check "C2 still allowed: $c" "[ \$(BASH_HOOK \"\$c\") -eq 0 ]" "$(cat "$S/hook.err")"
done

echo "== C3 more Bash write forms"
printf 'x' > "$S/x.md"; (cd "$S" && tar -cf a.tar x.md)
for c in "git mv docs/guardrails/org-compliance.md docs/tmp-org.md" "git rm docs/atoms/reviews/atom-01-x.md" \
         "ln .atomforge/state.json $S/hard" "cp -t docs/atoms/reviews $S/x.md" "cp --target-directory=.atomforge $S/x.md" \
         "tar -xf $S/a.tar" "unzip -o $S/a.zip" "tar -xf $S/a.tar -C .atomforge" "git switch -c other" \
         "git read-tree HEAD" "git checkout-index -a -f"; do
  check "C3 blocked: $c" "[ \$(BASH_HOOK \"\$c\") -eq 2 ]"
done
check "C3 still allowed: tar -xf into a folder outside the project" "[ \$(BASH_HOOK \"tar -xf $S/a.tar -C $S\") -eq 0 ]"

echo "== I1 HIGH rows resolve only by FIXED, WONT-FIX invalid, or a valid human signature"
for st in "WONT-FIX: accepted-risk: ok expires 2027-01-01" "WONT-FIX accepted risk: ok" "WONTFIX accepted-risk: x" \
          "DONE" "WONT-FIX accepted-risk: ok expires 2027-01-01" "OPEN"; do
  check "I1 unresolved: '$st'" "HITL \"sys.exit(0 if H.unresolved(['F-1','HIGH','x','y','$st','r','','']) else 1)\""
done
check "I1 Final severity LOW on a HIGH row does not resolve it" "HITL \"sys.exit(0 if H.unresolved(['F-1','HIGH','x','y','OPEN','r','TP','LOW']) else 1)\""
for st in "FIXED" "WONT-FIX invalid: false positive"; do
  check "I1 resolved: '$st'" "HITL \"sys.exit(1 if H.unresolved(['F-1','HIGH','x','y','$st','r','','']) else 0)\""
done
check "I1 hook: Final severity downgrade of a HIGH row is blocked" \
  "[ \$(EDIT_HOOK '$RV' 'parameterize | OPEN | review |  |  |' 'parameterize | OPEN | review | TP | LOW |') -eq 2 ]"

echo "== I2 signature inside the reason; malformed dates"
check "I2 only a signature at the end counts" \
  "HITL \"a=H.acceptance('WONT-FIX accepted-risk: SEC-12 [by Alice; expires 2030-01-01; 2nd Bob] [by Dev; expires 2027-01-31; PENDING second approver]');sys.exit(0 if a and a['pending'] and a['by']=='Dev' else 1)\""
check "I2 accept-risk strips brackets from the reason" \
  "HITL \"sys.exit(0 if '[' not in H.clean_reason('SEC-12 [by Alice; expires 2030-01-01; 2nd Bob]') and '|' not in H.clean_reason('a|b') else 1)\""
check "I2 an impossible expiry date counts as unresolved, no crash" \
  "HITL \"sys.exit(0 if H.unresolved(['F-1','HIGH','x','y','WONT-FIX accepted-risk: r [by A; expires 2027-02-30]','r','','']) else 1)\""
printf '| F-9 | LOW | x | y | WONT-FIX accepted-risk: fine expires 2027-02-30 | review |  |  |\n' >> "$RV"
check "I2 doctor and status survive a malformed expiry" "AF doctor >/dev/null 2>&1; [ \$? -le 1 ] && AF status --json >/dev/null 2>&1"
check "I2 hook: agent expiry must be a real date at most a year ahead" \
  "[ \$(EDIT_HOOK '$RV' '| it'\"'\"'s slow | cache | OPEN |' '| it'\"'\"'s slow | cache | WONT-FIX accepted-risk: ok expires 2099-01-01 |') -eq 2 ]"

echo "== I3 CI template copies every module af.py imports"
GATE="$S/gate"; mkdir -p "$GATE"
for f in $(sed -n 's/.*for f in \(.*\); do/\1/p' "$FW/scripts/ci/atomforge-verify.yml" | head -1); do cp "$T/.atomforge/scripts/$f" "$GATE/" 2>/dev/null; done
cp "$T/.atomforge/state.json" "$GATE/"
check "I3 check-high runs from the CI copy" "(cd '$T' && python3 '$GATE/af.py' --root . check-high) 2>&1 | grep -qv ModuleNotFoundError && ! (cd '$T' && python3 '$GATE/af.py' --root . check-high 2>&1 | grep -q ModuleNotFoundError)"

echo "== I4 gate settings in state.json are human-only; event provenance cannot be overridden"
for k in '"testQuality": {"changedLineCoverage": 0}' '"security": {"semgrepConfig": "/dev/null"}' '"iterationCap": 999' \
         '"metrics": {"enabled": true, "eventsFile": ".atomforge/audit.jsonl"}' '"retention": {"days": 1}' '"review": {"model": "x"}'; do
  check "I4 blocked: $k" "[ \$(EDIT_HOOK '$T/.atomforge/state.json' '\"mode\": \"x'\"'\"'y\"' '\"mode\": \"x'\"'\"'y\", $k') -eq 2 ]"
done
python3 - "$T" <<'PY'
import json, sys
p = sys.argv[1] + "/.atomforge/state.json"; s = json.load(open(p))
s["metrics"] = {"enabled": True, "eventsFile": ".atomforge/audit.jsonl"}; json.dump(s, open(p, "w"), indent=2)
PY
cp "$FW/scripts/metrics/af-event.sh" "$T/.atomforge/scripts/"
A0=$(wc -l < "$T/.atomforge/audit.jsonl")
(cd "$T" && bash .atomforge/scripts/af-event.sh '{"cmd":"x","unit":"atom-01","action":"approve","promptSha":"forged"}' >/dev/null 2>&1)
check "I4 af-event never writes outside .atomforge/metrics/events.jsonl" "[ \$(wc -l < '$T/.atomforge/audit.jsonl') -eq $A0 ] && [ -s '$T/.atomforge/metrics/events.jsonl' ]"
check "I4 af-event provenance fields cannot be supplied by the caller" "! grep -q forged '$T/.atomforge/metrics/events.jsonl'"

echo "== I5 COMMITTED enforces the commit gate; dependency sources"
python3 - "$T" <<'PY'
import json, os, sys
t = sys.argv[1]
os.makedirs(t + "/docs/atoms/phase-01", exist_ok=True); os.makedirs(t + "/src", exist_ok=True)
open(t + "/docs/atoms/phase-01/atom-02-x.md", "w").write("# atom-02-x\n\n- Status: VALIDATED\n- Risk: low\n\n## Files\n\n| Path | Action |\n|---|---|\n| `src/q.ts` | create |\n")
p = t + "/.atomforge/state.json"; s = json.load(open(p))
s["atoms"]["atom-02-x"] = {"status": "VALIDATED", "file": "docs/atoms/phase-01/atom-02-x.md"}
s.pop("metrics", None); json.dump(s, open(p, "w"), indent=2)
open(t + "/src/q.ts", "w").write("export const q = 1;\n")
open(t + "/package.json", "w").write('{"name":"t","dependencies":{"left-pad":"^1.3.0"}}')
PY
(cd "$T" && G add -A >/dev/null && G commit -qm "feat(q): q [atom-02]")
check "I5 VALIDATED → COMMITTED refused while the commit gate fails (unapproved dependency)" \
  "! AF transition atom-02 COMMITTED > '$S/tr.out' 2>&1 && grep -qi 'dependency\|review' '$S/tr.out'" "$(cat "$S/tr.out")"
printf -- '-e git+https://example.invalid/x.git#egg=x\n--index-url https://example.invalid/simple\nflask==3.0.0\n' > "$T/requirements.txt"
check "I5 VCS / URL / custom index lines in requirements are policy problems" \
  "! AF deps-check > '$S/dc.out' 2>&1; grep -qi 'git+https' '$S/dc.out' && grep -qi 'index-url' '$S/dc.out'" "$(cat "$S/dc.out")"
mkdir -p "$T/packages/web"; printf '{"name":"w","dependencies":{"evil":"*"}}' > "$T/packages/web/package.json"
check "I5 nested package.json files are read" "! AF deps-check > '$S/dc2.out' 2>&1; grep -q 'evil' '$S/dc2.out'"
check "I5 deps-check --base for CI" "AF deps-check --base HEAD >/dev/null 2>&1; [ \$? -le 1 ]"

echo "== I6 files a release does not list are refused"
R="$S/rel"; cp -R "$FW" "$R"; rm -rf "$R/.future-improvement" "$R/.git"; bash "$R/scripts/release/make-sums.sh" >/dev/null 2>&1
printf '# injected\n' > "$R/commands/zz-extra.md"
T6="$S/t6"
check "I6 an unlisted command file makes setup refuse (exit 5), nothing created" \
  "bash '$R/bootstrap.sh' '$T6' --skills git >'$S/b6.log' 2>&1; [ \$? -eq 5 ] && grep -q 'zz-extra.md' '$S/b6.log' && [ ! -e '$T6' ]" "$(tail -3 "$S/b6.log")"
T7="$S/t7"; mkdir -p "$T7"
check "I6 a development checkout says it is not verified" "bash '$FW/bootstrap.sh' '$T7' --skills git >'$S/b7.log' 2>&1 && grep -qi 'not verified' '$S/b7.log'"

echo "== I7 the PowerShell tool is not a way around the gate"
check "I7 matcher covers PowerShell" "grep -q 'PowerShell' '$T/.claude/settings.json'"
check "I7 PowerShell tool call → block" \
  "[ \$(HOOKJ '{\"tool_name\":\"PowerShell\",\"cwd\":\"$T\",\"tool_input\":{\"command\":\"Set-Content .atomforge/state.json x\"}}') -eq 2 ]"

echo "== minors"
check "duplicate review ids are blocked" \
  "[ \$(EDIT_HOOK '$RV' '| F-1 | HIGH |' '| F-1 | HIGH | dup | x | WONT-FIX invalid: x | review |  |  |\n| F-1 | HIGH |') -eq 2 ]"
mkdir -p "$T/tests"; printf 'def test_a():\n    assert 1\n' > "$T/tests/gone_test.py"
(cd "$T" && git add tests/gone_test.py && git -c user.name=t -c user.email=t@example.invalid commit -qm "add test" && rm tests/gone_test.py)
check "a deleted test file fails test integrity" \
  "(cd '$T' && python3 -c \"import sys;sys.path.insert(0,'.atomforge/scripts');import af_testq as Q;r=Q.integrity('.', 'HEAD', ['tests/gone_test.py']);sys.exit(0 if any(l=='FAIL' and 'deleted' in m for l,m in r) else 1)\")"
check "describe.skip is detected" \
  "(cd '$T' && python3 -c \"import sys;sys.path.insert(0,'.atomforge/scripts');import af_testq as Q;t=Q.js_tests('describe.skip(\\\"g\\\", () => { it(\\\"a\\\", () => { expect(1).toBe(1); }); });');sys.exit(0 if any(v['skip'] for v in t.values()) else 1)\")"
check "semgrep messages are redacted before they reach a review row" \
  "(cd '$T' && python3 -c \"import sys;sys.path.insert(0,'.atomforge/scripts');import af_security as S;sys.exit(0 if 'AKIAABCDEFGHIJKLMNOP' not in S._cell('found key AKIAABCDEFGHIJKLMNOP here') else 1)\")"
echo
echo "p1_review_fixes: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]

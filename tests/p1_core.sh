#!/usr/bin/env bash
# p1_core.sh: tests for the P1 items after P1-1 (af CLI + schema, recovery, team safety,
# HITL records, retention, provenance, security, test quality, compliance pack, merge).
# Throwaway temp dir; synthetic data only; no model calls.
#
# Usage: bash tests/p1_core.sh            (from the framework root; exit 0 = all pass)
set -u
FW="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
S="$(mktemp -d)"
trap 'rm -rf "$S"' EXIT
PASS=0; FAIL=0
ok()   { PASS=$((PASS+1)); printf '  ok   %s\n' "$1"; }
bad()  { FAIL=$((FAIL+1)); printf '  FAIL %s\n' "$1"; [ -n "${2:-}" ] && printf '       %s\n' "$2"; }
check() { if eval "$2"; then ok "$1"; else bad "$1" "${3:-}"; fi; }
G() { git -c user.email=t@example.invalid -c user.name=tester "$@"; }

T="$S/t"; mkdir -p "$T"; (cd "$T" && git init -q && G commit -q --allow-empty -m init)
bash "$FW/bootstrap.sh" "$T" --skills git,typescript --harness claude >"$S/boot.log" 2>&1
AF() { (cd "$T" && python3 .atomforge/scripts/af.py "$@"); }
HUMAN_AF() { (cd "$T" && env -u CLAUDECODE -u CLAUDE_CODE_CHILD_SESSION python3 .atomforge/scripts/af.py "$@"); }
jq_() { python3 -c 'import json,sys;d=json.load(sys.stdin);print(eval(sys.argv[1]))' "$1"; }
setst() { python3 - "$T" "$1" <<'PY'
import json, sys
p = sys.argv[1] + "/.atomforge/state.json"; s = json.load(open(p, encoding="utf-8-sig"))
exec(sys.argv[2]); json.dump(s, open(p, "w"), indent=2)
PY
}
seed() {  # $1 id $2 status $3 files $4 risk $5 phase-file-prefix(optional) $6 extra body
  python3 - "$T" "$@" <<'PY'
import json, os, sys
t, uid, st, files, risk = sys.argv[1:6]
body = sys.argv[7] if len(sys.argv) > 7 else ""
kind = "atoms" if uid.startswith("atom") else "findings"
path = f"docs/atoms/phase-01/{uid}-x.md" if kind == "atoms" else f"docs/findings/{uid}-x.md"
os.makedirs(os.path.dirname(f"{t}/{path}"), exist_ok=True)
rows = "".join(f"| `{f}` | create |\n" for f in files.split())
open(f"{t}/{path}", "w").write(f"# {uid}-x\n\n- Status: {st}\n- Risk: {risk}\n- Risk tags: []\n\n## Purpose\n\nImplements FR-2 and NFR-1.\n\n"
                               f"## Files\n\n| Path | Action |\n|---|---|\n{rows}\n{body}\n## Implementation\n\n```ts\nexport const a = 1;\n```\n\n## Implementation Log\n\n")
p = f"{t}/.atomforge/state.json"; s = json.load(open(p, encoding="utf-8-sig"))
e = {"status": st, "file": path}
if kind == "atoms": e["phase"] = "phase-01"
s.setdefault(kind, {})[f"{uid}-x"] = e
json.dump(s, open(p, "w"), indent=2)
PY
}

echo "framework: $FW"
echo "== P1-2 af CLI + schema"
check "new scripts installed (af_state.py, state.schema.json)" \
  "[ -f '$T/.atomforge/scripts/af_state.py' ] && [ -f '$T/.atomforge/scripts/state.schema.json' ]"
check "doctor passes on a fresh install" "AF doctor >'$S/doc.out' 2>&1" "$(cat "$S/doc.out")"
setst "s['mode']='fast'; s['nextAtom']='x'"
check "doctor: schema errors (bad enum, bad type) → exit 1" \
  "! AF doctor >'$S/doc.out' 2>&1 && grep -q 'mode' '$S/doc.out' && grep -q 'nextAtom' '$S/doc.out'" "$(cat "$S/doc.out")"
setst "s['mode']='normal'; s['nextAtom']=1; s['stack']=['typescript']; s['srs']={'file':'docs/srs.md','status':'IN-PROGRESS'}"
printf '# SRS\n\n- FR-2: things\n- NFR-1: fast\n' > "$T/docs/srs.md"
seed atom-01 READY "src/a.ts" low
seed atom-02 DRAFT "src/b.ts" low
check "doctor: counter behind existing atoms is an error" "! AF doctor >'$S/doc.out' 2>&1 && grep -q 'counter' '$S/doc.out'"
sed -i '' 's/^- Status: READY/- Status: DRAFT/' "$T/docs/atoms/phase-01/atom-01-x.md"
mkdir -p "$T/docs/atoms/phase-01"; printf '# atom-07-orphan\n\n- Status: DRAFT\n' > "$T/docs/atoms/phase-01/atom-07-orphan.md"
AF doctor >"$S/doc.out" 2>&1
check "doctor: state/doc status mismatch reported" "grep -q 'status-mismatch.*atom-01' '$S/doc.out'"
check "doctor: orphan doc reported" "grep -q 'orphan-doc.*atom-07-orphan' '$S/doc.out'"
check "doctor --json is machine-readable" "AF doctor --json 2>/dev/null | python3 -c 'import json,sys;json.load(sys.stdin)'"
sed -i '' 's/^- Status: DRAFT/- Status: READY/' "$T/docs/atoms/phase-01/atom-01-x.md"; rm "$T/docs/atoms/phase-01/atom-07-orphan.md"
OUT="$(AF next-id atom)"
check "next-id atom skips numbers already used (never reuses)" "[ '$OUT' = atom-03 ]" "$OUT"
check "next-id advances the counter" "[ \"\$(AF next-id atom)\" = atom-04 ]"
check "next-id finding starts at 01" "[ \"\$(AF next-id finding)\" = finding-01 ]"
mkdir -p "$T/docs/decisions"; touch "$T/docs/decisions/ADR-0001-tech-stack.md"
check "next-id adr reads docs/decisions" "[ \"\$(AF next-id adr)\" = ADR-0002 ]"
check "gate define-stack blocked while SRS not READY" "! AF gate define-stack >/dev/null && AF gate define-stack | grep -q 'mark-ready srs'"
setst "s['srs']['status']='READY'"
check "gate define-stack OK once SRS READY" "AF gate define-stack >/dev/null"
check "gate create-plan OK (SRS READY + stack + mode)" "AF gate create-plan >/dev/null"
setst "s['plans']={'phase-01-foundation':'IN-PROGRESS'}"
check "gate create-atoms phase-01 blocked while plan IN-PROGRESS" "! AF gate create-atoms phase-01 >/dev/null"
check "gate implement atom-01 OK (READY, low risk)" "AF gate implement atom-01 >/dev/null"
check "gate implement atom-02 blocked (DRAFT)" "! AF gate implement atom-02 >/dev/null"
check "gate commit blocked for a READY atom" "! AF gate commit atom-01 >/dev/null"
check "gate has no side effects (no lock written)" "[ ! -f '$T/.atomforge/active.json' ]"
check "transition DRAFT->READY (low risk) via CLI" "AF transition atom-02 READY >/dev/null"
check "transition writes doc Status + transitions.jsonl" \
  "grep -q '^- Status: READY' '$T/docs/atoms/phase-01/atom-02-x.md' && grep -q '\"unit\":\"atom-02\"' '$T/.atomforge/transitions.jsonl'"
check "transition to an unknown status refused" "! AF transition atom-02 DONE >/dev/null 2>&1"
check "status --json is machine-readable with units by status" \
  "AF status --json | jq_ 'sorted(d[\"unitsByStatus\"][\"READY\"])' | grep -q \"atom-01', 'atom-02\""
CTX="$(AF context atom-01)"
check "context: unit doc, SRS (FR ids), installed typescript skill" \
  "printf '%s' \"\$CTX\" | grep -q 'atom-01-x.md' && printf '%s' \"\$CTX\" | grep -q 'docs/srs.md.*FR-2' && printf '%s' \"\$CTX\" | grep -q 'skills/typescript.md'" "$CTX"
check "doctor clean again after repairs" "AF doctor >'$S/doc.out' 2>&1" "$(cat "$S/doc.out")"

echo "== P1-9 failure recovery"
# Human-only commands run under a pty with input typed slowly (script forwards EOF early).
PTY_AF() {  # $1 = newline-separated answers, rest = af.py args
  local answers="$1"; shift
  (cd "$T" && { sleep 1; printf '%s\n' "$answers" | while IFS= read -r l; do printf '%s\n' "$l"; sleep 1; done; } \
    | script -q /dev/null env -u CLAUDECODE -u CLAUDE_CODE_CHILD_SESSION python3 .atomforge/scripts/af.py "$@" \
    > "$S/pty.out" 2>&1)
}
mkdir -p "$T/src"; printf 'export const a = 0;\n' > "$T/src/a.ts"; (cd "$T" && G add -A && G commit -qm base)
AF begin atom-01 >/dev/null 2>&1
check "begin takes a checkpoint (files + git ref)" \
  "[ -f '$T/.atomforge/checkpoints/atom-01/run-1/files/src/a.ts' ] && (cd '$T' && git show-ref | grep -q 'refs/af/atom-01/run-1')"
printf 'export const a = 999; // broken attempt\n' > "$T/src/a.ts"; printf 'new\n' > "$T/src/new.ts"
AF end atom-01 >/dev/null 2>&1
check "rollback without --yes only describes" "AF rollback atom-01 | grep -q 'would restore' && grep -q 999 '$T/src/a.ts'"
OUT="$(AF rollback atom-01 --yes 2>&1)"
check "rollback --yes restores planned files and undoes IMPLEMENTED" \
  "grep -q 'a = 0' '$T/src/a.ts' && grep -q '^- Status: READY' '$T/docs/atoms/phase-01/atom-01-x.md'" "$OUT"
check "rollback saved a pre-rollback checkpoint of the broken attempt" "grep -rq 999 '$T/.atomforge/checkpoints/atom-01/'"
check "rollback is recorded (audit + transitions)" \
  "grep -q '\"action\":\"rollback\"' '$T/.atomforge/audit.jsonl' && grep -q '\"via\":\"rollback\"' '$T/.atomforge/transitions.jsonl'"
check "rollback leaves files outside the unit alone" "[ -f '$T/src/new.ts' ]"
setst "s['iterationCap']=2"
AF begin atom-01 >/dev/null 2>&1; AF abort atom-01 >/dev/null 2>&1
OUT="$(AF begin atom-01 2>&1)"; RC=$?
check "iteration cap reached → begin refuses and the unit is BLOCKED" \
  "[ $RC -ne 0 ] && printf '%s' \"\$OUT\" | grep -q 'iteration cap' && grep -q '^- Status: BLOCKED' '$T/docs/atoms/phase-01/atom-01-x.md'" "$OUT"
check "agent cannot leave BLOCKED by transition" "! AF transition atom-01 READY >/dev/null 2>&1"
check "agent cannot run unblock (hook)" "printf '%s' '{\"tool_name\":\"Bash\",\"cwd\":\"$T\",\"tool_input\":{\"command\":\"python3 .atomforge/scripts/af.py unblock atom-01 --reason x\"}}' | (cd '$T' && CLAUDE_PROJECT_DIR='$T' python3 .atomforge/scripts/af_gate.py) >/dev/null 2>&1; [ \$? -eq 2 ]"
PTY_AF "atom-01" unblock atom-01 --reason "split the atom"
check "human unblock (pty) → back to READY, count reset" \
  "grep -q '^- Status: READY' '$T/docs/atoms/phase-01/atom-01-x.md' && AF begin atom-01 >/dev/null 2>&1 && AF abort atom-01 >/dev/null 2>&1" "$(tr -d '\r' < "$S/pty.out" | tail -3)"
sed -i '' 's/^- Status: READY/- Status: VALIDATED/' "$T/docs/atoms/phase-01/atom-01-x.md"
check "doctor reports the mismatch" "! AF doctor >/dev/null 2>&1"
PTY_AF "atom-01" repair atom-01 --use state --reason "doc edited by mistake"
check "human repair --use state rewrites the doc" "grep -q '^- Status: READY' '$T/docs/atoms/phase-01/atom-01-x.md'" "$(tr -d '\r' < "$S/pty.out" | tail -3)"
setst "s['iterationCap']=5"

echo "== P1-8 team / branch safety"
check ".gitattributes managed block: union merge for the append-only logs" \
  "grep -q '.atomforge/transitions.jsonl merge=union' '$T/.gitattributes' && grep -q 'audit.jsonl merge=union' '$T/.gitattributes'"
bash "$FW/bootstrap.sh" "$T" --skills git,typescript --harness claude >/dev/null 2>&1
check ".gitattributes block not duplicated on re-run" "[ \$(grep -c 'ATOMFORGE:BEGIN' '$T/.gitattributes') -eq 1 ]"
BS="$(AF next-id atom --branch-safe)"
check "branch-safe id has a 4-char suffix (atom-NN.xxxx)" "printf '%s' '$BS' | grep -Eq '^atom-[0-9]+\.[a-z0-9]{4}$'" "$BS"
seed "$BS" READY "src/bs.ts" low
check "a branch-safe unit is a distinct unit (begin/abort work)" "AF begin '$BS' >/dev/null 2>&1 && AF abort '$BS' >/dev/null 2>&1"
check "schema accepts branch-safe keys" "AF doctor >/dev/null 2>&1 || ! AF doctor 2>&1 | grep -q 'unexpected key'"
# union merge: two branches both append transitions → no conflict, both lines kept
(cd "$T" && G add -A >/dev/null && G commit -qm "p18 base" && G checkout -qb side \
  && printf '{"unit":"atom-90","from":"DRAFT","to":"READY"}\n' >> .atomforge/transitions.jsonl && G commit -qam side \
  && G checkout -q - && printf '{"unit":"atom-91","from":"DRAFT","to":"READY"}\n' >> .atomforge/transitions.jsonl \
  && G commit -qam main && G merge -q --no-edit side) >"$S/merge.out" 2>&1; RC=$?
check "merging two branches' transitions.jsonl: no conflict, both lines kept" \
  "[ $RC -eq 0 ] && grep -q atom-90 '$T/.atomforge/transitions.jsonl' && grep -q atom-91 '$T/.atomforge/transitions.jsonl'" "$(cat "$S/merge.out")"
# rebuild state.json from the docs
seed atom-05 DRAFT "src/auth/session.ts" high
setst "s['atoms']['atom-05-x']['status']='REVIEWED'"
sed -i '' 's/^- Status: DRAFT/- Status: REVIEWED/' "$T/docs/atoms/phase-01/atom-05-x.md"
PTY_AF "atom-05
ticket-9" approve atom-05
check "(setup) human approved atom-05" "grep -q '\"action\":\"approve\".*atom-05' '$T/.atomforge/audit.jsonl'" "$(tr -d '\r' < "$S/pty.out" | tail -2)"
seed atom-06 DRAFT "src/auth/x.ts" high
sed -i '' 's/^- Status: DRAFT/- Status: READY/' "$T/docs/atoms/phase-01/atom-06-x.md"   # forged doc status
cp "$T/.atomforge/state.json" "$S/state.before"
python3 -c "import json;p='$T/.atomforge/state.json';s=json.load(open(p));s['atoms']={};s['findings']={};json.dump(s,open(p,'w'))"  # 'lost in a merge'
check "rebuild is human-only for the agent (hook)" \
  "printf '%s' '{\"tool_name\":\"Bash\",\"cwd\":\"$T\",\"tool_input\":{\"command\":\"python3 .atomforge/scripts/af.py rebuild\"}}' | (cd '$T' && CLAUDE_PROJECT_DIR='$T' python3 .atomforge/scripts/af_gate.py) >/dev/null 2>&1; [ \$? -eq 2 ]"
check "rebuild --preview is allowed for the agent (hook)" \
  "printf '%s' '{\"tool_name\":\"Bash\",\"cwd\":\"$T\",\"tool_input\":{\"command\":\"python3 .atomforge/scripts/af.py rebuild --preview\"}}' | (cd '$T' && CLAUDE_PROJECT_DIR='$T' python3 .atomforge/scripts/af_gate.py) >/dev/null 2>&1"
check "rebuild --preview lists changes and writes nothing" \
  "AF rebuild --preview | grep -q 'registered from' && python3 -c \"import json,sys;sys.exit(0 if json.load(open('$T/.atomforge/state.json'))['atoms']=={} else 1)\""
PTY_AF "rebuild" rebuild
STJ="$T/.atomforge/state.json"
check "rebuild (human, pty) re-registers every unit from the docs" \
  "python3 -c \"import json,sys;a=json.load(open('$STJ'))['atoms'];sys.exit(0 if {'atom-01-x','atom-05-x','atom-06-x'} <= set(a) else 1)\"" "$(tr -d '\r' < "$S/pty.out" | tail -3)"
check "rebuild restores the human approval from the audit log" \
  "python3 -c \"import json,sys;e=json.load(open('$STJ'))['atoms']['atom-05-x'];sys.exit(0 if e.get('certifiedBy') and e.get('approvedDocSha') else 1)\""
check "rebuild does not trust a forged READY on a high-risk atom (→ REVIEWED)" \
  "python3 -c \"import json,sys;e=json.load(open('$STJ'))['atoms']['atom-06-x'];sys.exit(0 if e['status']=='REVIEWED' else 1)\""
check "rebuild keeps a backup of the old state.json" "ls '$T/.atomforge/' | grep -q 'state.json.bak.'"
check "rebuild keeps non-derivable settings (mode, stack)" \
  "python3 -c \"import json,sys;s=json.load(open('$STJ'));sys.exit(0 if s.get('mode')=='normal' and 'typescript' in s.get('stack',[]) else 1)\""

echo "== P1-13 HITL records"
git -C "$T" config user.name tester
RV="$T/docs/atoms/reviews/atom-07-x.md"
seed atom-07 READY "src/b.ts" low
mkdir -p "$T/docs/atoms/reviews"
cat > "$RV" <<'MD'
# Review Findings — atom-07-x

| ID | Severity | Finding | Suggested fix | Status | Found by | Label | Final severity |
|---|---|---|---|---|---|---|---|
| F-1 | HIGH | SQL injection in the loan search query | parameterize | OPEN | review-session |  |  |
| F-2 | HIGH | N+1 query on the list page | batch load | OPEN | review-session |  |  |
| F-3 | MEDIUM | missing index | add index | OPEN | review-session |  |  |
MD
HOOK_EDIT() {  # $1 file, $2 old, $3 new → hook exit code
  python3 - "$T" "$1" "$2" "$3" <<'PY' | (cd "$T" && CLAUDE_PROJECT_DIR="$T" CLAUDECODE=1 python3 .atomforge/scripts/af_gate.py) >/dev/null 2>"$S/hook.err"
import json, sys
t, f, o, n = sys.argv[1:5]
print(json.dumps({"tool_name": "Edit", "cwd": t, "tool_input": {"file_path": f, "old_string": o, "new_string": n}}))
PY
  echo $?
}
check "hook: agent may not accept-risk a HIGH row" \
  "[ \$(HOOK_EDIT '$RV' '| F-2 | HIGH | N+1 query on the list page | batch load | OPEN |' '| F-2 | HIGH | N+1 query on the list page | batch load | WONT-FIX accepted-risk: later expires 2027-01-01 |') -eq 2 ]"
check "hook: agent may not defer a HIGH row either" \
  "[ \$(HOOK_EDIT '$RV' '| F-2 | HIGH | N+1 query on the list page | batch load | OPEN |' '| F-2 | HIGH | N+1 query on the list page | batch load | WONT-FIX deferred: phase 3 |') -eq 2 ]"
check "hook: agent may not write an approver signature" \
  "[ \$(HOOK_EDIT '$RV' '| F-3 | MEDIUM | missing index | add index | OPEN |' '| F-3 | MEDIUM | missing index | add index | WONT-FIX accepted-risk: ok [by x; expires 2027-01-01] |') -eq 2 ]"
check "hook: MEDIUM accepted-risk without an expiry is refused" \
  "[ \$(HOOK_EDIT '$RV' '| F-3 | MEDIUM | missing index | add index | OPEN |' '| F-3 | MEDIUM | missing index | add index | WONT-FIX accepted-risk: small table |') -eq 2 ]"
SOON=$(python3 -c 'import datetime as d;print(d.date.today()+d.timedelta(days=180))')
check "hook: MEDIUM accepted-risk with an expiry is allowed" \
  "[ \$(HOOK_EDIT '$RV' '| F-3 | MEDIUM | missing index | add index | OPEN |' '| F-3 | MEDIUM | missing index | add index | WONT-FIX accepted-risk: small table expires $SOON |') -eq 0 ]"
check "hook: MEDIUM accepted-risk more than a year ahead is refused" \
  "[ \$(HOOK_EDIT '$RV' '| F-3 | MEDIUM | missing index | add index | OPEN |' '| F-3 | MEDIUM | missing index | add index | WONT-FIX accepted-risk: small table expires 2099-01-01 |') -eq 2 ]"
check "hook: downgrading a HIGH to MEDIUM then deferring still counts as HIGH" \
  "[ \$(HOOK_EDIT '$RV' '| F-2 | HIGH | N+1 query on the list page | batch load | OPEN | review-session |  |  |' '| F-2 | HIGH | N+1 query on the list page | batch load | WONT-FIX deferred: x | review-session | TP | MEDIUM |') -eq 2 ]"
check "hook: accept-risk / second-approve / override-human are human-only" \
  "printf '%s' '{\"tool_name\":\"Bash\",\"cwd\":\"$T\",\"tool_input\":{\"command\":\"python3 .atomforge/scripts/af.py accept-risk F-2\"}}' | (cd '$T' && CLAUDE_PROJECT_DIR='$T' python3 .atomforge/scripts/af_gate.py) >/dev/null 2>&1; [ \$? -eq 2 ]"
check "accept-risk refuses without a terminal / inside the agent" \
  "! (cd '$T' && CLAUDECODE=1 python3 .atomforge/scripts/af.py accept-risk F-2 --reason r --expires 2027-01-01) >/dev/null 2>&1"
EXP=$(python3 -c 'import datetime as d;print((d.date.today()+d.timedelta(days=30)).isoformat())')
PTY_AF "F-2" accept-risk F-2 --reason "perf only, 50 rows max" --expires "$EXP"
check "human accept-risk signs a HIGH non-security row" \
  "grep -q \"| F-2 | HIGH .*WONT-FIX accepted-risk: perf only, 50 rows max \[by tester; expires $EXP\]\" '$RV'" "$(tr -d '\r' < "$S/pty.out" | tail -3)"
check "accept-risk is audited with approver, reason and expiry" \
  "grep '\"action\":\"accept-risk\"' '$T/.atomforge/audit.jsonl' | grep -q '\"expires\":\"$EXP\"'"
PTY_AF "F-1" accept-risk F-1 --reason "WAF rule in front" --expires "$EXP"
check "HIGH security accept-risk waits for a second approver" \
  "grep -q 'F-1 | HIGH .*PENDING second approver' '$RV'" "$(tr -d '\r' < "$S/pty.out" | tail -3)"
check "a pending security acceptance is still unresolved (check-high fails)" "! AF check-high >/dev/null 2>&1"
PTY_AF "F-1" second-approve F-1
check "second-approve refuses the same person" "grep -q 'PENDING second approver' '$RV' && tr -d '\r' < '$S/pty.out' | grep -qi 'different'"
git -C "$T" config user.name approver2
PTY_AF "F-1" second-approve F-1
git -C "$T" config user.name tester
check "second-approve by a different person completes it" "grep -q 'F-1 | HIGH .*2nd approver2\]' '$RV'" "$(tr -d '\r' < "$S/pty.out" | tail -3)"
check "check-high passes once both HIGHs are signed" "AF check-high >/dev/null 2>&1" "$(AF check-high 2>&1 | tail -2)"
python3 - "$RV" <<'PY'
import sys, re
p = sys.argv[1]; s = open(p).read()
open(p, "w").write(re.sub(r"(F-2 \| HIGH .*expires )\d{4}-\d{2}-\d{2}", r"\g<1>2020-01-01", s))
PY
check "an expired acceptance becomes unresolved again" "! AF check-high >/dev/null 2>&1"
check "status --json lists expired / expiring acceptances" \
  "AF status --json | jq_ '[x[\"id\"] for x in d[\"expiringAcceptances\"]]' | grep -q \"'F-2'\""
check "doctor warns about an expired acceptance" "AF doctor | grep -q 'EXPIRED'"
check "hook: agent may not edit readyOverride in state.json" \
  "[ \$(HOOK_EDIT '$T/.atomforge/state.json' '\"mode\"' '\"readyOverride\": true, \"mode\"') -eq 2 ]"
check "override run by the agent is recorded as 'agent' with reason and expiry" \
  "(cd '$T' && CLAUDECODE=1 python3 .atomforge/scripts/af.py override srs --reason 'two open questions are non-blocking' --expires $EXP) >/dev/null && AF status --json | jq_ 'd[\"overrides\"][\"srs\"][\"by\"]+\"|\"+d[\"overrides\"][\"srs\"][\"expires\"]' | grep -qx 'agent|$EXP'"
check "override run in the user's terminal is recorded as user:<name>" \
  "HUMAN_AF override srs --reason 'signed off in standup' --expires $EXP >/dev/null && AF status --json | jq_ 'd[\"overrides\"][\"srs\"][\"by\"]' | grep -qx 'user:tester'"
check "override refuses high-risk atoms (af.py approve applies)" \
  "seed atom-08 REVIEWED 'src/auth/y.ts' high; ! AF override atom-08 --reason x --expires $EXP >/dev/null 2>&1"
check "override needs a reason and an expiry" "! AF override srs --reason '' --expires $EXP >/dev/null 2>&1 && ! AF override srs --reason x >/dev/null 2>&1"
check "doctor/state schema still valid after HITL records" "AF doctor --json | jq_ 'len([x for x in d if x[\"check\"]==\"schema\"])' | grep -qx 0"

echo "== P1-12 retention and hygiene"
check "setup ignores local evidence by default" "grep -qx '.atomforge/metrics/evidence/' '$T/.gitignore'"
check "hook: ignored evidence is still protected from the agent" \
  "printf '%s' '{\"tool_name\":\"Bash\",\"cwd\":\"$T\",\"tool_input\":{\"command\":\"echo x > .atomforge/metrics/evidence/testruns.jsonl\"}}' | (cd '$T' && CLAUDE_PROJECT_DIR='$T' CLAUDECODE=1 python3 .atomforge/scripts/af_gate.py) >/dev/null 2>&1; [ \$? -eq 2 ]"
T2="$S/t2"; mkdir -p "$T2"; (cd "$T2" && git init -q)
bash "$FW/bootstrap.sh" "$T2" --skills git --harness claude --commit-evidence >/dev/null 2>&1
check "--commit-evidence opts in (evidence not ignored, recorded in state)" \
  "! grep -qx '.atomforge/metrics/evidence/' '$T2/.gitignore' && python3 -c \"import json,sys;sys.exit(0 if json.load(open('$T2/.atomforge/state.json'))['retention']['commitEvidence'] is True else 1)\""
bash "$FW/bootstrap.sh" "$T2" --skills git --harness claude >/dev/null 2>&1
check "re-running setup keeps the opt-in" "! grep -qx '.atomforge/metrics/evidence/' '$T2/.gitignore'"
check "prune with no --older-than and no retention.days refuses" \
  "! AF prune >/dev/null 2>&1 && AF prune 2>&1 | grep -qi 'compliance'"
# old and new artefacts (synthetic)
E="$T/.atomforge/metrics/evidence"; mkdir -p "$E/snapshots" "$T/.atomforge/metrics"
printf 'old\n' > "$E/snapshots/atom-01-impl-1.patch"; printf 'new\n' > "$E/snapshots/atom-01-impl-9.patch"
printf '{}\n' > "$E/toolcalls.jsonl"; printf 'x\n' > "$T/.atomforge/state.json.bak.20200101"
touch -t 202001010000 "$E/snapshots/atom-01-impl-1.patch" "$E/toolcalls.jsonl" "$T/.atomforge/state.json.bak.20200101"
python3 - "$T" <<'PY'
import json, os, sys
t = sys.argv[1]
for uid, st in (("atom-90", "COMMITTED"), ("atom-91", "READY")):
    d = f"{t}/.atomforge/checkpoints/{uid}/run-1"; os.makedirs(d + "/files", exist_ok=True)
    json.dump({"unit": uid, "name": "run-1", "ts": "2020-01-01T00:00:00Z", "files": {}}, open(d + "/checkpoint.json", "w"))
p = t + "/.atomforge/state.json"; s = json.load(open(p))
s["atoms"]["atom-90-x"] = {"status": "COMMITTED", "file": "docs/atoms/phase-01/atom-90-x.md"}
s["atoms"]["atom-91-x"] = {"status": "READY", "file": "docs/atoms/phase-01/atom-91-x.md"}
json.dump(s, open(p, "w"), indent=2)
for uid, st in (("atom-90", "COMMITTED"), ("atom-91", "READY")):
    open(f"{t}/docs/atoms/phase-01/{uid}-x.md", "w").write(f"# {uid}-x\n\n- Status: {st}\n- Risk: low\n\n## Files\n\n| Path | Action |\n|---|---|\n| `src/z.ts` | create |\n")
PY
(cd "$T" && git update-ref refs/af/atom-90/run-1 HEAD)
check "prune --older-than (preview) lists old artefacts and deletes nothing" \
  "AF prune --older-than 30 > '$S/prune.out' 2>&1; grep -q 'atom-01-impl-1.patch' '$S/prune.out' && grep -q 'state.json.bak.20200101' '$S/prune.out' && grep -q 'atom-90/run-1' '$S/prune.out' && [ -f '$E/snapshots/atom-01-impl-1.patch' ]" "$(cat "$S/prune.out")"
check "preview never lists recent files, open units' checkpoints, or the audit logs" \
  "! grep -Eq '^  .*(impl-9|atom-91|audit.jsonl|transitions.jsonl|events.jsonl)' '$S/prune.out'"
check "prune --yes is human-only (agent refused)" "! AF prune --older-than 30 --yes >/dev/null 2>&1 && [ -f '$E/snapshots/atom-01-impl-1.patch' ]"
check "hook: prune --yes is human-only" \
  "printf '%s' '{\"tool_name\":\"Bash\",\"cwd\":\"$T\",\"tool_input\":{\"command\":\"python3 .atomforge/scripts/af.py prune --older-than 30 --yes\"}}' | (cd '$T' && CLAUDE_PROJECT_DIR='$T' python3 .atomforge/scripts/af_gate.py) >/dev/null 2>&1; [ \$? -eq 2 ]"
PTY_AF "prune" prune --older-than 30 --yes
check "human prune deletes the old artefacts" \
  "[ ! -e '$E/snapshots/atom-01-impl-1.patch' ] && [ ! -e '$T/.atomforge/state.json.bak.20200101' ] && [ ! -e '$T/.atomforge/checkpoints/atom-90/run-1' ] && [ ! -e '$E/toolcalls.jsonl' ]" "$(tr -d '\r' < "$S/pty.out" | tail -3)"
check "human prune keeps recent files and open units' checkpoints" \
  "[ -f '$E/snapshots/atom-01-impl-9.patch' ] && [ -d '$T/.atomforge/checkpoints/atom-91/run-1' ]"
check "prune drops the checkpoint git ref" "! (cd '$T' && git show-ref | grep -q 'refs/af/atom-90/run-1')"
check "prune is audited and records each pruned path" \
  "grep -q '\"action\":\"prune\"' '$T/.atomforge/audit.jsonl' && grep -q 'snapshots/atom-01-impl-1.patch' '$T/.atomforge/metrics/pruned.jsonl'"
printf '%s\n' '{"cmd":"implement","unit":"atom-01","run":1,"ts":"2026-01-01T00:00:00Z","snapshot":"snapshots/atom-01-impl-1.patch","filesPlanned":[]}' > "$T/.atomforge/metrics/events.jsonl"
python3 "$FW/scripts/metrics/af_verify.py" --root "$T" >/dev/null 2>&1
check "verifier reports a pruned snapshot as SKIP, not FAIL" \
  "python3 -c \"import json,sys;r=[x for x in json.load(open('$T/.atomforge/metrics/verify.json')) if x['check']=='snapshot'];sys.exit(0 if r and r[0]['status']=='SKIP' and 'pruned' in r[0]['detail'] else 1)\"" "$(cat "$T/.atomforge/metrics/verify.json" 2>/dev/null | head -c 600)"
setst "s['retention']={'days': 30}"
check "retention.days is the default for --older-than" "AF prune 2>&1 | grep -q 'older than 30 day'"

echo "== P1-7 provenance"
MAN="$T/.atomforge/manifest.json"
check "manifest records per-file sha256 for installed framework files" \
  "python3 -c \"import json,sys;f=json.load(open('$MAN'))['files'];sys.exit(0 if len(f.get('.atomforge/commands/implement.md',''))==64 and '.atomforge/scripts/af_gate.py' in f and '.claude/agents/atom-reviewer.md' in f else 1)\""
check "manifest never lists state, logs or backups" \
  "! python3 -c \"import json;print('\\n'.join(json.load(open('$MAN'))['files']))\" | grep -Eq 'state.json|audit|\.bak\.|events.jsonl'"
check "doctor is clean on an unmodified install" "! AF doctor | grep -q 'modified'"
printf '\n<!-- local tweak -->\n' >> "$T/.atomforge/commands/implement.md"
check "doctor warns about a locally modified command" "AF doctor | grep -E '^WARN .*modified' | grep -q 'commands/implement.md'"
cp "$T/.atomforge/scripts/af_gate.py" "$S/gate.keep"; printf '\n# patched\n' >> "$T/.atomforge/scripts/af_gate.py"
check "doctor errors on a modified gate script" "AF doctor | grep -E '^ERROR .*modified' | grep -q 'af_gate.py'; [ \$? -eq 0 ] && ! AF doctor >/dev/null 2>&1"
cp "$S/gate.keep" "$T/.atomforge/scripts/af_gate.py"
check "hook: manifest.json is protected from the agent" \
  "printf '%s' '{\"tool_name\":\"Write\",\"cwd\":\"$T\",\"tool_input\":{\"file_path\":\"$MAN\",\"content\":\"{}\"}}' | (cd '$T' && CLAUDE_PROJECT_DIR='$T' CLAUDECODE=1 python3 .atomforge/scripts/af_gate.py) >/dev/null 2>&1; [ \$? -eq 2 ]"
T3="$S/t3"; mkdir -p "$T3"; (cd "$T3" && git init -q)
bash "$FW/bootstrap.sh" "$T3" --skills git --harness claude --metrics >/dev/null 2>&1
(cd "$T3" && .atomforge/scripts/af-event.sh '{"cmd":"implement","unit":"atom-01"}' >/dev/null 2>&1)
check "events carry the prompt hash of the command and the instructions" \
  "tail -1 '$T3/.atomforge/metrics/events.jsonl' | python3 -c \"import json,sys;e=json.loads(sys.stdin.read());sys.exit(0 if len(e.get('promptSha',''))==16 and len(e.get('instructionsSha',''))==16 and e.get('promptModified') is False else 1)\"" "$(tail -1 "$T3/.atomforge/metrics/events.jsonl" 2>/dev/null)"
printf '\nx\n' >> "$T3/.atomforge/commands/implement.md"
(cd "$T3" && .atomforge/scripts/af-event.sh '{"cmd":"implement","unit":"atom-01"}' >/dev/null 2>&1)
check "an event from a locally modified command says so" \
  "tail -1 '$T3/.atomforge/metrics/events.jsonl' | grep -q '\"promptModified\":true'"
R="$S/rel"; cp -R "$FW" "$R"; rm -rf "$R/.future-improvement"
bash "$R/scripts/release/make-sums.sh" >/dev/null 2>&1
check "release script writes SHA256SUMS over the shipped files" \
  "[ -s '$R/SHA256SUMS' ] && grep -q ' bootstrap.sh$' '$R/SHA256SUMS' && grep -q ' commands/implement.md$' '$R/SHA256SUMS' && ! grep -Eq ' tests/| SHA256SUMS$' '$R/SHA256SUMS'"
T4="$S/t4"; mkdir -p "$T4"; (cd "$T4" && git init -q)
check "setup verifies SHA256SUMS when present" "bash '$R/bootstrap.sh' '$T4' --skills git >'$S/b4.log' 2>&1 && grep -qi 'checksums verified' '$S/b4.log'" "$(tail -3 "$S/b4.log")"
printf '\n# tampered\n' >> "$R/commands/implement.md"
T5="$S/t5"; mkdir -p "$T5"; (cd "$T5" && git init -q)
check "setup refuses a tampered framework copy" \
  "! bash '$R/bootstrap.sh' '$T5' --skills git >'$S/b5.log' 2>&1 && grep -q 'implement.md' '$S/b5.log' && [ ! -d '$T5/.atomforge' ]" "$(tail -3 "$S/b5.log")"

echo "== P1-3 security in the SDLC"
check "security skills are installed by default" \
  "[ -f '$T/.atomforge/skills/owasp.md' ] && [ -f '$T/.atomforge/skills/secrets.md' ] && [ -f '$T/.atomforge/skills/dependencies.md' ]"
check "SRS blueprint has the mandatory NFR checklist" \
  "(for k in 'Authentication' 'Authorization' 'Audit logging' 'Encryption in transit' 'Encryption at rest' 'Data classification' 'Retention' 'Availability' 'Accessibility'; do grep -q \"\$k\" '$T/.atomforge/blueprints/srs-blueprint.md' || exit 1; done)"
mkdir -p "$T/src"; printf 'const k = "SYNTHETIC-NOT-A-SECRET";\nexport const b = eval(k);\n' > "$T/src/b.ts"
check "scan with no scanners installed says so and exits 0" \
  "(cd '$T' && PATH=/usr/bin:/bin python3 .atomforge/scripts/af.py scan atom-07) > '$S/scan0.out' 2>&1 && grep -q 'gitleaks: not installed' '$S/scan0.out' && grep -q 'semgrep: not installed' '$S/scan0.out'" "$(cat "$S/scan0.out" 2>/dev/null)"
STUB="$S/stub"; mkdir -p "$STUB"
cat > "$STUB/gitleaks" <<'SH'
#!/bin/sh
out=""; while [ $# -gt 0 ]; do [ "$1" = "--report-path" ] && out="$2"; shift; done
printf '[{"RuleID":"generic-api-key","File":"src/b.ts","StartLine":1,"Secret":"REDACTED","Match":"REDACTED"}]' > "$out"; exit 0
SH
cat > "$STUB/semgrep" <<'SH'
#!/bin/sh
printf '{"results":[{"check_id":"js.eval-injection","path":"src/b.ts","start":{"line":2},"extra":{"severity":"ERROR","message":"eval of dynamic input"}},{"check_id":"js.weak-x","path":"src/b.ts","start":{"line":1},"extra":{"severity":"WARNING","message":"weak thing"}}]}'
SH
cat > "$STUB/npm" <<'SH'
#!/bin/sh
printf '{"vulnerabilities":{"lodash":{"name":"lodash","severity":"high"},"minimist":{"name":"minimist","severity":"moderate"}}}'
SH
chmod +x "$STUB"/*; printf '{"name":"t","version":"1.0.0","dependencies":{}}\n' > "$T/package.json"; printf '{}\n' > "$T/package-lock.json"
(cd "$T" && G add -A >/dev/null && G commit -qm deps-base)
(cd "$T" && PATH="$STUB:$PATH" python3 .atomforge/scripts/af.py scan atom-07) > "$S/scan1.out" 2>&1; SRC=$?
check "scan exits 1 when it records a HIGH" "[ $SRC -eq 1 ]" "$(cat "$S/scan1.out")"
check "gitleaks hit → HIGH row with rule and file:line, never the value" \
  "grep -q '| HIGH | possible secret (gitleaks generic-api-key) .*src/b.ts:1' '$RV' && ! grep -q 'SYNTHETIC-NOT-A-SECRET' '$RV'"
check "semgrep ERROR → HIGH, WARNING → MEDIUM" \
  "grep -q '| HIGH | semgrep js.eval-injection: eval of dynamic input .*src/b.ts:2' '$RV' && grep -q '| MEDIUM | semgrep js.weak-x' '$RV'"
check "npm audit high → HIGH, moderate → MEDIUM" \
  "grep -q '| HIGH | npm audit: lodash' '$RV' && grep -q '| MEDIUM | npm audit: minimist' '$RV'"
check "scan rows are Found by review-change" "grep 'semgrep js.eval' '$RV' | grep -q '| review-change |'"
(cd "$T" && PATH="$STUB:$PATH" python3 .atomforge/scripts/af.py scan atom-07) >/dev/null 2>&1
check "re-running scan adds no duplicate rows" "[ \$(grep -c 'js.eval-injection' '$RV') -eq 1 ]"
python3 - "$T" <<'PY'
import json, sys
t = sys.argv[1]; p = t + "/package.json"; d = json.load(open(p))
d["dependencies"]["left-pad"] = "^1.3.0"; json.dump(d, open(p, "w"))
open(t + "/requirements.txt", "w").write("requests>=2\n")
PY
check "deps-check: a new unpinned dependency fails" \
  "! AF deps-check atom-07 > '$S/deps1.out' 2>&1 && grep -q 'left-pad.*not pinned' '$S/deps1.out' && grep -q 'requests.*not pinned' '$S/deps1.out'" "$(cat "$S/deps1.out")"
python3 - "$T" <<'PY'
import json, os, sys
t = sys.argv[1]; p = t + "/package.json"; d = json.load(open(p))
d["dependencies"]["left-pad"] = "1.3.0"; d["dependencies"]["gpl-thing"] = "2.0.0"; json.dump(d, open(p, "w"))
open(t + "/requirements.txt", "w").write("requests==2.32.3\n")
for n, lic in (("left-pad", "MIT"), ("gpl-thing", "GPL-3.0")):
    os.makedirs(f"{t}/node_modules/{n}", exist_ok=True)
    json.dump({"name": n, "version": "x", "license": lic}, open(f"{t}/node_modules/{n}/package.json", "w"))
PY
check "deps-check: pinned but unapproved still fails; license reported" \
  "! AF deps-check atom-07 > '$S/deps2.out' 2>&1 && grep -q 'left-pad@1.3.0.*MIT.*not approved' '$S/deps2.out' && grep -q 'gpl-thing@2.0.0.*GPL-3.0.*not in the allowed licenses' '$S/deps2.out' && grep -q 'requests@2.32.3.*unknown' '$S/deps2.out'" "$(cat "$S/deps2.out")"
setst "s['atoms']['atom-07-x']['status']='VALIDATED'"; sed -i '' 's/^- Status: READY/- Status: VALIDATED/' "$T/docs/atoms/phase-01/atom-07-x.md"
check "gate commit lists every blocker, including the dependency policy" \
  "! AF gate commit atom-07 > '$S/gate.out' 2>&1; grep -q 'dependency policy: .*left-pad' '$S/gate.out' && grep -q 'unresolved HIGH' '$S/gate.out'" "$(cat "$S/gate.out")"
check "hook: agent may not edit dependencyPolicy" \
  "[ \$(HOOK_EDIT '$T/.atomforge/state.json' '\"mode\"' '\"dependencyPolicy\": {\"approved\": {\"left-pad@1.3.0\": {}}}, \"mode\"') -eq 2 ]"
check "hook: approve-dep is human-only" \
  "printf '%s' '{\"tool_name\":\"Bash\",\"cwd\":\"$T\",\"tool_input\":{\"command\":\"python3 .atomforge/scripts/af.py approve-dep left-pad@1.3.0 --reason x\"}}' | (cd '$T' && CLAUDE_PROJECT_DIR='$T' python3 .atomforge/scripts/af_gate.py) >/dev/null 2>&1; [ \$? -eq 2 ]"
PTY_AF "left-pad@1.3.0" approve-dep left-pad@1.3.0 --reason "string padding, reviewed"
PTY_AF "requests@2.32.3" approve-dep requests@2.32.3 --license Apache-2.0 --reason "HTTP client"
check "approve-dep records approver, reason and license" \
  "python3 -c \"import json,sys;a=json.load(open('$T/.atomforge/state.json'))['dependencyPolicy']['approved'];x=a['left-pad@1.3.0'];y=a['requests@2.32.3'];sys.exit(0 if x['by']=='tester' and x['license']=='MIT' and y['license']=='Apache-2.0' else 1)\"" "$(tr -d '\r' < "$S/pty.out" | tail -3)"
PTY_AF "gpl-thing@2.0.0" approve-dep gpl-thing@2.0.0 --reason "needed"
check "approve-dep refuses a disallowed license without --license-exception" \
  "! grep -q 'gpl-thing' '$T/.atomforge/state.json' && tr -d '\r' < '$S/pty.out' | grep -qi 'license-exception'"
PTY_AF "gpl-thing@2.0.0" approve-dep gpl-thing@2.0.0 --reason "legal ticket LEG-1" --license-exception
check "deps-check passes once every new dependency is approved" "AF deps-check atom-07 >/dev/null 2>&1" "$(AF deps-check atom-07 2>&1 | tail -3)"

echo "== P1-5 test quality floor"
seed atom-10 READY "src/c.py tests/test_c.py src/d.ts tests/d.test.ts" low
mkdir -p "$T/tests"
cat > "$T/tests/test_c.py" <<'PY'
import pytest
from src.c import f

def test_one():
    assert f(1) == 2

def test_two():
    assert f(2) == 3

def test_three():
    with pytest.raises(ValueError):
        f(-1)
PY
printf 'def f(x):\n    if x < 0:\n        raise ValueError(x)\n    return x + 1\n' > "$T/src/c.py"
cat > "$T/tests/d.test.ts" <<'TS'
import { d } from "../src/d";
it("adds", () => {
  expect(d(1)).toBe(2);
});
TS
printf 'export const d = (x: number) => x + 1;\n' > "$T/src/d.ts"
(cd "$T" && G add -A >/dev/null && G commit -qm tq-base)
AF begin atom-10 >/dev/null 2>&1
cat > "$T/tests/test_c.py" <<'PY'
import pytest
from src.c import f

def test_one():
    assert f(1) == 2

@pytest.mark.skip(reason="flaky")
def test_three():
    with pytest.raises(ValueError):
        f(-1)

def test_four():
    f(4)

class TestX:
    def test_method(self):
        self.assertEqual(f(0), 1)
PY
cat > "$T/tests/d.test.ts" <<'TS'
import { d } from "../src/d";
it("adds", () => {
  expect(d(1)).toBe(2);
});
test("does nothing", () => {
  d(5);
});
TS
printf 'def f(x):\n    if x < 0:\n        raise ValueError(x)\n    if x > 100:\n        return 0\n    return x + 1\n' > "$T/src/c.py"
AF end atom-10 >/dev/null 2>&1
AF test-quality atom-10 > "$S/tq1.out" 2>&1; TQ=$?
check "test-quality exits 1 on integrity problems" "[ $TQ -eq 1 ]" "$(cat "$S/tq1.out")"
check "python AST: a removed test is reported" "grep -q 'FAIL.*tests/test_c.py.*test_two removed' '$S/tq1.out'"
check "python AST: a skip marker added is reported" "grep -q 'FAIL.*tests/test_c.py.*test_three.*skip' '$S/tq1.out'"
check "python AST: a test with no assertion is reported" "grep -q 'FAIL.*tests/test_c.py.*test_four has no assertion' '$S/tq1.out'"
check "python AST: self.assert* and pytest.raises count as assertions" \
  "! grep -q 'test_method has no assertion' '$S/tq1.out' && ! grep -q 'test_one has no assertion' '$S/tq1.out'"
check "TS: a test with no expect is reported, one with expect is not" \
  "grep -q 'FAIL.*tests/d.test.ts.*does nothing.*no assertion' '$S/tq1.out' && ! grep -q 'adds.*no assertion' '$S/tq1.out'"
check "no coverage report → WARN, not FAIL" "grep -q 'WARN.*coverage' '$S/tq1.out'"
check "gate validate includes test quality" "! AF gate validate atom-10 > '$S/gv.out' 2>&1; grep -qi 'test quality' '$S/gv.out'" "$(cat "$S/gv.out")"
check "transition IMPLEMENTED → VALIDATED enforces the validate gate" \
  "! AF transition atom-10 VALIDATED >/dev/null 2>&1 && grep -q '^- Status: IMPLEMENTED' '$T/docs/atoms/phase-01/atom-10-x.md'"
# make the tests clean, then check coverage on changed lines
python3 - "$T" <<'PY'
import sys
t = sys.argv[1]
open(t + "/tests/test_c.py", "w").write("import pytest\nfrom src.c import f\n\ndef test_one():\n    assert f(1) == 2\n\ndef test_two():\n    assert f(2) == 3\n\ndef test_three():\n    with pytest.raises(ValueError):\n        f(-1)\n")
open(t + "/tests/d.test.ts", "w").write('import { d } from "../src/d";\nit("adds", () => {\n  expect(d(1)).toBe(2);\n});\n')
PY
cat > "$T/coverage.xml" <<'XML'
<?xml version="1.0" ?>
<coverage><sources><source>.</source></sources><packages><package><classes>
<class filename="src/c.py"><lines>
<line number="1" hits="1"/><line number="2" hits="1"/><line number="3" hits="1"/>
<line number="4" hits="0"/><line number="5" hits="0"/><line number="6" hits="1"/>
</lines></class></classes></package></packages></coverage>
XML
AF test-quality atom-10 > "$S/tq2.out" 2>&1; TQ=$?
check "coverage on changed lines below the floor fails (cobertura)" \
  "[ $TQ -eq 1 ] && grep -q 'FAIL.*changed-line coverage 0% .*src/c.py:4-5' '$S/tq2.out'" "$(cat "$S/tq2.out")"
sed -i '' 's/number="4" hits="0"/number="4" hits="3"/; s/number="5" hits="0"/number="5" hits="2"/' "$T/coverage.xml"
check "coverage at or above the floor passes" "AF test-quality atom-10 > '$S/tq3.out' 2>&1 && grep -q 'PASS.*changed-line coverage 100%' '$S/tq3.out'" "$(cat "$S/tq3.out")"
rm "$T/coverage.xml"; printf 'SF:src/c.py\nDA:4,0\nDA:5,1\nend_of_record\n' > "$T/lcov.info"
check "lcov reports are read too" "! AF test-quality atom-10 > '$S/tq4.out' 2>&1; grep -q 'changed-line coverage 50%' '$S/tq4.out'" "$(cat "$S/tq4.out")"
rm "$T/lcov.info"
setst "s['testQuality']={'requireCoverage': True}"
check "requireCoverage turns a missing report into FAIL" "! AF test-quality atom-10 > '$S/tq5.out' 2>&1 && grep -q 'FAIL.*coverage' '$S/tq5.out'"
setst "s['testQuality']={'mutationCommand': 'sh -c \"exit 3\"'}"
check "mutation command is not run for a low-risk unit" "AF test-quality atom-10 > '$S/tq6.out' 2>&1; ! grep -q 'mutation' '$S/tq6.out' || grep -q 'SKIP.*mutation' '$S/tq6.out'"
sed -i '' 's/^- Risk: low/- Risk: high/' "$T/docs/atoms/phase-01/atom-10-x.md"
check "mutation command runs for a Risk: high unit and its failure fails" \
  "! AF test-quality atom-10 > '$S/tq7.out' 2>&1; grep -q 'FAIL.*mutation.*exit 3' '$S/tq7.out'" "$(cat "$S/tq7.out")"
sed -i '' 's/^- Risk: high/- Risk: low/' "$T/docs/atoms/phase-01/atom-10-x.md"
setst "s['testQuality']={}"

echo "== P1-4 compliance guardrail pack (org-owned)"
check "framework ships an org compliance template with placeholders, all rows PROPOSED" \
  "grep -q 'atomforge:owner=compliance' '$FW/templates/compliance-guardrails-template.md' && grep -q '{{APPROVED_SECRETS_MANAGER}}' '$FW/templates/compliance-guardrails-template.md' && ! grep -E '^\| G-' '$FW/templates/compliance-guardrails-template.md' | grep -vq 'PROPOSED |$'"
PACK="$S/org-pack.md"; sed 's/{{APPROVED_SECRETS_MANAGER}}/the org vault (placeholder)/' "$FW/templates/compliance-guardrails-template.md" > "$PACK"
T6="$S/t6"; mkdir -p "$T6"; (cd "$T6" && git init -q)
bash "$FW/bootstrap.sh" "$T6" --skills git --harness claude --guardrail-pack "$PACK" >/dev/null 2>&1
check "--guardrail-pack installs it as docs/guardrails/org-compliance.md" "cmp -s '$PACK' '$T6/docs/guardrails/org-compliance.md'"
printf '\nlocal note\n' >> "$T6/docs/guardrails/org-compliance.md"; cp "$T6/docs/guardrails/org-compliance.md" "$S/org.keep"
bash "$FW/bootstrap.sh" "$T6" --skills git --harness claude --guardrail-pack "$PACK" > "$S/b6.log" 2>&1
check "re-running setup never overwrites an existing org pack (warns instead)" \
  "cmp -s '$S/org.keep' '$T6/docs/guardrails/org-compliance.md' && grep -qi 'org-compliance.md.*differs' '$S/b6.log'" "$(tail -3 "$S/b6.log")"
OG="$T6/docs/guardrails/org-compliance.md"
G6() { python3 - "$T6" "$1" "$2" "$3" <<'PY' | (cd "$T6" && CLAUDE_PROJECT_DIR="$T6" CLAUDECODE=1 python3 .atomforge/scripts/af_gate.py) >/dev/null 2>&1; echo $?
import json, sys
t, f, o, n = sys.argv[1:5]
print(json.dumps({"tool_name": "Edit", "cwd": t, "tool_input": {"file_path": f, "old_string": o, "new_string": n}}))
PY
}
check "hook: the agent may not edit a compliance-owned guardrail file, even to add a PROPOSED row" \
  "[ \$(G6 '$OG' 'local note' 'local note\n| G-ORG.99 | x | MUST | agent | PROPOSED |') -eq 2 ]"
check "hook: the agent may not create a file claiming compliance ownership" \
  "printf '%s' '{\"tool_name\":\"Write\",\"cwd\":\"$T6\",\"tool_input\":{\"file_path\":\"$T6/docs/guardrails/fake.md\",\"content\":\"<!-- atomforge:owner=compliance -->\\n\"}}' | (cd '$T6' && CLAUDE_PROJECT_DIR='$T6' CLAUDECODE=1 python3 .atomforge/scripts/af_gate.py) >/dev/null 2>&1; [ \$? -eq 2 ]"
check "hook: ordinary guardrail files still accept PROPOSED rows" \
  "printf '# G\n\n| ID | Statement | Severity | Source | Status |\n|---|---|---|---|---|\n' > '$T6/docs/guardrails/auth.md' && [ \$(G6 '$T6/docs/guardrails/auth.md' '|---|---|---|---|---|' '|---|---|---|---|---|\n| G-01.1 | x | MUST | agent | PROPOSED |') -eq 0 ]"
GID=$(grep -E '^\| G-ORG' "$OG" | grep -i 'least privilege\|permissions' | head -1 | cut -d'|' -f2 | tr -d ' ')
T_SAVE="$T"; T="$T6"
PTY_AF "$GID" approve-guardrail "$GID"
check "every row of a compliance-owned file needs --compliance-signoff" \
  "grep -E \"^\| $GID \" '$OG' | grep -q 'PROPOSED' && tr -d '\r' < '$S/pty.out' | grep -q 'compliance-signoff'" "$(tr -d '\r' < "$S/pty.out" | tail -2)"
PTY_AF "$GID" approve-guardrail "$GID" --compliance-signoff "COMP-123 (synthetic)"
check "with sign-off it becomes ACTIVE and the sign-off is audited" \
  "grep -E \"^\| $GID \" '$OG' | grep -q 'ACTIVE' && grep '\"approve-guardrail\"' '$T6/.atomforge/audit.jsonl' | grep -q 'COMP-123'" "$(tr -d '\r' < "$S/pty.out" | tail -2)"
T="$T_SAVE"
check "CODEOWNERS example assigns the org pack and review files" \
  "grep -q 'org-compliance.md' '$FW/scripts/ci/CODEOWNERS.example' && grep -q 'docs/atoms/reviews/' '$FW/scripts/ci/CODEOWNERS.example'"

echo "== P1-10 integration and merge"
check "open-pr command is installed" "[ -f '$T/.atomforge/commands/open-pr.md' ] && [ -f '$T/.claude/commands/open-pr.md' ]"
AF pr-body atom-07 --base "$(git -C "$T" rev-list --max-parents=0 HEAD)" > "$S/pr.md" 2>&1
check "pr-body links the unit, its requirements and its review file" \
  "grep -q 'atom-07' '$S/pr.md' && grep -q 'FR-2' '$S/pr.md' && grep -q 'NFR-1' '$S/pr.md' && grep -q 'docs/atoms/reviews/atom-07-x.md' '$S/pr.md'" "$(head -30 "$S/pr.md")"
check "pr-body lists accepted risks with approver and expiry" \
  "grep -A12 -i '^## Accepted risks' '$S/pr.md' | grep -q 'F-1.*tester.*approver2'"
check "pr-body lists READY overrides" "grep -A6 -i '^## READY overrides' '$S/pr.md' | grep -q 'srs'"
check "pr-body lists approved dependencies (and license exceptions)" \
  "grep -A8 -i '^## Dependencies' '$S/pr.md' | grep -q 'gpl-thing@2.0.0.*exception'"
check "pr-body shows the gate result" "grep -qi '^## Gate' '$S/pr.md'"
check "pr-body flags an expired acceptance" "grep 'F-2' '$S/pr.md' | grep -q 'EXPIRED'"
BR=$(git -C "$T" branch --show-current)
seed atom-11 READY "src/m.ts" low
(cd "$T" && G checkout -qb feat/m && printf 'export const m = 1;\n' > src/m.ts && G add src/m.ts && G commit -qm "feat(m): add m [atom-11]" && G checkout -q "$BR")
setst "s['atoms']['atom-11-x']['status']='COMMITTED'"; sed -i '' 's/^- Status: READY/- Status: COMMITTED/' "$T/docs/atoms/phase-01/atom-11-x.md"
check "agent transition COMMITTED → MERGED is refused" "! AF transition atom-11 MERGED >/dev/null 2>&1"
check "mark-merged refuses inside Claude Code" "! (cd '$T' && CLAUDECODE=1 python3 .atomforge/scripts/af.py mark-merged atom-11 --branch '$BR') >/dev/null 2>&1"
check "hook: mark-merged is not for the agent" \
  "printf '%s' '{\"tool_name\":\"Bash\",\"cwd\":\"$T\",\"tool_input\":{\"command\":\"python3 .atomforge/scripts/af.py mark-merged --all\"}}' | (cd '$T' && CLAUDE_PROJECT_DIR='$T' python3 .atomforge/scripts/af_gate.py) >/dev/null 2>&1; [ \$? -eq 2 ]"
check "mark-merged (CI) leaves a unit whose commit is not on the branch" \
  "(cd '$T' && env -u CLAUDECODE -u CLAUDE_CODE_CHILD_SESSION CI=true python3 .atomforge/scripts/af.py mark-merged --all --branch '$BR') >/dev/null 2>&1; grep -q '^- Status: COMMITTED' '$T/docs/atoms/phase-01/atom-11-x.md'"
(cd "$T" && G merge -q --no-ff feat/m -m "merge feat/m")
check "mark-merged (CI) sets MERGED once the commit is on the branch, and records it" \
  "(cd '$T' && env -u CLAUDECODE -u CLAUDE_CODE_CHILD_SESSION CI=true python3 .atomforge/scripts/af.py mark-merged --all --branch '$BR') > '$S/mm.out' 2>&1 && grep -q '^- Status: MERGED' '$T/docs/atoms/phase-01/atom-11-x.md' && grep '\"via\":\"mark-merged\"' '$T/.atomforge/transitions.jsonl' | grep -q atom-11" "$(cat "$S/mm.out")"
check "a MERGED atom passes schema validation" "AF doctor --json | jq_ 'len([x for x in d if x[\"check\"]==\"schema\"])' | grep -qx 0"
check "CI ships a merged-status workflow template" "grep -q 'mark-merged' '$T/.atomforge/ci/atomforge-merged.yml'"

echo
echo "p1_core: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]

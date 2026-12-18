#!/usr/bin/env bash
# Runs inside the powershell container. /fw = framework (read-only).
set -u
command -v python3 >/dev/null || (apt-get update -qq >/dev/null 2>&1 && apt-get install -y -qq python3 git >/dev/null 2>&1)
command -v git >/dev/null || (apt-get update -qq >/dev/null 2>&1 && apt-get install -y -qq git >/dev/null 2>&1)
cp -R /fw /work-fw; FW=/work-fw
P=0; F=0; ok(){ P=$((P+1)); echo "  ok   $1"; }; bad(){ F=$((F+1)); echo "  FAIL $1"; [ -n "${2:-}" ] && echo "       $2"; }
run(){ pwsh -NoProfile -NonInteractive -File "$FW/bootstrap.ps1" "$@" >/tmp/out.txt 2>&1; echo $?; }

mkdir -p /t1 && (cd /t1 && git init -q)
RC=$(run /t1 -Skills git -Harness claude)
[ "$RC" = 0 ] && ok "fresh install exit 0" || bad "fresh install exit 0" "$RC $(tail -5 /tmp/out.txt)"
head -c3 /t1/.atomforge/state.json | od -An -tx1 | grep -q 'ef bb bf' && bad "state.json has no BOM" || ok "state.json has no BOM"
python3 -c "import json;json.load(open('/t1/.atomforge/state.json'));json.load(open('/t1/.atomforge/manifest.json'))" && ok "state/manifest parse with plain json.load" || bad "state/manifest parse"
grep -q 'af_gate.py' /t1/.claude/settings.json 2>/dev/null && ok "gate hook merged" || bad "gate hook merged" "$(cat /tmp/out.txt | tail -5)"
grep -qF '.atomforge/active.json' /t1/.gitignore && ok ".gitignore block" || bad ".gitignore block"
[ -f /t1/.atomforge/ci/atomforge-verify.yml ] && [ -f /t1/.atomforge/scripts/af_gate.py ] && ok "CI + gate scripts shipped" || bad "CI + gate scripts shipped"
[ -f /t1/.atomforge/scripts/af_review.py ] && [ -f /t1/.claude/agents/atom-reviewer.md ] && grep -qF '.atomforge/review-base/' /t1/.gitignore \
  && ok "review agent + script shipped, snapshot ignored" || bad "review agent + script shipped, snapshot ignored"
grep -q 'transitions.jsonl merge=union' /t1/.gitattributes 2>/dev/null && [ -f /t1/.atomforge/scripts/af_recover.py ] \
  && ok ".gitattributes union block + recovery script shipped" || bad ".gitattributes union block + recovery script shipped"
RC=$(run /t1 -Skills git -Harness claude)
[ "$RC" = 0 ] && [ "$(grep -c 'ATOMFORGE:BEGIN' /t1/.gitignore)" = 1 ] && ok "re-run idempotent (.gitignore block once)" || bad "re-run idempotent" "$RC $(cat /t1/.gitignore)"
[ "$(grep -c 'ATOMFORGE:BEGIN' /t1/CLAUDE.md)" = 1 ] && ok "CLAUDE.md managed block once after re-run" || bad "CLAUDE.md block once"
grep -qx '.atomforge/metrics/evidence/' /t1/.gitignore && [ -f /t1/.atomforge/scripts/af_hitl.py ] \
  && ok "evidence ignored by default + HITL script shipped" || bad "evidence ignored by default + HITL script shipped"
mkdir -p /t5 && (cd /t5 && git init -q)
RC=$(run /t5 -Skills git -Harness claude -CommitEvidence)
RC2=$(run /t5 -Skills git -Harness claude)
[ "$RC" = 0 ] && [ "$RC2" = 0 ] && ! grep -qx '.atomforge/metrics/evidence/' /t5/.gitignore \
  && python3 -c "import json,sys;sys.exit(0 if json.load(open('/t5/.atomforge/state.json'))['retention']['commitEvidence'] is True else 1)" \
  && ok "-CommitEvidence opts in and survives a re-run" || bad "-CommitEvidence" "$RC $RC2 $(tail -3 /tmp/out.txt)"
python3 -c "import json,sys;f=json.load(open('/t1/.atomforge/manifest.json'))['files'];sys.exit(0 if len(f.get('.atomforge/scripts/af_gate.py',''))==64 else 1)" \
  && ok "manifest has per-file hashes" || bad "manifest has per-file hashes" "$(head -c 300 /t1/.atomforge/manifest.json)"
[ -f /t1/.atomforge/skills/owasp.md ] && [ -f /t1/.atomforge/skills/secrets.md ] && [ -f /t1/.atomforge/skills/dependencies.md ] \
  && [ -f /t1/.atomforge/scripts/af_security.py ] && ok "security skills + scanner script installed by default" || bad "security skills installed by default"
cp -R "$FW" /rel && bash /rel/scripts/release/make-sums.sh >/dev/null 2>&1
mkdir -p /t8
pwsh -NoProfile -NonInteractive -File /rel/bootstrap.ps1 /t8 -Skills git >/tmp/out6.txt 2>&1; RC=$?
[ "$RC" = 0 ] && grep -qi 'checksums verified' /tmp/out6.txt && ok "ps1 verifies SHA256SUMS" || bad "ps1 verifies SHA256SUMS" "$RC $(tail -3 /tmp/out6.txt)"
printf '\n# tampered\n' >> /rel/commands/implement.md; mkdir -p /t7
pwsh -NoProfile -NonInteractive -File /rel/bootstrap.ps1 /t7 -Skills git >/tmp/out7.txt 2>&1; RC=$?
[ "$RC" = 5 ] && [ ! -d /t7/.atomforge ] && ok "ps1 refuses a tampered copy (exit 5)" || bad "ps1 refuses a tampered copy" "$RC $(tail -3 /tmp/out7.txt)"

mkdir -p /t2 && printf '# My notes\n<!-- ATOMFORGE:BEGIN old\nold block\n## Team runbook\nDo not lose this.\n' > /t2/CLAUDE.md && cp /t2/CLAUDE.md /t2.orig
RC=$(run /t2 -Skills git)
[ "$RC" = 4 ] && cmp -s /t2/CLAUDE.md /t2.orig && ok "R2 BEGIN without END -> exit 4, file unchanged" || bad "R2" "$RC $(tail -3 /tmp/out.txt)"

mkdir -p '/R&D$1-app'
RC=$(run '/R&D$1-app' -Skills git)
grep -qF '# CLAUDE.md — R&D$1-app' '/R&D$1-app/CLAUDE.md' && ok "R3 special chars render literally" || bad "R3" "$RC $(grep -m1 '^# CLAUDE' '/R&D$1-app/CLAUDE.md')"

RC=$(run "$FW/templates/inner" -Skills git)
[ "$RC" = 1 ] && [ ! -d "$FW/templates/inner" ] && ok "target inside framework rejected before mkdir" || bad "inside framework" "$RC"
RC=$(run /t5 -Skills '../x')
[ "$RC" = 1 ] && ok "bad skill name rejected" || bad "bad skill name" "$RC"

# upgrade path: existing CLAUDE.md with a valid block + user content after it
mkdir -p /t6 && printf 'top\n<!-- ATOMFORGE:BEGIN x -->\nold\n<!-- ATOMFORGE:END -->\nuser tail $1 \\ keep\n' > /t6/CLAUDE.md
RC=$(run /t6 -Skills git)
grep -qF 'user tail $1 \ keep' /t6/CLAUDE.md && grep -q '^top' /t6/CLAUDE.md && ! grep -q '^old$' /t6/CLAUDE.md && ok "managed block replaced, user content kept" || bad "block replace" "$RC $(cat /t6/CLAUDE.md | head -3)"
mkdir -p /t7 && (cd /t7 && git init -q && git -c user.email=a@example.invalid -c user.name=a commit -q --allow-empty -m i)
RC=$(run /t7 -Skills git -Harness claude -Metrics)
grep -q 'af-toolcall-hook.sh' /t7/.claude/settings.json 2>/dev/null && grep -q 'af_gate.py' /t7/.claude/settings.json && \
  python3 -c "import json,sys;s=json.load(open('/t7/.atomforge/state.json'));sys.exit(0 if s['metrics']['enabled'] else 1)" && \
  ok "-Metrics: metrics on, both hooks merged" || bad "-Metrics" "$RC $(tail -4 /tmp/out.txt)"
# ---- sh/ps1 parity (P1-6): same flags, same tree (dates and backups normalized)
mkdir -p /pa/app /pb/app && (cd /pa/app && git init -q) && (cd /pb/app && git init -q)
bash "$FW/bootstrap.sh" /pa/app --skills git,typescript --harness claude >/tmp/pa.txt 2>&1
pwsh -NoProfile -NonInteractive -File "$FW/bootstrap.ps1" /pb/app -Skills git,typescript -Harness claude >/tmp/pb.txt 2>&1
DIFF=$(python3 - <<'PY'
import hashlib, json, os
def tree(root):
    out = {}
    for d, dirs, files in os.walk(root):
        dirs[:] = [x for x in dirs if x != ".git"]
        for f in files:
            if ".bak." in f:
                continue
            p = os.path.join(d, f); rel = os.path.relpath(p, root)
            data = open(p, "rb").read()
            if f in ("state.json", "manifest.json"):
                j = json.loads(data.decode("utf-8-sig"))
                for k in ("setupDate", "installedAt"):
                    j.pop(k, None)
                data = json.dumps(j, sort_keys=True).encode()
            elif f.endswith((".json",)):
                data = json.dumps(json.loads(data.decode("utf-8-sig")), sort_keys=True).encode()
            else:
                data = data.replace(b"\r\n", b"\n")
            out[rel] = hashlib.sha256(data).hexdigest()
    return out
a, b = tree("/pa/app"), tree("/pb/app")
for k in sorted(set(a) | set(b)):
    if a.get(k) != b.get(k):
        print(k, "only-sh" if k not in b else "only-ps1" if k not in a else "differs")
PY
)
[ -z "$DIFF" ] && ok "sh/ps1 parity: same tree from both bootstraps" || bad "sh/ps1 parity" "$(echo "$DIFF" | head -8)"

echo "passed: $P failed: $F"; [ "$F" -eq 0 ]

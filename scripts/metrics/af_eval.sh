#!/usr/bin/env bash
# af_eval.sh — run the golden set against the current AtomForge prompts/model.
# Usage: af_eval.sh <implementer|reviewer|all> [--runs 3] [--golden evals/golden]
#
# Each task runs in a throwaway git worktree; the project working tree is never touched.
# Golden task layout (see .atomforge/commands/eval.md):
#   task-NN-*/task.md  start.sha  atomforge/ (state.json + docs with the atom READY)
#   hidden_tests/  seeded_bugs/*.patch  reference.patch  criteria.yaml  test_cmd
# Seeded patch header line:  # af-seeded: file=src/x.ts lines=40-44 severity=HIGH
#
# Isolation:
#   * The agent gets the FULL shipped prompt set (CLAUDE.md, master-instructions, commands,
#     blueprints, skills, agents, gate hook settings) copied from this project, then the
#     task's .atomforge/ overlay.
#   * Tools: Read/Edit/Write/Grep/Glob, `git diff`/`git status`, the task's EXACT test
#     command, and the AtomForge gate scripts. No web tools. acceptEdits only auto-accepts
#     edits inside the worktree (the agent's working directory).
#   * Stronger isolation (recommended): set AF_EVAL_SANDBOX to an executable you provide that
#     runs "$@" inside a no-network, non-root container with the worktree ($1) bind-mounted:
#       AF_EVAL_SANDBOX=./evals/sandbox.sh af_eval.sh all
#   * Worktrees and temp dirs are removed on exit, including on Ctrl-C.
#
# NOT validated end-to-end with a live headless agent — dry-run on one task first, and check
# `claude --help` for current flags before relying on the permission settings below.
set -euo pipefail
shopt -s nullglob   # empty task-*/ or seeded_bugs/ → skip instead of iterating a literal glob
WHICH="${1:-all}"; shift || true
RUNS=3; GOLDEN="evals/golden"
while [[ $# -gt 0 ]]; do
  case "$1" in --runs) RUNS="$2"; shift 2;; --golden) GOLDEN="$2"; shift 2;; *) shift;; esac
done
ROOT="$(git rev-parse --show-toplevel)"
# --golden may be absolute (recommended: keep the golden set outside the agent's reach).
[[ "$GOLDEN" = /* ]] || GOLDEN="$ROOT/$GOLDEN"
[[ -d "$GOLDEN" ]] || { echo "golden set not found: $GOLDEN" >&2; exit 1; }
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
OUT="$ROOT/evals/results/$STAMP"; mkdir -p "$OUT"; : > "$OUT/results.jsonl"
MODEL="${AF_EVAL_MODEL:-claude-opus-5-5}"

# ---------- cleanup: every worktree/temp dir created below is removed on any exit
TMPDIRS=()
cleanup() {
  local d
  for d in "${TMPDIRS[@]+"${TMPDIRS[@]}"}"; do
    git -C "$ROOT" worktree remove --force "$d/wt" >/dev/null 2>&1 || true
    rm -rf "$d"
  done
  git -C "$ROOT" worktree prune >/dev/null 2>&1 || true
}
trap cleanup EXIT INT TERM

new_worktree() {  # $1 = start sha → sets WT (not via $(...): a subshell would lose TMPDIRS)
  local d; d="$(mktemp -d)"; TMPDIRS+=("$d")
  git -C "$ROOT" worktree add -q --detach "$d/wt" "$1"
  WT="$d/wt"
}

overlay() {  # $1 = worktree, $2 = task dir: full shipped prompt set, then the task overlay
  local wt="$1" task="$2" p
  mkdir -p "$wt/.atomforge" "$wt/.claude"
  for p in master-instructions.md manifest.json commands blueprints skills scripts ci; do
    [[ -e "$ROOT/.atomforge/$p" ]] && cp -R "$ROOT/.atomforge/$p" "$wt/.atomforge/"
  done
  for p in agents commands settings.json; do
    [[ -e "$ROOT/.claude/$p" ]] && cp -R "$ROOT/.claude/$p" "$wt/.claude/"
  done
  [[ -f "$ROOT/CLAUDE.md" ]] && cp "$ROOT/CLAUDE.md" "$wt/CLAUDE.md"
  cp -R "$task/atomforge/." "$wt/.atomforge/"
  rm -f "$wt/.atomforge/active.json"
}

agent_flags() {  # $1 = worktree → least-privilege flags for this task
  local runner
  runner="$(python3 -c 'import json,sys;print(json.load(open(sys.argv[1],encoding="utf-8-sig")).get("testRunner") or "")' \
    "$1/.atomforge/state.json")"
  [[ -n "$runner" ]] || { echo "task state.json has no testRunner: $1" >&2; return 1; }
  # Exact test command, no wildcard (a wildcard on the wrapper would let the agent run any
  # command through it), plus the gate scripts with unit-id arguments.
  local allowed="Read,Edit,Write,Grep,Glob,Bash(git diff *),Bash(git status *),Bash($runner)"
  allowed+=",Bash(python3 .atomforge/scripts/af.py begin *),Bash(python3 .atomforge/scripts/af.py end *)"
  allowed+=",Bash(python3 .atomforge/scripts/af.py abort *),Bash(python3 .atomforge/scripts/af.py risk *)"
  allowed+=",Bash(python3 .atomforge/scripts/af.py check-high),Bash(.atomforge/scripts/af-event.sh *)"
  allowed+=",Bash(.atomforge/scripts/af-snapshot.sh *)"
  allowed+=",Bash(python3 .atomforge/scripts/af.py review-session *),Bash(python3 .atomforge/scripts/af.py check-reviewed *)"
  printf '%s\n' --output-format json --model "$MODEL" --permission-mode acceptEdits \
    --allowedTools "$allowed" --disallowedTools "WebFetch,WebSearch"
}

run_agent() {  # $1 = worktree, $2 = prompt, $3 = json out file (stderr → $3.err)
  local flags=() f
  while IFS= read -r f; do flags+=("$f"); done < <(agent_flags "$1")
  if [[ -n "${AF_EVAL_SANDBOX:-}" ]]; then
    (cd "$1" && "$AF_EVAL_SANDBOX" "$1" claude -p "$2" "${flags[@]}" > "$3" 2> "$3.err") || true
  else
    (cd "$1" && claude -p "$2" "${flags[@]}" > "$3" 2> "$3.err") || true
  fi
}

usage_of() {  # $1 = claude -p JSON → {"cost_usd","turns","models","is_error"} (nulls if absent)
  python3 - "$1" <<'PY'
import json, sys
try:
    r = json.load(open(sys.argv[1]))
except (OSError, ValueError):
    r = {}
mu = r.get("modelUsage") or r.get("model_usage") or {}
print(json.dumps({"cost_usd": r.get("total_cost_usd"), "turns": r.get("num_turns"),
                  "models": sorted(mu) if isinstance(mu, dict) else None,
                  "is_error": r.get("is_error")}))
PY
}

for TASK in "$GOLDEN"/task-*/; do
  NAME="$(basename "$TASK")"; START="$(cat "$TASK/start.sha")"; TEST_CMD="$(cat "$TASK/test_cmd")"
  for ((i = 1; i <= RUNS; i++)); do
    # ---------- implementer ----------
    if [[ "$WHICH" == implementer || "$WHICH" == all ]]; then
      new_worktree "$START"; overlay "$WT" "$TASK"
      T0=$(date +%s)
      run_agent "$WT" "EVAL MODE. implement atom-01. Then review atom-01; treat every HIGH and \
MEDIUM finding as user-APPROVED and run the implement fix-cycle; repeat review/fix at most 3 \
times; then validate atom-01. Do not ask questions; do not commit." "$OUT/$NAME-impl-$i.json"
      T1=$(date +%s)
      # Hidden tests are copied in only AFTER the agent finished.
      cp -R "$TASK/hidden_tests/." "$WT/"
      if (cd "$WT" && eval "$TEST_CMD" > "$OUT/$NAME-hidden-$i.log" 2>&1); then HID=1; else HID=0; fi
      (cd "$WT" && python3 .atomforge/scripts/af_verify.py > "$OUT/$NAME-verify-$i.log" 2>&1) || true
      VFAIL=$(python3 -c "import json;print(sum(r['status']=='FAIL' for r in json.load(open('$WT/.atomforge/metrics/verify.json'))))" 2>/dev/null || echo -1)
      # grep -c prints "0" AND exits 1 on no match — don't append a second "0".
      RUNS_N=$(grep -c '"cmd": *"implement"' "$WT/.atomforge/metrics/events.jsonl" 2>/dev/null) || RUNS_N=${RUNS_N:-0}
      USAGE="$(usage_of "$OUT/$NAME-impl-$i.json")"
      printf '{"task":"%s","run":%d,"kind":"implementer","hidden_pass":%d,"verify_fail":%s,"implement_runs":%s,"seconds":%d,"usage":%s}\n' \
        "$NAME" "$i" "$HID" "$VFAIL" "$RUNS_N" "$((T1 - T0))" "$USAGE" >> "$OUT/results.jsonl"
    fi
    # ---------- reviewer (one run per seeded bug + one clean false-positive probe) ----------
    if [[ "$WHICH" == reviewer || "$WHICH" == all ]]; then
      for PATCH in "$TASK"/seeded_bugs/*.patch CLEAN; do
        new_worktree "$START"; overlay "$WT" "$TASK"
        (cd "$WT" && git apply "$TASK/reference.patch")
        [[ "$PATCH" != CLEAN ]] && (cd "$WT" && git apply "$PATCH")
        # Measures the real reviewer: the same fresh-session path `review` uses
        # (af.py review-session). The task's state.json must have atom-01 IMPLEMENTED.
        JSON="$OUT/$NAME-review-$(basename "$PATCH" .patch)-$i.json"
        if (cd "$WT" && ${AF_EVAL_SANDBOX:+"$AF_EVAL_SANDBOX" "$WT"} python3 .atomforge/scripts/af.py \
              review-session atom-01 --from "$START" --model "$MODEL" --usage-out "$JSON" \
              > "$JSON.log" 2>&1); then
          USAGE="$(python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));print(json.dumps({"cost_usd":d.get("cost_usd"),"turns":d.get("turns"),"models":d.get("models"),"is_error":d.get("is_error")}))' "$JSON")"
        else
          USAGE='{"cost_usd":null,"turns":null,"models":null,"is_error":true}'
        fi
        python3 - "$WT" "$PATCH" "$NAME" "$i" "$USAGE" >> "$OUT/results.jsonl" <<'PY'
import glob, json, re, sys
wt, patch, name, run, usage = sys.argv[1:6]
usage = json.loads(usage)
rows = []
for f in glob.glob(f"{wt}/docs/atoms/reviews/*.md"):
    for line in open(f):
        m = re.match(r"\|\s*(F-[\d.]+)\s*\|\s*(HIGH|MEDIUM|LOW)\s*\|(.*?)\|", line)
        if m:
            loc = re.search(r"`?([\w./-]+):(\d+)", m.group(3))
            rows.append({"id": m.group(1), "sev": m.group(2),
                         "file": loc.group(1) if loc else None, "line": int(loc.group(2)) if loc else None})
rank = {"LOW": 1, "MEDIUM": 2, "HIGH": 3}
if patch == "CLEAN":
    print(json.dumps({"task": name, "run": int(run), "kind": "reviewer-clean", "findings": len(rows),
                      "usage": usage}))
else:
    hdr = re.search(r"af-seeded: file=(\S+) lines=(\d+)-(\d+) severity=(\w+)", open(patch).read())
    f, lo, hi, sev = hdr.group(1), int(hdr.group(2)), int(hdr.group(3)), hdr.group(4)
    caught = any(r["file"] and r["file"].endswith(f) and r["line"] is not None
                 and lo - 3 <= r["line"] <= hi + 3 and rank[r["sev"]] >= rank[sev] for r in rows)
    print(json.dumps({"task": name, "run": int(run), "kind": "reviewer-seeded",
                      "bug": patch.rsplit("/", 1)[-1], "caught": caught, "findings": len(rows),
                      "usage": usage}))
PY
      done
    fi
  done
done

# ---------- summary ----------
python3 - "$OUT/results.jsonl" "$MODEL" > "$OUT/summary.json" <<'PY'
import json, sys
from collections import defaultdict
rows = [json.loads(l) for l in open(sys.argv[1])]
impl = [r for r in rows if r["kind"] == "implementer"]
seed = [r for r in rows if r["kind"] == "reviewer-seeded"]
clean = [r for r in rows if r["kind"] == "reviewer-clean"]
by_task = defaultdict(list)
for r in impl:
    by_task[r["task"]].append(r["hidden_pass"])
def pct(n, d): return round(100 * n / d, 1) if d else None
costs = [r["usage"]["cost_usd"] for r in rows if (r.get("usage") or {}).get("cost_usd") is not None]
models = sorted({m for r in rows for m in ((r.get("usage") or {}).get("models") or [])})
print(json.dumps({
  "model_requested": sys.argv[2],
  "models_used": models or None,
  "task_success_pass@1_%": pct(sum(r["hidden_pass"] for r in impl if r["run"] == 1),
                               sum(r["run"] == 1 for r in impl)),
  "task_success_pass^k_%": pct(sum(all(v) for v in by_task.values()), len(by_task)),
  "verify_clean_%": pct(sum(r["verify_fail"] == 0 for r in impl), len(impl)),
  "avg_implement_runs": round(sum(r["implement_runs"] for r in impl) / len(impl), 2) if impl else None,
  "reviewer_seeded_recall_%": pct(sum(r["caught"] for r in seed), len(seed)),
  "reviewer_findings_on_clean_avg": round(sum(r["findings"] for r in clean) / len(clean), 2) if clean else None,
  "total_cost_usd": round(sum(costs), 4) if costs else None,
  "avg_cost_usd_per_run": round(sum(costs) / len(costs), 4) if costs else None,
  "n_impl_runs": len(impl), "n_seeded_runs": len(seed),
}, indent=2))
PY
echo "→ $OUT/summary.json"; cat "$OUT/summary.json"

#!/usr/bin/env bash
# AtomForge bootstrap — scripted setup for a target project (canonical spec: BOOTSTRAP.md).
# AtomForge by Suraj Thapaliya <SurajThapaliya@gmail.com> — proprietary, all rights reserved.
# Use or setup only with the author's written permission (see LICENSE).
# Zero dependencies beyond bash + coreutils. Idempotent: safe to re-run for upgrades.
#
# Usage:
#   bootstrap.sh [TARGET_DIR] [--skills git,react,mysql] [--harness claude] [--list-skills]
#                [--metrics | --no-metrics] [--commit-evidence] [--guardrail-pack FILE]
#                [--dry-run] [--force] [--help]
#   --metrics     opt into agent metrics (needs python3 + git in the target); re-runs keep
#                 it on and refresh the scripts. --no-metrics turns it off (data kept).
#   --commit-evidence  commit .atomforge/metrics/evidence/ (default: git-ignored; kept in
#                 state.json retention.commitEvidence so re-runs keep it)
#
# Exit codes: 0 ok · 1 bad args · 2 framework files missing · 3 target not writable
#             4 CLAUDE.md has broken ATOMFORGE markers (nothing changed; fix by hand)
#             5 framework files do not match SHA256SUMS (nothing installed)
# Works on bash 3.2 (stock macOS) and later.
set -euo pipefail

# ---------------------------------------------------------------- resolve self
FRAMEWORK_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VERSION="$(cat "$FRAMEWORK_ROOT/VERSION" 2>/dev/null || echo "1.0.0")"
DATE="$(date +%Y-%m-%d)"
TS="$(date +%Y%m%d%H%M%S)"

log()  { printf '  \033[36m[atomforge]\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m[atomforge]\033[0m %s\n' "$*" >&2; }
die()  { printf '  \033[31m[atomforge]\033[0m ERROR: %s\n' "$1" >&2; exit "${2:-1}"; }

usage() { sed -n '2,11p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; }

# ---------------------------------------------------------------- parse args
TARGET=""
SKILLS_ARG=""
HARNESS=""
DRY_RUN=0
FORCE=0
METRICS=""   # "" = keep current state · on · off
COMMIT_EVIDENCE=0
GUARDRAIL_PACK=""

while [ $# -gt 0 ]; do
  case "$1" in
    --target)      TARGET="${2:?--target needs a value}"; shift 2 ;;
    --skills)      SKILLS_ARG="${2:?--skills needs a value}"; shift 2 ;;
    --harness)     HARNESS="${2:?--harness needs a value}"; shift 2 ;;
    --list-skills) find "$FRAMEWORK_ROOT/skills" -name '*.md' | sort | \
                     awk -F/ '{cat=$(NF-1); sub(/\.md$/,"",$NF); printf "  %-10s %s\n", cat, $NF}'
                   exit 0 ;;
    --metrics)     METRICS=on; shift ;;
    --no-metrics)  METRICS=off; shift ;;
    --commit-evidence) COMMIT_EVIDENCE=1; shift ;;
    --guardrail-pack) GUARDRAIL_PACK="${2:?--guardrail-pack needs a file}"; shift 2 ;;
    --dry-run)     DRY_RUN=1; shift ;;
    --force)       FORCE=1; shift ;;
    -h|--help)     usage; exit 0 ;;
    -*)            die "unknown flag: $1 (see --help)" 1 ;;
    *)             [ -z "$TARGET" ] && TARGET="$1" || die "unexpected argument: $1" 1; shift ;;
  esac
done

TARGET="${TARGET:-$(pwd)}"
inside() { case "$1/" in "$2/"*) return 0 ;; esac; return 1; }   # $1 is $2 or below it
case "$TARGET" in /*) ABS_TARGET="$TARGET" ;; *) ABS_TARGET="$(pwd)/$TARGET" ;; esac
# Checked before mkdir so a bad target never creates directories inside the framework.
inside "$ABS_TARGET" "$FRAMEWORK_ROOT" && \
  die "target may not be the framework directory or a folder inside it: $ABS_TARGET" 1
# ---------------------------------------------------------------- release checksums (P1-7)
# A release ships SHA256SUMS (scripts/release/make-sums.sh). Before anything is created:
# every listed file must match, and every shipped file must be listed (an added command or
# script is refused, not installed). A development checkout has no SHA256SUMS: say so.
if [ -f "$FRAMEWORK_ROOT/SHA256SUMS" ]; then
  if command -v sha256sum >/dev/null 2>&1; then SUMCHK="sha256sum -c --quiet"; else SUMCHK="shasum -a 256 -c --quiet"; fi
  if ! BAD="$(cd "$FRAMEWORK_ROOT" && $SUMCHK SHA256SUMS 2>&1)"; then
    die "framework files do not match SHA256SUMS (modified or corrupted copy); nothing installed:
$BAD" 5
  fi
  EXTRA="$(cd "$FRAMEWORK_ROOT" && find agents commands core scripts skills templates -type f \
    ! -name '*.pyc' ! -path '*/__pycache__/*' ! -name '.DS_Store' ! -name '*.bak.*' | LC_ALL=C sort |
    while IFS= read -r f; do grep -qF "  $f" SHA256SUMS || grep -qF " *$f" SHA256SUMS || echo "$f"; done)"
  [ -n "$EXTRA" ] && die "framework files not listed in SHA256SUMS (added to this copy); nothing installed:
$EXTRA" 5
  log "checksums verified ($(wc -l < "$FRAMEWORK_ROOT/SHA256SUMS" | tr -d ' ') files)"
else
  warn "no SHA256SUMS: development checkout, framework files not verified"
fi
mkdir -p "$TARGET" 2>/dev/null || die "cannot create target: $TARGET" 3
TARGET="$(cd "$TARGET" && pwd -P)"
FRAMEWORK_REAL="$(cd "$FRAMEWORK_ROOT" && pwd -P)"
inside "$TARGET" "$FRAMEWORK_REAL" && \
  die "target may not be the framework directory or a folder inside it: $TARGET" 1
inside "$FRAMEWORK_REAL" "$TARGET" && \
  warn "the framework folder is inside the target — its files are visible to the target's git; keep it outside the project or git-ignore it"
[ -w "$TARGET" ] || die "target not writable: $TARGET" 3

# ---------------------------------------------------------------- CLAUDE.md pre-flight
# Validate the managed-block markers BEFORE changing anything. Exactly one BEGIN line followed
# later by exactly one END line, or none of either. Anything else aborts: rewriting would
# delete the user's content (a BEGIN with no END used to swallow the rest of the file).
BEGIN_MARK="<!-- ATOMFORGE:BEGIN"
END_MARK="<!-- ATOMFORGE:END -->"
CLAUDE_MD="$TARGET/CLAUDE.md"
if [ -f "$CLAUDE_MD" ]; then
  MARKS="$(awk -v b="$BEGIN_MARK" -v e="$END_MARK" '
    index($0, b) == 1 { nb++; if (!fb) fb = NR }
    index($0, e) == 1 { ne++; if (!fe) fe = NR }
    END { printf "%d %d %d %d", nb, ne, fb, fe }' "$CLAUDE_MD")"
  set -- $MARKS
  if ! { [ "$1" -eq 0 ] && [ "$2" -eq 0 ]; } && \
     ! { [ "$1" -eq 1 ] && [ "$2" -eq 1 ] && [ "$3" -lt "$4" ]; }; then
    die "CLAUDE.md has $1 BEGIN and $2 END AtomForge marker line(s) (need exactly one BEGIN before one END, or none). Nothing was changed — fix the markers by hand, then re-run." 4
  fi
fi

# ---------------------------------------------------------------- verify framework
BLUEPRINTS="srs adr plan atom review design-guide prd db-schema guardrails finding"
for f in core/master-instructions.md core/claude-template.md BOOTSTRAP.md \
         agents/design-capture.md agents/atom-reviewer.md; do
  [ -f "$FRAMEWORK_ROOT/$f" ] || die "framework file missing: $f (broken checkout?)" 2
done
for b in $BLUEPRINTS; do
  [ -f "$FRAMEWORK_ROOT/templates/$b-blueprint.md" ] || die "framework blueprint missing: $b" 2
done
[ -d "$FRAMEWORK_ROOT/skills" ]   || die "framework skills/ directory missing" 2
[ -d "$FRAMEWORK_ROOT/commands" ] || die "framework commands/ directory missing" 2
METRICS_SCRIPTS="af-test.sh af-toolcall-hook.sh af-snapshot.sh af-event.sh af_verify.py af_metrics.py af_eval.sh"
for f in $METRICS_SCRIPTS af_install.py claude-settings.json; do
  [ -f "$FRAMEWORK_ROOT/scripts/metrics/$f" ] || die "framework metrics file missing: scripts/metrics/$f" 2
done
CORE_SCRIPTS="af.py af_lib.py af_gate.py af_redact.py af_extract.py af_review.py af_state.py af_recover.py af_hitl.py af_security.py af_testq.py af_pr.py state.schema.json"
for f in $CORE_SCRIPTS claude-gate-settings.json; do
  [ -f "$FRAMEWORK_ROOT/scripts/core/$f" ] || die "framework gate file missing: scripts/core/$f" 2
done
for f in atomforge-verify.yml atomforge-merged.yml CODEOWNERS.example; do
  [ -f "$FRAMEWORK_ROOT/scripts/ci/$f" ] || die "framework CI file missing: scripts/ci/$f" 2
done

# ---------------------------------------------------------------- skill selection
resolve_skill() {  # name -> path (searched across all category dirs); names are [a-z0-9-] only
  case "$1" in ""|*[!a-z0-9-]*) return 0 ;; esac
  find "$FRAMEWORK_ROOT/skills" -name "$1.md" | head -n1
}

SELECTED=()
if [ -n "$SKILLS_ARG" ]; then
  IFS=',' read -r -a names <<< "$SKILLS_ARG"
  for n in "${names[@]}"; do
    n="$(echo "$n" | tr -d '[:space:]')"; [ -z "$n" ] && continue
    p="$(resolve_skill "$n")"
    [ -n "$p" ] || die "unknown skill: '$n' (try --list-skills)" 1
    SELECTED+=("$p")
  done
elif [ -t 0 ]; then
  echo ""
  echo "  Available skills:"
  ALL=()   # bash 3.2-compatible (no mapfile)
  while IFS= read -r p; do ALL+=("$p"); done < <(find "$FRAMEWORK_ROOT/skills" -name '*.md' | sort)
  i=1
  for p in "${ALL[@]}"; do
    printf '   %2d) %-12s (%s)\n' "$i" "$(basename "$p" .md)" "$(basename "$(dirname "$p")")"
    i=$((i+1))
  done
  echo ""
  read -r -p "  Select skills (comma-separated numbers or names, empty for none): " pick
  IFS=',' read -r -a picks <<< "$pick"
  for x in "${picks[@]}"; do
    x="$(echo "$x" | tr -d '[:space:]')"; [ -z "$x" ] && continue
    if [[ "$x" =~ ^[0-9]+$ ]]; then
      idx=$((x-1))
      [ "$idx" -ge 0 ] && [ "$idx" -lt "${#ALL[@]}" ] || die "selection out of range: $x" 1
      SELECTED+=("${ALL[$idx]}")
    else
      p="$(resolve_skill "$x")"
      [ -n "$p" ] || die "unknown skill: '$x'" 1
      SELECTED+=("$p")
    fi
  done
else
  warn "non-interactive and no --skills given: installing no stack skills (re-run with --skills)"
fi
# security baseline: always installed (P1-3)
for n in owasp secrets dependencies; do
  p="$FRAMEWORK_ROOT/skills/security/$n.md"
  case " ${SELECTED[*]+"${SELECTED[*]}"} " in *" $p "*) ;; *) [ -f "$p" ] && SELECTED+=("$p") ;; esac
done

# ---------------------------------------------------------------- dry run
if [ "$DRY_RUN" -eq 1 ]; then
  log "DRY RUN — would do the following in $TARGET:"
  log "  create .atomforge/{blueprints,commands,skills} + .claude/agents + docs/{decisions,design/assets,prd,guardrails,plans,atoms/reviews,findings,logs}"
  log "  copy 10 blueprints + 17 commands + master-instructions.md + design-capture and atom-reviewer agents (v$VERSION)"
  log "  copy gate scripts to .atomforge/scripts/ and the CI template + CODEOWNERS example to .atomforge/ci/"
  log "  add a managed block to .gitignore (*.bak.*, .atomforge/active.json)"
  [ "$HARNESS" = "claude" ] && log "  also copy 17 commands into .claude/commands/ and merge the PreToolUse gate hook into .claude/settings.json"
  [ "$METRICS" = "on" ] && log "  metrics: copy scripts to .atomforge/scripts/, add state.json.metrics, wrap testRunner$([ "$HARNESS" = "claude" ] && echo ', merge .claude/settings.json hook + denies')"
  [ "$METRICS" = "off" ] && log "  metrics: set state.json.metrics.enabled=false, unwrap testRunner"
  for p in "${SELECTED[@]+"${SELECTED[@]}"}"; do log "  install skill: $(basename "$p" .md)"; done
  log "  write/merge state.json, manifest.json, CLAUDE.md (managed block)"
  exit 0
fi

# ---------------------------------------------------------------- scaffold
AIA="$TARGET/.atomforge"

# ---- v1.3.0 migration: docs/atoms/findings -> docs/atoms/reviews (rename, preserve history)
if [ -d "$TARGET/docs/atoms/findings" ] && [ ! -d "$TARGET/docs/atoms/reviews" ]; then
  mv "$TARGET/docs/atoms/findings" "$TARGET/docs/atoms/reviews"
  log "renamed docs/atoms/findings/ -> docs/atoms/reviews/ (v1.3.0)"
  if [ -f "$AIA/state.json" ]; then
    cp "$AIA/state.json" "$AIA/state.json.bak.$TS"
    sed -i.bak2 's#"findings": "docs/atoms/findings/#"reviews": "docs/atoms/reviews/#g' "$AIA/state.json"
    rm -f "$AIA/state.json.bak2"
    log "updated state.json atom entries: .findings -> .reviews (backup: state.json.bak.$TS)"
  fi
elif [ -d "$TARGET/docs/atoms/findings" ]; then
  warn "both docs/atoms/findings/ and docs/atoms/reviews/ exist — reconcile manually, not touching either"
fi

# ---- v1.3.0 migration: remove obsolete commands superseded by initial-setup.md
for obsolete in specify brainstorm; do
  if [ -f "$AIA/commands/$obsolete.md" ]; then
    cp "$AIA/commands/$obsolete.md" "$AIA/commands/$obsolete.md.bak.$TS"
    rm -f "$AIA/commands/$obsolete.md"
    log "removed obsolete command $obsolete.md (superseded by initial-setup.md; backup kept)"
  fi
done

mkdir -p "$AIA/blueprints" "$AIA/commands" "$AIA/skills" \
         "$TARGET/.claude/agents" \
         "$TARGET/docs/decisions" "$TARGET/docs/design/assets" \
         "$TARGET/docs/prd" "$TARGET/docs/guardrails" "$TARGET/docs/plans" \
         "$TARGET/docs/atoms/reviews" "$TARGET/docs/findings" "$TARGET/docs/logs"
[ "$HARNESS" = "claude" ] && mkdir -p "$TARGET/.claude/commands"

# copy with backup-on-change (framework-managed files only)
copy_managed() { # src dest
  local src="$1" dest="$2"
  if [ -f "$dest" ] && ! cmp -s "$src" "$dest"; then
    if [ "$FORCE" -eq 0 ]; then
      cp "$dest" "$dest.bak.$TS"
      warn "updated $(basename "$dest") (previous version saved as $(basename "$dest").bak.$TS)"
    fi
  fi
  cp "$src" "$dest"
}

# copy with ALWAYS-backup-on-change, regardless of --force. Used for destinations that may
# contain the user's own files (e.g. .claude/commands/), never for framework-managed
# .atomforge/ paths — --force must still be able to skip backups there.
copy_user_territory() { # src dest
  local src="$1" dest="$2"
  if [ -f "$dest" ] && ! cmp -s "$src" "$dest"; then
    cp "$dest" "$dest.bak.$TS"
    warn "updated $(basename "$dest") (previous version saved as $(basename "$dest").bak.$TS)"
  fi
  cp "$src" "$dest"
}

for b in $BLUEPRINTS; do
  copy_managed "$FRAMEWORK_ROOT/templates/$b-blueprint.md" "$AIA/blueprints/$b-blueprint.md"
done
copy_managed "$FRAMEWORK_ROOT/core/master-instructions.md" "$AIA/master-instructions.md"
copy_managed "$FRAMEWORK_ROOT/agents/design-capture.md" "$TARGET/.claude/agents/design-capture.md"
copy_managed "$FRAMEWORK_ROOT/agents/atom-reviewer.md" "$TARGET/.claude/agents/atom-reviewer.md"
while IFS= read -r c; do
  copy_managed "$c" "$AIA/commands/$(basename "$c")"
done < <(find "$FRAMEWORK_ROOT/commands" -name '*.md' | sort)
if [ "$HARNESS" = "claude" ]; then
  while IFS= read -r c; do
    copy_user_territory "$c" "$TARGET/.claude/commands/$(basename "$c")"
  done < <(find "$FRAMEWORK_ROOT/commands" -name '*.md' | sort)
fi

for p in "${SELECTED[@]+"${SELECTED[@]}"}"; do
  copy_managed "$p" "$AIA/skills/$(basename "$p")"
done

# ---- gate scripts + CI template: always shipped (enforcement is not a metrics feature)
mkdir -p "$AIA/scripts" "$AIA/ci"
for f in $CORE_SCRIPTS; do
  copy_managed "$FRAMEWORK_ROOT/scripts/core/$f" "$AIA/scripts/$f"
done
chmod +x "$AIA/scripts/af.py" "$AIA/scripts/af_gate.py" "$AIA/scripts/af_extract.py"
for f in atomforge-verify.yml atomforge-merged.yml CODEOWNERS.example; do
  copy_managed "$FRAMEWORK_ROOT/scripts/ci/$f" "$AIA/ci/$f"
done
if [ -f "$AIA/scripts/ci/atomforge-verify.yml" ]; then   # pre-1.5 location
  mv "$AIA/scripts/ci/atomforge-verify.yml" "$AIA/scripts/ci/atomforge-verify.yml.bak.$TS"
  log "CI template moved to .atomforge/ci/ (old copy kept as .atomforge/scripts/ci/atomforge-verify.yml.bak.$TS)"
fi

# ---- managed blocks in the target's .gitignore and .gitattributes
GI_BEGIN="# >>> ATOMFORGE:BEGIN (managed by AtomForge setup; edits inside this block are overwritten)"
GI_END="# <<< ATOMFORGE:END"
managed_block() {  # $1 = file, $2 = body; replaces the block, or appends it; never touches the rest
  local f="$1" body="$2" tmp
  if [ -f "$f" ] && grep -qF "# >>> ATOMFORGE:BEGIN" "$f"; then
    if [ "$(grep -cF '# >>> ATOMFORGE:BEGIN' "$f")" -eq 1 ] && [ "$(grep -cF "$GI_END" "$f")" -eq 1 ]; then
      tmp="$(mktemp)"
      MB_BODY="$body" awk -v e="$GI_END" '
        index($0, "# >>> ATOMFORGE:BEGIN") == 1 { print; print ENVIRON["MB_BODY"]; skip = 1; next }
        index($0, e) == 1 { skip = 0 }
        !skip { print }' "$f" > "$tmp"
      cmp -s "$tmp" "$f" || cp "$tmp" "$f"
      rm -f "$tmp"
    else
      warn "$(basename "$f") AtomForge markers are broken — not touched; add the AtomForge lines by hand"
    fi
  else
    { [ -s "$f" ] && [ -n "$(tail -c1 "$f")" ] && echo ""
      printf '%s\n%s\n%s\n' "$GI_BEGIN" "$body" "$GI_END"; } >> "$f"
    log "added AtomForge block to $(basename "$f")"
  fi
}
# backups, the implement lock and local snapshots are never committed; metrics evidence
# (test output, tool calls, diffs) only when the team opts in (P1-12 / retention ★)
if [ "$COMMIT_EVIDENCE" = 0 ] && command -v python3 >/dev/null 2>&1 && [ -f "$AIA/state.json" ] && \
   python3 -c 'import json,sys
sys.exit(0 if (json.load(open(sys.argv[1],encoding="utf-8-sig")).get("retention") or {}).get("commitEvidence") else 1)' \
     "$AIA/state.json" 2>/dev/null; then COMMIT_EVIDENCE=1; fi
GI_EVIDENCE=""; [ "$COMMIT_EVIDENCE" = 0 ] && GI_EVIDENCE="
.atomforge/metrics/evidence/"
managed_block "$TARGET/.gitignore" "*.bak.*
.atomforge/active.json
.atomforge/*.tmp
.atomforge/review-base/
.atomforge/checkpoints/$GI_EVIDENCE"
# append-only logs merge by union: two branches' lines are both kept (P1-8)
managed_block "$TARGET/.gitattributes" ".atomforge/audit.jsonl merge=union
.atomforge/transitions.jsonl merge=union
.atomforge/metrics/events.jsonl merge=union"
# manifest reflects everything actually present (unions prior installs)
INSTALLED_NAMES=()
while IFS= read -r f; do INSTALLED_NAMES+=("$(basename "$f" .md)"); done \
  < <(find "$AIA/skills" -name '*.md' | sort)

# ---------------------------------------------------------------- org compliance pack (P1-4)
# Installed once; never overwritten (the compliance team owns it; CODEOWNERS enforces it).
if [ -n "$GUARDRAIL_PACK" ]; then
  [ -f "$GUARDRAIL_PACK" ] || die "--guardrail-pack: no such file: $GUARDRAIL_PACK" 1
  OGP="$TARGET/docs/guardrails/org-compliance.md"
  mkdir -p "$TARGET/docs/guardrails"
  if [ ! -f "$OGP" ]; then
    cp "$GUARDRAIL_PACK" "$OGP"; log "installed org compliance pack: docs/guardrails/org-compliance.md"
  elif ! cmp -s "$GUARDRAIL_PACK" "$OGP"; then
    warn "docs/guardrails/org-compliance.md differs from $GUARDRAIL_PACK; kept the project's copy (compliance updates it through a reviewed PR)"
  fi
  grep -qF "atomforge:owner=compliance" "$OGP" || warn "org-compliance.md has no atomforge:owner=compliance marker: the gate will not protect it"
fi

# ---------------------------------------------------------------- state.json (never clobber)
if [ ! -f "$AIA/state.json" ]; then
  cat > "$AIA/state.json" <<EOF
{
  "framework": "atomforge",
  "version": "$VERSION",
  "setupDate": "$DATE",
  "mode": null,
  "stack": [],
  "testRunner": null,
  "srs": { "file": "docs/srs.md", "status": "NONE" },
  "design": { "file": "docs/design/design-guide.md", "status": "NONE", "sources": [] },
  "nextPrd": 1,
  "prds": {},
  "dbSchema": { "file": "docs/db-schema.md", "status": "NONE" },
  "guardrails": { "folder": "docs/guardrails/", "files": [] },
  "plans": {},
  "nextAtom": 1,
  "atoms": {},
  "nextFinding": 1,
  "findings": {}
}
EOF
  log "initialized state.json"
else
  log "state.json exists — preserved untouched"
fi
if [ "$COMMIT_EVIDENCE" = 1 ]; then
  if command -v python3 >/dev/null 2>&1; then
    python3 -c 'import json,sys;p=sys.argv[1];s=json.load(open(p,encoding="utf-8-sig"));s.setdefault("retention",{})["commitEvidence"]=True;open(p,"w",encoding="utf-8").write(json.dumps(s,indent=2)+"\n")' "$AIA/state.json"
  else
    warn "python3 not found — set state.json retention.commitEvidence=true by hand"
  fi
fi

# ---------------------------------------------------------------- gate hook (Claude Code)
if [ "$HARNESS" = "claude" ]; then
  if command -v python3 >/dev/null 2>&1; then
    python3 "$FRAMEWORK_ROOT/scripts/metrics/af_install.py" --target "$TARGET" \
      --version "$VERSION" --ts "$TS" --harness claude --gate-only \
      --gate-fragment "$FRAMEWORK_ROOT/scripts/core/claude-gate-settings.json"
  else
    warn "python3 not found — the gate hook is NOT installed: source writes are not enforced (install python3 and re-run)"
  fi
fi

# ---------------------------------------------------------------- agent metrics (opt-in)
# On with --metrics, or kept on (scripts refreshed) when state.json already has it enabled.
metrics_enabled_in_state() {
  command -v python3 >/dev/null 2>&1 && python3 -c 'import json,sys
sys.exit(0 if (json.load(open(sys.argv[1])).get("metrics") or {}).get("enabled") else 1)' \
    "$AIA/state.json" 2>/dev/null
}
if [ "$METRICS" = "off" ]; then
  if command -v python3 >/dev/null 2>&1; then
    python3 "$FRAMEWORK_ROOT/scripts/metrics/af_install.py" --target "$TARGET" \
      --version "$VERSION" --ts "$TS" --disable
  else
    warn "python3 not found — set state.json metrics.enabled=false by hand"
  fi
elif [ "$METRICS" = "on" ] || metrics_enabled_in_state; then
  command -v python3 >/dev/null 2>&1 || die "--metrics needs python3 on PATH" 1
  command -v git >/dev/null 2>&1 || warn "git not found — metrics scripts need git in the target"
  for f in $METRICS_SCRIPTS; do
    copy_managed "$FRAMEWORK_ROOT/scripts/metrics/$f" "$AIA/scripts/$f"
    chmod +x "$AIA/scripts/$f"
  done
  python3 "$FRAMEWORK_ROOT/scripts/metrics/af_install.py" --target "$TARGET" \
    --version "$VERSION" --ts "$TS" --harness "$HARNESS" \
    --settings-fragment "$FRAMEWORK_ROOT/scripts/metrics/claude-settings.json"
  log "metrics enabled — scripts in .atomforge/scripts/ (CI template: .atomforge/ci/)"
fi

# ---------------------------------------------------------------- manifest.json (always rewritten)
if command -v python3 >/dev/null 2>&1; then
  python3 "$FRAMEWORK_ROOT/scripts/core/af_manifest.py" --target "$TARGET" --version "$VERSION" \
    --date "$DATE" --skills ${INSTALLED_NAMES[@]+"${INSTALLED_NAMES[@]}"}
else
  warn "python3 not found — manifest.json has no file hashes (doctor cannot detect local edits)"
{
  printf '{\n  "framework": "atomforge",\n  "version": "%s",\n' "$VERSION"
  printf '  "installedAt": "%s",\n  "skills": [' "$DATE"
  sep=""
  for n in "${INSTALLED_NAMES[@]+"${INSTALLED_NAMES[@]}"}"; do
    printf '%s"%s"' "$sep" "$n"; sep=", "
  done
  printf ']\n}\n'
} > "$AIA/manifest.json"
fi

# ---------------------------------------------------------------- render CLAUDE.md
PROJECT_NAME="$(basename "$TARGET")"

SKILLS_TABLE="| Skill | Rules file |
|---|---|"
if [ "${#INSTALLED_NAMES[@]}" -eq 0 ]; then
  SKILLS_TABLE="_No skills installed yet. Re-run bootstrap with \`--skills <names>\`._"
else
  for n in "${INSTALLED_NAMES[@]}"; do
    SKILLS_TABLE="$SKILLS_TABLE
| $n | \`.atomforge/skills/$n.md\` |"
  done
fi

RENDERED="$(mktemp)"
export PROJECT_NAME VERSION DATE SKILLS_TABLE
# Literal replacement (index/substr): values are never interpreted, so '&', '\1' or '\' in a
# folder name render as-is (gsub treated '&' as "the matched text").
awk '
  function rep(s, k, v,   i, out) {
    out = ""
    while ((i = index(s, k)) > 0) { out = out substr(s, 1, i - 1) v; s = substr(s, i + length(k)) }
    return out s
  }
  index($0, "{{SKILLS_TABLE}}") { printf "%s\n", ENVIRON["SKILLS_TABLE"]; next }
  { line = rep($0, "{{PROJECT_NAME}}", ENVIRON["PROJECT_NAME"])
    line = rep(line, "{{VERSION}}", ENVIRON["VERSION"])
    line = rep(line, "{{DATE}}", ENVIRON["DATE"])
    print line }
' "$FRAMEWORK_ROOT/core/claude-template.md" > "$RENDERED"

if [ ! -f "$CLAUDE_MD" ]; then
  cp "$RENDERED" "$CLAUDE_MD"
  log "created CLAUDE.md"
elif grep -qF "$BEGIN_MARK" "$CLAUDE_MD"; then
  TMP="$(mktemp)"
  awk -v begin="$BEGIN_MARK" -v end="$END_MARK" -v blockfile="$RENDERED" '
    index($0, begin) == 1 { skip=1; while ((getline line < blockfile) > 0) print line; next }
    index($0, end)   == 1 { skip=0; next }
    skip != 1             { print }
  ' "$CLAUDE_MD" > "$TMP"
  cp "$CLAUDE_MD" "$CLAUDE_MD.bak.$TS"
  mv "$TMP" "$CLAUDE_MD"
  log "updated managed block in CLAUDE.md (backup: CLAUDE.md.bak.$TS)"
else
  cp "$CLAUDE_MD" "$CLAUDE_MD.bak.$TS"
  { cat "$CLAUDE_MD"; echo ""; cat "$RENDERED"; } > "$CLAUDE_MD.new" && mv "$CLAUDE_MD.new" "$CLAUDE_MD"
  log "appended managed block to existing CLAUDE.md (backup: CLAUDE.md.bak.$TS)"
fi
rm -f "$RENDERED"

# ---------------------------------------------------------------- summary
echo ""
log "AtomForge v$VERSION set up in: $TARGET"
log "  skills  : ${INSTALLED_NAMES[*]:-none}"
log "  workflow: initial-setup/create-prd -> mark-ready srs -> define-stack -> create-plan (feature|finding)"
log "            -> mark-ready phase-NN -> create-atoms -> review-atom -> implement"
log "            -> review -> validate -> review-change -> commit"
log "  metrics : $(metrics_enabled_in_state && echo 'on — commands: metrics, eval' || echo 'off (enable with --metrics)')"
# shellcheck disable=SC2010  # only asks "is anything else here?"; odd names cannot break that
[ -n "$(ls -A "$TARGET" 2>/dev/null | grep -vE '^(\.atomforge|\.claude|CLAUDE\.md|docs|\.git)')" ] && \
  log "  note    : existing codebase detected — the agent should write docs/codebase-analysis.md first"
exit 0

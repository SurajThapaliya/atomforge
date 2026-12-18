#!/usr/bin/env python3
"""af_install.py — enable (or disable) AtomForge agent metrics in a target project.

Called by bootstrap.sh / bootstrap.ps1 (`--metrics` / `-Metrics`) AFTER the metrics scripts
have been copied into TARGET/.atomforge/scripts/. Idempotent; safe to re-run.

What it changes (each file is backed up as <name>.bak.<ts> before its first change):
  .atomforge/state.json   add/refresh the "metrics" block; wrap testRunner in af-test.sh
  .claude/settings.json   (only with --harness claude) merge evidence-protection denies and the
                          PostToolUse tool-call hook — existing user entries are preserved
It also creates .atomforge/metrics/evidence/snapshots/ and docs/metrics/.

--gate-only (with --harness claude and --gate-fragment) merges ONLY the gate: the PreToolUse
af_gate.py hook and the gate-file deny rules. Bootstrap runs it on every setup, metrics or not.

--disable sets metrics.enabled=false and restores the unwrapped testRunner. Evidence and
reports are left on disk (they are the audit trail); the hook becomes a no-op.

Never writes credentials; reads no application code.
"""
import argparse, datetime, json, shlex, shutil, sys
from pathlib import Path

WRAPPER = ".atomforge/scripts/af-test.sh"
HOOK_MARK = "af-toolcall-hook.sh"
GATE_MARK = "af_gate.py"
SHELL_META = set("|&;<>()$`\\\"'*?[]#~=%{}\n")


def load(p):
    return json.loads(p.read_text(encoding="utf-8-sig")) if p.exists() else None


def merge_settings(set_p, frag, ts, log, event, mark):
    """Merge frag's deny rules and its <event> hook into .claude/settings.json (user entries kept)."""
    set_raw = set_p.read_text(encoding="utf-8-sig") if set_p.exists() else None
    try:
        settings = json.loads(set_raw) if set_raw else {}
    except json.JSONDecodeError as e:
        log(f"WARNING: .claude/settings.json is not valid JSON ({e}) — not touched; merge the "
            f"AtomForge {event} hook and deny rules by hand")
        return False
    perms = settings.setdefault("permissions", {})
    deny = perms.setdefault("deny", [])
    deny += [r for r in frag["permissions"]["deny"] if r not in deny]
    hooks = settings.setdefault("hooks", {}).setdefault(event, [])
    # drop an older copy of our own entry (e.g. a changed matcher), then add the current one
    hooks[:] = [e for e in hooks if not any(mark in h.get("command", "") for h in e.get("hooks", []))]
    hooks += frag["hooks"][event]
    save(set_p, settings, set_raw, ts, log)
    return True


def save(p, data, original_text, ts, log):
    text = json.dumps(data, indent=2) + "\n"
    if original_text == text:
        return
    if p.exists():
        bak = p.with_name(f"{p.name}.bak.{ts}")
        if not bak.exists():
            shutil.copy2(p, bak)
        log(f"updated {p.name} (backup: {bak.name})")
    else:
        log(f"created {p}")
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(text, encoding="utf-8")


def wrap(cmd):
    if not cmd or cmd.startswith(WRAPPER):
        return cmd
    if any(ch in SHELL_META for ch in cmd):          # pipelines, &&, env assignments …
        return f"{WRAPPER} bash -c {shlex.quote(cmd)}"
    return f"{WRAPPER} {cmd}"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--target", required=True)
    ap.add_argument("--version", required=True, help="AtomForge VERSION")
    ap.add_argument("--ts", required=True, help="backup timestamp suffix")
    ap.add_argument("--harness", default="")
    ap.add_argument("--settings-fragment", help="claude-settings.json from the framework")
    ap.add_argument("--disable", action="store_true")
    ap.add_argument("--gate-only", action="store_true", help="merge only the gate hook/denies")
    ap.add_argument("--gate-fragment", help="core/claude-gate-settings.json from the framework")
    a = ap.parse_args()
    log = lambda m: print(f"  [atomforge] {m}")

    target = Path(a.target)
    if a.gate_only:
        if a.harness != "claude":
            log("gate hook not installed (Claude Code only; other harnesses rely on CI)")
            return
        frag = json.loads(Path(a.gate_fragment).read_text(encoding="utf-8"))
        if merge_settings(target / ".claude" / "settings.json", frag, a.ts, log, "PreToolUse", GATE_MARK):
            log("gate hook installed (.claude/settings.json PreToolUse -> af_gate.py)")
        return
    state_p = target / ".atomforge" / "state.json"
    if not state_p.exists():
        sys.exit("state.json missing — run the normal setup steps first")
    raw = state_p.read_text(encoding="utf-8-sig")
    try:
        state = json.loads(raw)
    except json.JSONDecodeError as e:
        sys.exit(f"state.json is not valid JSON ({e}); fix it before enabling metrics")

    m = state.get("metrics") or {}
    if a.disable:
        if not m:
            log("metrics not configured — nothing to disable")
            return
        m["enabled"] = False
        if m.get("testRunnerRaw") is not None:
            state["testRunner"] = m["testRunnerRaw"]
        state["metrics"] = m
        save(state_p, state, raw, a.ts, log)
        log("metrics disabled (evidence and reports kept on disk)")
        return

    m.setdefault("iterationCap", 3)
    m.setdefault("model", None)                    # agent passes its own model id when null
    m.setdefault("eventsFile", ".atomforge/metrics/events.jsonl")
    m.setdefault("evidenceDir", ".atomforge/metrics/evidence")
    m["enabled"] = True
    m.setdefault("enabledAt", datetime.datetime.now(datetime.timezone.utc)
                 .isoformat(timespec="seconds").replace("+00:00", "Z"))
    m["promptVersion"] = f"atomforge-{a.version}"
    runner = state.get("testRunner")
    if runner and not runner.startswith(WRAPPER):
        m["testRunnerRaw"] = runner
        state["testRunner"] = wrap(runner)
        log(f"testRunner wrapped: {state['testRunner']}")
    elif runner is None:
        m.setdefault("testRunnerRaw", None)
        log("testRunner not set yet — define-stack will wrap it")
    state["metrics"] = m
    save(state_p, state, raw, a.ts, log)

    for d in (".atomforge/metrics/evidence/snapshots", "docs/metrics"):
        (target / d).mkdir(parents=True, exist_ok=True)

    set_p = target / ".claude" / "settings.json"
    if a.harness != "claude":
        if not (set_p.exists() and HOOK_MARK in set_p.read_text(encoding="utf-8-sig")):
            log("tool-call hook not installed (re-run with --harness claude for Claude Code); "
                "until then tdd-red-first checks report SKIP")
        return
    frag = json.loads(Path(a.settings_fragment).read_text(encoding="utf-8"))
    merge_settings(set_p, frag, a.ts, log, "PostToolUse", HOOK_MARK)


if __name__ == "__main__":
    main()

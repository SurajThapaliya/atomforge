#!/usr/bin/env python3
"""af.py: the AtomForge gate CLI. Standard library only.

Agent-usable (the `implement` command calls these):
  af.py begin <unit>        check the implement gate, write .atomforge/active.json (write lock +
                            scope = the unit doc's ## Files), print run / startSha / files
  af.py end <unit>          report out-of-scope changes, set the unit IMPLEMENTED (state + doc),
                            drop the lock
  af.py abort <unit>        drop the lock without a status change
  af.py risk <unit>         print low|high and the reasons
  af.py check-high          exit 1 if any HIGH review finding is OPEN/APPROVED, or accepted/deferred
                            without a valid signature (pending second approver, unsigned, expired)
  af.py review-session <unit> [--pre] | --topic NAME --paths GLOB...
                            fresh-session Review Agent (separate headless `claude -p`, read-only,
                            throwaway worktree); stores the run in docs/atoms/reviews/ and links it
  af.py check-reviewed <unit>
                            exit 1 unless the last review session saw the current code
  af.py status [--json]     active lock, units awaiting human approval, PROPOSED guardrails
  af.py gate <cmd> [unit]   exit 0/1 + reason: the Gate Matrix in code
  af.py transition <unit> <to> [--reason]
                            the only way to change a unit's status (state + doc + transitions.jsonl)
  af.py next-id atom|finding|prd|adr
                            allocate the next number (never reused)
  af.py doctor [--json]     schema-validate state.json, reconcile docs, markers, hook
  af.py context <unit>      the minimal read-list for a unit
  af.py rollback <unit> [--run N] --yes
                            restore the unit's files to its begin checkpoint (saves the current
                            state first) and undo the run's IMPLEMENTED
  af.py scan <unit>         gitleaks / semgrep / osv-scanner / npm audit / pip-audit (when installed)
                            on the unit's files; hits become review rows (exit 1 on HIGH)
  af.py deps-check [unit]   new or changed dependencies: pinned, license allowed, approved
  af.py test-quality <unit> test integrity (AST/scan), changed-line coverage floor, mutation
                            (Risk: high) — part of `gate validate`
  af.py pr-body <unit>... [--base SHA]
                            PR description: requirements, reviews, accepted risks, overrides,
                            dependency approvals, commit gate
  af.py override <target> --reason TEXT --expires YYYY-MM-DD
                            record a READY override (who ran it, why, when, until when)

Human-only (refused inside Claude Code and without an interactive terminal):
  af.py approve <unit> [--reason TEXT]
      atom DRAFT|REVIEWED -> READY with certifiedBy=<you>; finding: records an approval so a
      risk-tagged finding may enter implement
  af.py approve-guardrail <G-id>... [--compliance-signoff TEXT]
  af.py retire-guardrail <G-id>... --reason TEXT
  af.py unblock <unit> --reason TEXT       BLOCKED (iteration cap) -> previous status
  af.py rebuild [--preview]                derive state.json from the docs after a merge
                                           (--preview is agent-usable)
  af.py repair <unit> --use doc|state --reason TEXT
                                           settle a state.json / doc Status mismatch
  af.py prune [--older-than DAYS] --yes    delete old evidence/snapshots/checkpoints/backups
                                           (without --yes: preview, agent-usable)
  af.py accept-risk F-N --reason TEXT --expires YYYY-MM-DD [--kind deferred] [--file NAME]
                                           sign a HIGH (or any) review row as accepted/deferred
  af.py second-approve F-N [--file NAME]   co-sign a HIGH security acceptance (a different person)
  af.py approve-dep name@version --reason TEXT [--license SPDX] [--license-exception]

CI (refused inside Claude Code):
  af.py mark-merged [unit...] [--all] [--branch REF]
                                           COMMITTED -> MERGED when the [unit] commit is on REF

Every action is appended to .atomforge/audit.jsonl (actor, unit, ts, HEAD).
"""
import argparse
import json
import os
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import af_lib as L  # noqa: E402
import af_review as R  # noqa: E402
import af_state as S  # noqa: E402
import af_recover as RC  # noqa: E402
import af_hitl as H  # noqa: E402
import af_security as SEC  # noqa: E402
import af_testq as TQ  # noqa: E402
import af_pr as PR  # noqa: E402

REGULATORY = re.compile(
    r"\b(TRID|RESPA|ECOA|Reg(ulation)?\s*[BZXC]|HMDA|FCRA|TILA|APR|GLBA|UDAAP|adverse action|"
    r"disclosure|fair lending|licens(e|ing)|NMLS|SAFE Act|privacy notice|NPI)\b", re.I)


def die(msg, code=1):
    print(f"af: {msg}", file=sys.stderr)
    sys.exit(code)


def head(root):
    return L.git(root, "rev-parse", "--short", "HEAD").strip() or None


def lock_path(root):
    return root / ".atomforge" / "active.json"


def must_unit(state, uid):
    kind, key, entry = L.find_unit(state, uid)
    if not key:
        die(f"{uid} not found in state.json (atoms/findings).")
    return kind, key, entry


# ---------------------------------------------------------------- agent-usable
def cmd_begin(root, a):
    state = L.load_state(root)
    kind, key, entry = must_unit(state, a.unit)
    uid, st = L.unit_id(key), entry.get("status")
    lock = lock_path(root)
    if lock.exists():
        cur = L.read_json(lock)
        if cur.get("unit") == uid:
            die(f"{uid} is already in implement (started {cur.get('ts')}). Continue, or "
                f"`af.py abort {uid}` first.")
        die(f"{cur.get('unit')} is in implement. Finish it (`af.py end`) or `af.py abort` it first.")
    if st == "BLOCKED":
        die(f"{uid} is BLOCKED (iteration cap reached). A human reviews what went wrong, then runs "
            f"`python3 .atomforge/scripts/af.py unblock {uid} --reason ...`.")
    ok, msg = S.check_implement(root, state, uid)
    if not ok:
        die(msg)
    cap, done = RC.cap_of(state), RC.runs_since_unblock(root, uid)
    if done >= cap:
        entry.update(status="BLOCKED", blockedFrom=st)
        state[kind][key] = entry
        L.save_state(root, state)
        L.set_doc_status(root, entry, "BLOCKED")
        L.record_transition(root, uid, st, "BLOCKED", L.actor(), via="cap", runs=done, cap=cap)
        L.audit(root, "blocked", unit=uid, runs=done, cap=cap)
        die(f"{uid} reached the iteration cap ({done} implement runs, cap {cap}) and is now BLOCKED. "
            "Stop and report to the user: the unit doc or plan probably needs to change. A human "
            f"unblocks it with `python3 .atomforge/scripts/af.py unblock {uid} --reason ...`.")
    files = L.planned_files(L.doc_text(root, entry))
    if not files:
        die(f"{uid} has no paths in its `## Files` table; fix the unit doc first.")
    run = 1 + sum(1 for r in L.read_audit(root) if r.get("action") == "begin" and r.get("unit") == uid)
    items = R.review_items(root, state, kind, key, entry)
    rec = {"unit": uid, "key": key, "kind": kind, "files": files, "startSha": head(root),
           "run": run, "ts": L.now_iso()}
    cpm = RC.checkpoint(root, uid, f"run-{run}", files, st)
    rec["checkpoint"] = cpm["name"]
    L.write_json_atomic(lock, rec)
    L.audit(root, "begin", unit=uid, run=run, startSha=rec["startSha"], files=files,
            checkpoint=cpm.get("ref"))
    print(json.dumps({"unit": uid, "run": run, "startSha": rec["startSha"], "files": files,
                      "reviewItems": items}))
    if items:
        print(f"READ FIRST: {len(items)} review item(s) for {uid}: fix the APPROVED rows, heed the "
              "NOTE rows, and do not commit while a HIGH row is OPEN or APPROVED.", file=sys.stderr)


def changed_files(root, start):
    out = set()
    if start:
        out |= set(filter(None, L.git(root, "diff", "--name-only", start).splitlines()))
    out |= set(filter(None, L.git(root, "ls-files", "-o", "--exclude-standard").splitlines()))
    return sorted(f for f in out if not f.startswith(L.FRAMEWORK_PREFIXES) and ".bak." not in f)


def cmd_end(root, a):
    lock = lock_path(root)
    if not lock.exists():
        die("no unit is in implement (no .atomforge/active.json).")
    cur = L.read_json(lock)
    uid = L.unit_id(a.unit)
    if cur.get("unit") != uid:
        die(f"the lock belongs to {cur.get('unit')}, not {uid}.")
    state = L.load_state(root)
    kind, key, entry = must_unit(state, uid)
    extra = [f for f in changed_files(root, cur.get("startSha")) if f not in cur.get("files", [])]
    frm = entry.get("status")
    entry["status"] = "IMPLEMENTED"
    state[kind][key] = entry
    L.save_state(root, state)
    L.set_doc_status(root, entry, "IMPLEMENTED")
    lock.unlink()
    if frm != "IMPLEMENTED":
        L.record_transition(root, uid, frm, "IMPLEMENTED", L.actor(), via="end", run=cur.get("run"))
    L.audit(root, "end", unit=uid, run=cur.get("run"), head=head(root), outOfScope=extra)
    if extra:
        print(f"WARNING: changed files outside {uid}'s ## Files: {', '.join(extra)} "
              "(report them; review-change will flag them).")
    print(f"{uid} -> IMPLEMENTED (run {cur.get('run')}).")


def cmd_abort(root, a):
    lock = lock_path(root)
    if not lock.exists():
        die("no unit is in implement.")
    cur = L.read_json(lock)
    if cur.get("unit") != L.unit_id(a.unit):
        die(f"the lock belongs to {cur.get('unit')}.")
    lock.unlink()
    L.audit(root, "abort", unit=cur.get("unit"), run=cur.get("run"))
    print(f"{cur.get('unit')}: implement aborted, lock removed (status unchanged).")


def cmd_risk(root, a):
    state = L.load_state(root)
    _, _, entry = must_unit(state, a.unit)
    level, why = L.risk(root, entry)
    print(level + (": " + "; ".join(why) if why else ""))


def review_rows(root):
    for f in sorted((root / "docs" / "atoms" / "reviews").glob("*.md")):
        for cols in L.review_rows(f.read_text(encoding="utf-8-sig")):
            yield f.name, cols


def cmd_check_high(root, a):
    bad = [f"{f.name}: {c[0]} HIGH {c[4]}" for f, _, c in H.rows(root) if H.unresolved(c)]
    for b in bad:
        print("UNRESOLVED HIGH: " + b)
    print(f"{len(bad)} unresolved HIGH finding(s)")
    sys.exit(1 if bad else 0)


def cmd_review_session(root, a):
    try:
        sys.exit(R.cmd_review_session(root, a))
    except R.ReviewError as e:
        die(str(e))


def cmd_check_reviewed(root, a):
    ok, msg = R.check_reviewed(root, a.unit)
    print(msg)
    sys.exit(0 if ok else 1)


def cmd_rollback(root, a):
    state = L.load_state(root)
    kind, key, entry = must_unit(state, a.unit)
    uid = L.unit_id(key)
    cps = [c for c in RC.list_checkpoints(root, uid) if c["name"].startswith("run-")]
    if a.run:
        cps = [c for c in cps if c["name"] == f"run-{a.run}"]
    if not cps:
        die(f"no checkpoint for {uid}" + (f" run {a.run}" if a.run else "") + " (checkpoints are taken by `af.py begin`).")
    cp = cps[-1]
    files = list(cp["files"].keys())
    if not a.yes:
        print(f"would restore {len(files)} file(s) of {uid} to {cp['name']} ({cp['ts']}): {', '.join(files)}")
        print("re-run with --yes to do it (a pre-rollback checkpoint is saved first).")
        return
    pre = RC.checkpoint(root, uid, "pre-rollback-" + L.now_iso().replace(":", "").replace(".", ""), files,
                        entry.get("status"))
    _, changed = RC.restore(root, uid, cp["name"])
    lock = lock_path(root)
    if lock.exists() and L.read_json(lock).get("unit") == uid:
        lock.unlink()
    before, now_st = cp.get("statusBefore"), entry.get("status")
    if before and now_st != before and now_st == "IMPLEMENTED":
        entry["status"] = before
        state[kind][key] = entry
        L.save_state(root, state)
        L.set_doc_status(root, entry, before)
        L.record_transition(root, uid, now_st, before, L.actor(), via="rollback", checkpoint=cp["name"])
    L.audit(root, "rollback", unit=uid, to=cp["name"], saved=pre["name"], files=changed)
    print(f"{uid}: restored to {cp['name']}: " + (", ".join(changed) or "no files"))
    print(f"undo: `af.py rollback {uid}` cannot undo itself; the previous state is in checkpoint {pre['name']} "
          f"(.atomforge/checkpoints/{uid}/{pre['name']}/files/).")


def cmd_unblock(root, a):
    name, tty = human(root)
    state = L.load_state(root)
    kind, key, entry = must_unit(state, a.unit)
    uid = L.unit_id(key)
    if entry.get("status") != "BLOCKED":
        die(f"{uid} is {entry.get('status')}, not BLOCKED.")
    back = entry.get("blockedFrom") or ("READY" if kind == "atoms" else "DRAFT")
    if ask(tty, f"Type {uid} to unblock it (back to {back}) as {name}: ") != uid:
        die("not confirmed; nothing changed.")
    entry["status"] = back
    entry.pop("blockedFrom", None)
    state[kind][key] = entry
    L.save_state(root, state)
    L.set_doc_status(root, entry, back)
    L.record_transition(root, uid, "BLOCKED", back, f"user:{name}", via="unblock", reason=a.reason)
    L.audit(root, "unblock", unit=uid, by=name, reason=a.reason, to=back)
    print(f"{uid} -> {back} (iteration count reset)")


def cmd_repair(root, a):
    """Human picks which side wins when state.json and the doc's Status line disagree."""
    name, tty = human(root)
    state = L.load_state(root)
    kind, key, entry = must_unit(state, a.unit)
    uid = L.unit_id(key)
    doc = (L.header(L.doc_text(root, entry), "Status") or "").split()
    doc_st = doc[0].upper() if doc else None
    st = entry.get("status")
    if doc_st == st:
        die(f"{uid}: state.json and the doc agree ({st}); nothing to repair.")
    allowed = L.ATOM_STATUSES if kind == "atoms" else L.FINDING_STATUSES
    target = doc_st if a.use == "doc" else st
    if target not in allowed:
        die(f"{target!r} is not a valid status; fix the doc by hand.")
    if ask(tty, f"{uid}: state.json={st}, doc={doc_st}. Type {uid} to set both to {target} as {name}: ") != uid:
        die("not confirmed; nothing changed.")
    entry["status"] = target
    state[kind][key] = entry
    L.save_state(root, state)
    L.set_doc_status(root, entry, target)
    L.record_transition(root, uid, st, target, f"user:{name}", via="repair", reason=a.reason, doc=doc_st)
    L.audit(root, "repair", unit=uid, by=name, state=st, doc=doc_st, to=target, reason=a.reason)
    print(f"{uid}: state.json and doc now {target}")


def cmd_gate(root, a):
    ok, msg = S.gate(root, a.command, a.unit)
    print(("OK: " if ok else "BLOCKED: ") + msg)
    sys.exit(0 if ok else 1)


def cmd_transition(root, a):
    try:
        uid, frm, to = S.do_transition(root, a.unit, a.to, a.reason)
    except S.StateError as e:
        die(str(e))
    print(f"{uid}: {frm} -> {to} (recorded in .atomforge/transitions.jsonl)")


def cmd_next_id(root, a):
    print(S.next_id(root, a.kind, True if a.branch_safe else None))


def cmd_rebuild(root, a):
    """Human-only: replace state.json with one derived from the docs (a backup is kept)."""
    new, notes = S.rebuild_state(root)
    for n in notes:
        print("  " + n)
    if a.preview:
        print(f"rebuild preview: {len(notes)} change(s); a human applies it with `af.py rebuild`.")
        return
    name, tty = human(root)
    if ask(tty, f"Type rebuild to replace state.json ({len(notes)} change(s)) as {name}: ") != "rebuild":
        die("not confirmed; nothing changed.")
    sp = root / ".atomforge" / "state.json"
    bak = sp.with_name(f"state.json.bak.{L.now_iso().replace(':', '').replace('.', '')}")
    bak.write_bytes(sp.read_bytes())
    L.save_state(root, new)
    L.audit(root, "rebuild", by=name, changes=len(notes), backup=bak.name)
    print(f"state.json rebuilt from the docs ({len(notes)} change(s)); backup {bak.name}")


def cmd_doctor(root, a):
    res = S.doctor(root)
    if a.json:
        print(json.dumps([{"level": l, "check": c, "message": m} for l, c, m in res], indent=2))
    else:
        for l, c, m in res:
            print(f"{l:5} {c}: {m}")
        n = sum(1 for l, _, _ in res if l == "ERROR")
        print(f"doctor: {n} error(s), {sum(1 for l, _, _ in res if l == 'WARN')} warning(s)")
    sys.exit(1 if any(l == "ERROR" for l, _, _ in res) else 0)


def cmd_context(root, a):
    try:
        items = S.context(root, a.unit)
    except S.StateError as e:
        die(str(e))
    if a.json:
        print(json.dumps(items, indent=2))
    else:
        for i in items:
            print(f"{i['path']}  — {i['why']}")


def cmd_status(root, a):
    if a.json:
        print(json.dumps(S.status_json(root), indent=2))
        return
    state = L.load_state(root)
    lock = lock_path(root)
    print("active: " + (json.dumps(L.read_json(lock)) if lock.exists() else "none"))
    for kind in ("atoms", "findings"):
        for key, e in (state.get(kind) or {}).items():
            level, why = L.risk(root, e)
            if e.get("status") == "REVIEWED" or (kind == "findings" and e.get("status") == "DRAFT"
                                                 and level == "high" and not e.get("approval")):
                print(f"awaiting human approval: {L.unit_id(key)} ({'; '.join(why)})")
    for f in sorted((root / "docs" / "guardrails").glob("*.md")):
        for gid, (st, stmt) in L.guardrail_rows(f.read_text(encoding="utf-8-sig")).items():
            if st.upper().startswith("PROPOSED"):
                print(f"proposed guardrail: {gid} ({f.name}): {stmt}")


# ---------------------------------------------------------------- human-only
class TTY:
    """/dev/tty with separate read and write handles: a terminal is not seekable, so a single
    "r+" text handle raises io.UnsupportedOperation (an OSError) on every real terminal."""

    def __init__(self):
        self._in = open("/dev/tty", "r", encoding="utf-8")
        self._out = open("/dev/tty", "w", encoding="utf-8")

    def write(self, s):
        self._out.write(s)

    def flush(self):
        self._out.flush()

    def readline(self):
        self._out.flush()
        return self._in.readline()


def human(root):
    """Return the approver name, or refuse when this is not a human at a terminal."""
    if os.environ.get("CLAUDECODE") or os.environ.get("CLAUDE_CODE_CHILD_SESSION"):
        die("approvals are human-only: run this in your own terminal, not through the agent.", 3)
    try:
        tty = TTY()
    except OSError:
        die("approvals need an interactive terminal (no /dev/tty): run it in your own terminal.", 3)
    name = (L.git(root, "config", "user.name").strip() or os.environ.get("USER")
            or os.environ.get("USERNAME") or "unknown")
    return name, tty


def ask(tty, prompt):
    tty.write(prompt)
    tty.flush()
    return tty.readline().strip()


def cmd_approve(root, a):
    name, tty = human(root)
    state = L.load_state(root)
    kind, key, entry = must_unit(state, a.unit)
    uid, st = L.unit_id(key), entry.get("status")
    level, why = L.risk(root, entry)
    tty.write(f"\n{uid} ({entry.get('file')}) status {st}, risk {level}\n")
    for w in why:
        tty.write(f"  - {w}\n")
    if kind == "atoms" and st not in ("DRAFT", "REVIEWED"):
        die(f"{uid} is {st}; approve applies to DRAFT/REVIEWED atoms.")
    if kind == "findings" and st not in ("DRAFT", "IMPLEMENTED"):
        die(f"{uid} is {st}; nothing to approve.")
    if ask(tty, f"Type {uid} to approve it as {name}: ") != uid:
        die("not confirmed; nothing changed.")
    reason = a.reason or ask(tty, "Reason / ticket (required): ")
    if not reason:
        die("a reason is required.")
    sha = L.doc_sha(root, entry)
    if kind == "atoms":
        L.record_transition(root, uid, st, "READY", f"user:{name}", via="approve", reason=reason)
        entry.update(status="READY", certifiedBy=name, approvedDocSha=sha)
        L.set_doc_status(root, entry, "READY")
        sha = L.doc_sha(root, entry)                       # hash after the Status line change
        entry["approvedDocSha"] = sha
    else:
        entry["approval"] = {"by": name, "ts": L.now_iso(), "docSha": sha, "reason": reason}
    state[kind][key] = entry
    L.save_state(root, state)
    L.audit(root, "approve", unit=uid, by=name, reason=reason, risk=level, docSha=sha, head=head(root))
    print(f"{uid} approved by {name}" + (" -> READY" if kind == "atoms" else ""))


def cmd_accept_risk(root, a):
    """Human: sign `WONT-FIX accepted-risk|deferred` on a review row, with reason and expiry."""
    name, tty = human(root)
    try:
        f, idx, cols = H.find_row(root, a.fid, a.file)
        exp = H.valid_date(a.expires)
    except ValueError as e:
        die(str(e))
    if not a.reason or not a.reason.strip():
        die("--reason is required (what makes this risk acceptable, or the ticket).")
    reason = H.clean_reason(a.reason)
    sec = H.is_security(cols) and "HIGH" in (cols[1].upper(), H.effective_severity(cols))
    tty.write(f"\n{f.name} {cols[0]} [{cols[1]}] {cols[2]}\n  status now: {cols[4]}\n"
              f"  new: WONT-FIX {a.kind}: {reason}, expires {exp}"
              + (" (security: a second approver is required)" if sec else "") + "\n")
    if ask(tty, f"Type {cols[0]} to accept this risk as {name}: ") != cols[0]:
        die("not confirmed; nothing changed.")
    sig = f"[by {name}; expires {exp}" + ("; PENDING second approver]" if sec else "]")
    cols[4] = f"WONT-FIX {a.kind}: {reason} {sig}"
    while len(cols) < 8:
        cols.append("")
    cols[6] = cols[6] or "TP"
    H.write_row(f, idx, cols)
    L.audit(root, "accept-risk", unit=cols[0], file=f.name, by=name, reason=reason, expires=exp,
            kind=a.kind, severity=cols[1], security=bool(sec), head=head(root))
    print(f"{cols[0]} {a.kind} by {name} until {exp}"
          + ("; waiting for `af.py second-approve " + cols[0] + "` by another person" if sec else ""))


def cmd_second_approve(root, a):
    name, tty = human(root)
    try:
        f, idx, cols = H.find_row(root, a.fid, a.file)
    except ValueError as e:
        die(str(e))
    acc = H.acceptance(cols[4])
    if not acc or not acc["pending"]:
        die(f"{cols[0]} is not waiting for a second approver.")
    if acc["by"].casefold() == name.casefold():
        die(f"{name} signed the first approval; the second approver must be a different person.")
    tty.write(f"\n{f.name} {cols[0]} [{cols[1]}] {cols[2]}\n  {cols[4]}\n")
    if ask(tty, f"Type {cols[0]} to co-sign as {name}: ") != cols[0]:
        die("not confirmed; nothing changed.")
    cols[4] = cols[4].replace("; PENDING second approver]", f"; 2nd {name}]")
    H.write_row(f, idx, cols)
    L.audit(root, "second-approve", unit=cols[0], file=f.name, by=name, first=acc["by"],
            expires=acc["expires"], head=head(root))
    print(f"{cols[0]} co-signed by {name} (first: {acc['by']})")


def cmd_override(root, a):
    """Record a READY override (H5): who, why, when, until when. Agent-usable: the record says
    `agent` when the agent ran it on the user's chat answer, `user:<name>` from a terminal."""
    state = L.load_state(root)
    t = a.target
    if not (a.reason or "").strip():
        die("--reason is required.")
    try:
        exp = H.valid_date(a.expires)
    except ValueError as e:
        die(str(e))
    kind, key, entry = L.find_unit(state, t)
    if key:
        level, why = L.risk(root, entry)
        if kind == "atoms" and level == "high":
            die(f"{t} is high-risk ({'; '.join(why)}): no override; the user runs `af.py approve {t}`.")
    elif not (t in ("srs", "design", "dbSchema") and state.get(t)) and t not in (state.get("prds") or {}) \
            and t not in (state.get("plans") or {}):
        die(f"{t} is not a document in state.json (srs, design, dbSchema, prd-NN, phase-NN, atom-NN, finding-NN).")
    rec = {"by": L.actor(), "reason": a.reason.strip(), "ts": L.now_iso(), "expires": exp}
    state.setdefault("overrides", {})[t] = rec
    L.save_state(root, state)
    L.audit(root, "override", unit=t, **rec)
    print(f"READY override for {t} recorded ({rec['by']}, until {exp}). Now mark it READY.")


def cmd_prune(root, a):
    """Retention: delete local evidence, snapshots, checkpoints and backups older than N days.
    Preview by default (agent-usable); --yes is human-only. Never the audit logs."""
    state = L.load_state(root)
    days = a.older_than if a.older_than is not None else (state.get("retention") or {}).get("days")
    if not isinstance(days, int) or days < 1:
        die("no retention period: pass --older-than DAYS or set state.json retention.days. "
            "The period is a compliance decision (agent logs and code snapshots); ask them first.")
    items = RC.prune_plan(root, days)
    total = sum(i["bytes"] for i in items)
    print(f"{len(items)} item(s) older than {days} day(s), {total} bytes:")
    for i in items:
        print(f"  {i['kind']:11} {i['path']}" + (f"  (+ {i['ref']})" if i.get("ref") else ""))
    if not a.yes:
        print("preview only; nothing deleted. The user runs it with --yes in their own terminal. "
              "Never pruned: audit.jsonl, transitions.jsonl, events.jsonl, review files, open units.")
        return
    name, tty = human(root)
    if not items:
        return
    if ask(tty, f"Type prune to delete these {len(items)} item(s) as {name}: ") != "prune":
        die("not confirmed; nothing deleted.")
    RC.prune_apply(root, items, f"user:{name}")
    L.audit(root, "prune", unit="-", by=name, days=days, count=len(items), bytes=total,
            kinds=sorted({i["kind"] for i in items}))
    print(f"pruned {len(items)} item(s); paths listed in .atomforge/metrics/pruned.jsonl")


def cmd_scan(root, a):
    """Run the installed security scanners on the unit's files; record hits as review rows."""
    state = L.load_state(root)
    kind, key, entry = must_unit(state, a.unit)
    uid = L.unit_id(key)
    files = SEC.unit_files(root, entry)
    found, notes = SEC.scan_findings(root, files)
    for n in notes:
        print(n)
    rel, added = SEC.record(root, entry, uid, found)
    high = sum(1 for f in found if f["severity"] == "HIGH")
    L.audit(root, "scan", unit=uid, files=len(files), findings=len(found), added=added, high=high,
            tools=[n.split(":")[0] for n in notes if "not installed" not in n])
    print(f"{uid}: {len(found)} scanner finding(s), {added} new row(s) in {rel}; {high} HIGH")
    sys.exit(1 if high else 0)


def cmd_test_quality(root, a):
    state = L.load_state(root)
    must_unit(state, a.unit)
    res = TQ.check(root, a.unit)
    for lvl, msg in res:
        print(f"{lvl:4} {msg}")
    fails = sum(1 for l, _ in res if l == "FAIL")
    L.audit(root, "test-quality", unit=a.unit, fails=fails,
            checks=[m.split(":")[0][:60] for l, m in res if l == "FAIL"])
    sys.exit(1 if fails else 0)


def cmd_pr_body(root, a):
    try:
        print(PR.pr_body(root, a.units, a.base))
    except ValueError as e:
        die(str(e))


def cmd_mark_merged(root, a):
    """CI (or a human) after a merge: COMMITTED → MERGED when the unit's commit is on the branch."""
    if os.environ.get("CLAUDECODE") or os.environ.get("CLAUDE_CODE_CHILD_SESSION"):
        die("MERGED is set by CI after the merge (or by a human), not by the agent.", 3)
    branch = a.branch or "HEAD"
    if L.git(root, "rev-parse", "--verify", "--quiet", branch).strip() == "":
        die(f"unknown branch/ref {branch}")
    state = L.load_state(root)
    targets = []
    for kind in ("atoms", "findings"):
        for key, e in (state.get(kind) or {}).items():
            uid = L.unit_id(key)
            if (a.all or uid in a.units) and e.get("status") == "COMMITTED":
                targets.append((kind, key, e, uid))
    if not a.all:
        for u in a.units:
            if not any(t[3] == u for t in targets):
                print(f"{u}: not COMMITTED; skipped")
    by = "ci" if os.environ.get("CI") else L.actor()
    n = 0
    for kind, key, e, uid in targets:
        sha = PR.merged(root, uid, branch)
        if not sha:
            print(f"{uid}: no [{uid}] commit on {branch} yet; stays COMMITTED")
            continue
        e["status"] = "MERGED"
        state[kind][key] = e
        L.save_state(root, state)
        L.set_doc_status(root, e, "MERGED")
        L.record_transition(root, uid, "COMMITTED", "MERGED", by, via="mark-merged", sha=sha[:12], branch=branch)
        L.audit(root, "mark-merged", unit=uid, by=by, sha=sha[:12], branch=branch)
        print(f"{uid}: MERGED ({sha[:12]} on {branch})")
        n += 1
    print(f"{n} unit(s) marked MERGED")


def cmd_deps_check(root, a):
    ok, problems, deps = SEC.deps_check(root, a.unit, base=a.base)
    for p in problems:
        print("DEPENDENCY: " + p)
    print(f"{len(deps)} new or changed dependenc{'y' if len(deps) == 1 else 'ies'}; "
          f"{len(problems)} problem(s)")
    sys.exit(0 if ok else 1)


def cmd_approve_dep(root, a):
    """Human: approve one dependency version (pinned), recording license and reason."""
    name, tty = human(root)
    if "@" not in a.ident.lstrip("@"):
        die("give name@version, e.g. left-pad@1.3.0")
    dep, _, ver = a.ident.rpartition("@")
    state = L.load_state(root)
    allowed, _ = SEC.policy(state)
    found = [d for d in SEC.new_deps(root, L.git(root, "rev-parse", "HEAD").strip() or None)
             if d["name"] == dep] or [{"eco": "npm" if (root / "package.json").exists() else "pypi",
                                       "spec": ver, "version": ver}]
    d = found[0]
    if d.get("version") and d["version"] != ver:
        die(f"{dep} is {d['spec']} in {d.get('manifest', 'the manifest')}, not {ver}.")
    if not SEC.pinned(d["eco"], d.get("spec", ver)):
        die(f"{dep} is not pinned ({d.get('spec')}); pin an exact version first.")
    lic = a.license or SEC.license_of(root, d["eco"], dep)
    if not lic:
        die(f"license of {dep} cannot be read locally; pass --license <SPDX id> after checking it.")
    if lic not in allowed and not a.license_exception:
        die(f"license {lic} is not in the allowed licenses ({', '.join(allowed)}). Get legal's "
            "decision, then re-run with --license-exception and their ticket in --reason.")
    if not (a.reason or "").strip():
        die("--reason is required.")
    tty.write(f"\n{a.ident}  license {lic}{' (EXCEPTION)' if lic not in allowed else ''}\n  reason: {a.reason}\n")
    if ask(tty, f"Type {a.ident} to approve it as {name}: ") != a.ident:
        die("not confirmed; nothing changed.")
    rec = {"by": name, "ts": L.now_iso(), "license": lic, "reason": H.clean_reason(a.reason),
           "licenseException": lic not in allowed}
    state = L.load_state(root)
    state.setdefault("dependencyPolicy", {}).setdefault("approved", {})[a.ident] = rec
    L.save_state(root, state)
    L.audit(root, "approve-dep", unit=a.ident, **rec)
    print(f"{a.ident} approved by {name} (license {lic})")


def guardrail_files(root):
    return sorted((root / "docs" / "guardrails").glob("*.md"))


def set_guardrail_status(root, gid, new_status):
    for f in guardrail_files(root):
        lines = f.read_text(encoding="utf-8-sig").splitlines(keepends=True)
        for i, line in enumerate(lines):
            s = line.strip()
            if s.startswith(f"| {gid} |"):
                cols = [c.strip() for c in s.strip("|").split("|")]
                old = cols[-1]
                cols[-1] = new_status
                lines[i] = "| " + " | ".join(cols) + " |\n"
                f.write_text("".join(lines), encoding="utf-8")
                return f, cols, old
    return None, None, None


def cmd_approve_guardrail(root, a):
    name, tty = human(root)
    for gid in a.ids:
        f, old = None, None
        for gf in guardrail_files(root):
            rows = L.guardrail_rows(gf.read_text(encoding="utf-8-sig"))
            if gid in rows:
                f, (old, stmt) = gf, rows[gid]
        if not f:
            die(f"{gid} not found under docs/guardrails/.")
        if not old.upper().startswith("PROPOSED"):
            die(f"{gid} is {old}; only PROPOSED rows can be approved.")
        tty.write(f"\n{gid} ({f.name}): {stmt}\n")
        regulatory = bool(REGULATORY.search(stmt)) or \
            L.COMPLIANCE_OWNER in f.read_text(encoding="utf-8-sig")       # org pack: every row
        if regulatory and not a.compliance_signoff:
            die(f"{gid} reads as a regulatory rule (needs-compliance-review). Re-run with "
                "--compliance-signoff '<reviewer / ticket>' once legal/compliance has signed off.")
        if ask(tty, f"Type {gid} to make it ACTIVE as {name}: ") != gid:
            die("not confirmed; nothing changed.")
        set_guardrail_status(root, gid, "ACTIVE")
        L.audit(root, "approve-guardrail", unit=gid, by=name, file=f.name,
                complianceSignoff=a.compliance_signoff if regulatory else None)
        print(f"{gid} -> ACTIVE")


def cmd_retire_guardrail(root, a):
    name, tty = human(root)
    for gid in a.ids:
        if ask(tty, f"Type {gid} to retire it as {name}: ") != gid:
            die("not confirmed; nothing changed.")
        f, _, old = set_guardrail_status(root, gid, f"SUPERSEDED {L.now_iso()[:10]}")
        if not f:
            die(f"{gid} not found under docs/guardrails/.")
        L.audit(root, "retire-guardrail", unit=gid, by=name, was=old, reason=a.reason)
        print(f"{gid} -> SUPERSEDED")


def main():
    ap = argparse.ArgumentParser(prog="af.py", description=__doc__.split("\n")[0])
    ap.add_argument("--root", help="project root (default: auto-detect)")
    sub = ap.add_subparsers(dest="cmd", required=True)
    for n in ("begin", "end", "abort", "risk"):
        sub.add_parser(n).add_argument("unit")
    sub.add_parser("check-high")
    p = sub.add_parser("review-session", help="fresh-session Review Agent")
    p.add_argument("unit", nargs="?")
    p.add_argument("--pre", action="store_true", help="pre-implement review (before coding)")
    p.add_argument("--topic", help="review an area instead of a unit")
    p.add_argument("--paths", nargs="+", help="globs for --topic (e.g. 'src/payments/**')")
    p.add_argument("--from", dest="from_sha", help="base commit (default: last review / begin)")
    p.add_argument("--model")
    p.add_argument("--max-turns", type=int)
    p.add_argument("--timeout", type=int, default=540, help="seconds (default 540)")
    p.add_argument("--scan", action="store_true", help="run installed dependency scanners")
    p.add_argument("--dry-run", action="store_true", help="print the package; no session, no record")
    p.add_argument("--usage-out", help="write cost/turns/models JSON here (eval harness)")
    sub.add_parser("check-reviewed").add_argument("unit")
    sub.add_parser("status").add_argument("--json", action="store_true")
    p = sub.add_parser("gate", help="exit 0/1: may <command> run now?")
    p.add_argument("command"); p.add_argument("unit", nargs="?")
    p = sub.add_parser("transition", help="the only way to change a unit's status")
    p.add_argument("unit"); p.add_argument("to"); p.add_argument("--reason")
    p = sub.add_parser("next-id"); p.add_argument("kind", choices=["atom", "finding", "prd", "adr"])
    p.add_argument("--branch-safe", action="store_true", help="atom-07.k3f9 style ids")
    p = sub.add_parser("rebuild", help="human-only: derive state.json from the docs")
    p.add_argument("--preview", action="store_true", help="show the changes only (agent-usable)")
    sub.add_parser("doctor").add_argument("--json", action="store_true")
    p = sub.add_parser("rollback", help="restore a unit's files to its begin checkpoint")
    p.add_argument("unit"); p.add_argument("--run", type=int); p.add_argument("--yes", action="store_true")
    p = sub.add_parser("unblock", help="human-only: clear BLOCKED")
    p.add_argument("unit"); p.add_argument("--reason", required=True)
    p = sub.add_parser("repair", help="human-only: settle a state/doc status mismatch")
    p.add_argument("unit"); p.add_argument("--use", choices=["doc", "state"], required=True)
    p.add_argument("--reason", required=True)
    p = sub.add_parser("context", help="minimal read-list for a unit")
    p.add_argument("unit"); p.add_argument("--json", action="store_true")
    p = sub.add_parser("approve"); p.add_argument("unit"); p.add_argument("--reason")
    p = sub.add_parser("approve-guardrail"); p.add_argument("ids", nargs="+")
    p.add_argument("--compliance-signoff")
    p = sub.add_parser("accept-risk", help="human-only: sign an accepted/deferred HIGH review finding")
    p.add_argument("fid"); p.add_argument("--file", help="review file name when the id is ambiguous")
    p.add_argument("--reason", required=True); p.add_argument("--expires", required=True, help="YYYY-MM-DD")
    p.add_argument("--kind", choices=["accepted-risk", "deferred"], default="accepted-risk")
    p = sub.add_parser("second-approve", help="human-only: co-sign a security accepted-risk")
    p.add_argument("fid"); p.add_argument("--file")
    p = sub.add_parser("override", help="record a READY override: who, why, until when")
    p.add_argument("target"); p.add_argument("--reason", required=True)
    p.add_argument("--expires", required=True, help="YYYY-MM-DD")
    p = sub.add_parser("prune", help="retention: preview (or, human-only, --yes delete) old local artefacts")
    p.add_argument("--older-than", type=int, help="days (default: state.json retention.days)")
    p.add_argument("--yes", action="store_true")
    sub.add_parser("scan", help="run installed security scanners on a unit's files").add_argument("unit")
    sub.add_parser("test-quality", help="test integrity, changed-line coverage, mutation").add_argument("unit")
    p = sub.add_parser("pr-body", help="PR description: traceability, risks, overrides, deps, gate")
    p.add_argument("units", nargs="+"); p.add_argument("--base", help="commit the PR branches from")
    p = sub.add_parser("mark-merged", help="CI/human: COMMITTED → MERGED once the commit is on --branch")
    p.add_argument("units", nargs="*"); p.add_argument("--all", action="store_true"); p.add_argument("--branch")
    dc = sub.add_parser("deps-check", help="new deps pinned, license allowed, approved?")
    dc.add_argument("unit", nargs="?")
    dc.add_argument("--base", help="compare to this git ref instead of the unit's start (CI)")
    p = sub.add_parser("approve-dep", help="human-only: approve name@version")
    p.add_argument("ident"); p.add_argument("--reason", required=True); p.add_argument("--license")
    p.add_argument("--license-exception", action="store_true")
    p = sub.add_parser("retire-guardrail"); p.add_argument("ids", nargs="+")
    p.add_argument("--reason", required=True)
    a = ap.parse_args()
    root = Path(a.root).resolve() if a.root else L.find_root()
    if a.cmd != "check-high" and not (root / ".atomforge" / "state.json").exists():
        die(f"no .atomforge/state.json under {root}; run setup first.")
    {"begin": cmd_begin, "end": cmd_end, "abort": cmd_abort, "risk": cmd_risk,
     "check-high": cmd_check_high, "status": cmd_status, "approve": cmd_approve,
     "review-session": cmd_review_session, "check-reviewed": cmd_check_reviewed,
     "gate": cmd_gate, "transition": cmd_transition, "next-id": cmd_next_id,
     "doctor": cmd_doctor, "context": cmd_context, "rollback": cmd_rollback,
     "unblock": cmd_unblock, "repair": cmd_repair, "rebuild": cmd_rebuild,
     "approve-guardrail": cmd_approve_guardrail, "accept-risk": cmd_accept_risk,
     "second-approve": cmd_second_approve, "override": cmd_override, "prune": cmd_prune,
     "scan": cmd_scan, "deps-check": cmd_deps_check, "approve-dep": cmd_approve_dep,
     "test-quality": cmd_test_quality, "pr-body": cmd_pr_body, "mark-merged": cmd_mark_merged,
     "retire-guardrail": cmd_retire_guardrail}[a.cmd](root, a)


if __name__ == "__main__":
    main()

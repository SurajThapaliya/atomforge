"""af_recover.py: failure recovery for `implement` (P1-9). Standard library only.

  checkpoint   at `af.py begin`: the unit's planned files exactly as they were (content, or
               "absent"), in .atomforge/checkpoints/<unit>/run-N/ (local, git-ignored,
               protected), plus a git ref refs/af/<unit>/run-N (`git stash create`, which
               does not touch the working tree; HEAD when the tree is clean)
  rollback     restore the unit's planned files to a checkpoint (always saving a
               "pre-rollback" checkpoint first), drop the lock, and put the unit back to the
               status it had before that run
  cap          `begin` refuses after `iterationCap` implement runs (default 5, with or without
               metrics): the unit goes BLOCKED until a human runs `af.py unblock`
"""
import json
import shutil
import subprocess
from pathlib import Path

import af_lib as L

CHECKPOINTS = ".atomforge/checkpoints/"
DEFAULT_CAP = 5


def cp_dir(root, uid, name):
    return Path(root) / CHECKPOINTS / uid / name


def checkpoint(root, uid, name, files, status_before):
    d = cp_dir(root, uid, name)
    shutil.rmtree(d, ignore_errors=True)
    (d / "files").mkdir(parents=True, exist_ok=True)
    present = {}
    for f in files:
        src = Path(root) / f
        if src.is_file():
            (d / "files" / f).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(src, d / "files" / f)
            present[f] = True
        else:
            present[f] = False
    sha = subprocess.run(["git", "-C", str(root), "stash", "create"], capture_output=True,
                         text=True).stdout.strip() or L.git(root, "rev-parse", "HEAD").strip()
    ref = f"refs/af/{uid}/{name}"
    if sha:
        subprocess.run(["git", "-C", str(root), "update-ref", ref, sha], capture_output=True)
    meta = {"unit": uid, "name": name, "ts": L.now_iso(), "files": present,
            "statusBefore": status_before, "ref": ref if sha else None, "sha": sha or None}
    (d / "checkpoint.json").write_text(json.dumps(meta, indent=2) + "\n", encoding="utf-8")
    return meta


def list_checkpoints(root, uid):
    base = Path(root) / CHECKPOINTS / uid
    out = []
    for d in sorted(base.glob("*/checkpoint.json")):
        try:
            out.append(json.loads(d.read_text(encoding="utf-8")))
        except (OSError, json.JSONDecodeError):
            pass
    return sorted(out, key=lambda m: m.get("ts", ""))


def restore(root, uid, name):
    d = cp_dir(root, uid, name)
    meta = json.loads((d / "checkpoint.json").read_text(encoding="utf-8"))
    changed = []
    for f, was_present in meta["files"].items():
        dst = Path(root) / f
        if was_present:
            dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(d / "files" / f, dst)
            changed.append(f)
        elif dst.exists():
            dst.unlink()
            changed.append(f"{f} (removed: did not exist before)")
    return meta, changed


def runs_since_unblock(root, uid):
    recs = L.read_audit(root)
    last = max((i for i, r in enumerate(recs) if r.get("action") == "unblock" and r.get("unit") == uid),
               default=-1)
    return sum(1 for r in recs[last + 1:] if r.get("action") == "begin" and r.get("unit") == uid)


def cap_of(state):
    return int(state.get("iterationCap") or (state.get("metrics") or {}).get("iterationCap")
               or DEFAULT_CAP)


# ---------------------------------------------------------------- retention (P1-12)
NEVER_PRUNE = (".atomforge/audit.jsonl", ".atomforge/transitions.jsonl",
               ".atomforge/metrics/events.jsonl", ".atomforge/metrics/pruned.jsonl")
DONE = ("COMMITTED", "MERGED")


def _age_days(p, now):
    return (now - p.stat().st_mtime) / 86400


def _ts_age_days(ts, now):
    import datetime as dt
    try:
        t = dt.datetime.fromisoformat(ts.replace("Z", "+00:00")).timestamp()
    except (AttributeError, ValueError):
        return 0
    return (now - t) / 86400


def prune_plan(root, days):
    """→ [{"kind", "path" (repo-relative), "bytes", "ref"?}] older than `days`. Never the audit
    logs, never the review docs, never checkpoints/review bases of units still in progress."""
    import time
    root = Path(root)
    now = time.time()
    state = L.load_state(root)
    status = {}
    for kind in ("atoms", "findings"):
        for key, e in (state.get(kind) or {}).items():
            status[L.unit_id(key)] = (e or {}).get("status")
    lock = root / ".atomforge" / "active.json"
    active = L.read_json(lock).get("unit") if lock.exists() else None

    def size(p):
        return sum(f.stat().st_size for f in p.rglob("*") if f.is_file()) if p.is_dir() else p.stat().st_size

    out = []
    evd = root / ".atomforge" / "metrics" / "evidence"
    if evd.is_dir():
        for f in sorted(evd.rglob("*")):
            rel = f.relative_to(root).as_posix()
            if f.is_file() and rel not in NEVER_PRUNE and _age_days(f, now) > days:
                out.append({"kind": "snapshot" if "/snapshots/" in rel else "evidence", "path": rel,
                            "bytes": f.stat().st_size})
    for base in (root, root / ".atomforge", root / ".claude"):
        if base.is_dir():
            for f in sorted(base.rglob("*.bak.*") if base != root else base.glob("*.bak.*")):
                rel = f.relative_to(root).as_posix()
                if f.is_file() and _age_days(f, now) > days and "/node_modules/" not in rel:
                    out.append({"kind": "backup", "path": rel, "bytes": f.stat().st_size})
    cps = root / CHECKPOINTS
    if cps.is_dir():
        for meta_f in sorted(cps.glob("*/*/checkpoint.json")):
            d = meta_f.parent
            uid = d.parent.name
            try:
                meta = json.loads(meta_f.read_text(encoding="utf-8"))
            except (OSError, json.JSONDecodeError):
                continue
            if uid == active or status.get(uid) not in DONE:
                continue
            if _ts_age_days(meta.get("ts", ""), now) > days:
                out.append({"kind": "checkpoint", "path": d.relative_to(root).as_posix(), "bytes": size(d),
                            "ref": f"refs/af/{uid}/{d.name}"})
    rb = root / L.REVIEW_BASE_DIR
    if rb.is_dir():
        for d in sorted(p for p in rb.iterdir() if p.is_dir()):
            if d.name != active and status.get(d.name) in DONE and _age_days(d, now) > days:
                out.append({"kind": "review-base", "path": d.relative_to(root).as_posix(), "bytes": size(d)})
    return out


def prune_apply(root, items, by):
    import shutil
    root = Path(root)
    log = root / ".atomforge" / "metrics" / "pruned.jsonl"
    log.parent.mkdir(parents=True, exist_ok=True)
    ts = L.now_iso()
    with log.open("a", encoding="utf-8") as fh:
        for it in items:
            p = root / it["path"]
            if p.is_dir():
                shutil.rmtree(p, ignore_errors=True)
            elif p.exists():
                p.unlink()
            if it.get("ref"):
                L.git(root, "update-ref", "-d", it["ref"])
            rel = it["path"]
            ev = rel.split(".atomforge/metrics/evidence/", 1)[1] if rel.startswith(".atomforge/metrics/evidence/") else None
            fh.write(json.dumps({"ts": ts, "by": by, "kind": it["kind"], "path": rel,
                                 **({"evidencePath": ev} if ev else {})}) + "\n")

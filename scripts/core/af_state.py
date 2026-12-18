"""af_state.py: the deterministic half of AtomForge (P1-2), used by af.py.

  gate <cmd> [unit]        exit 0/1 + reason: the Gate Matrix in code, so commands stop
                           re-deriving it from prose
  transition <unit> <to>   the only way to change a unit's status: checks the transition
                           table, writes state.json AND the doc's Status line, appends to
                           .atomforge/transitions.jsonl (always on)
  next-id <kind>           allocate atom / finding / prd / adr numbers (never reused)
  doctor [--json]          schema-validate state.json and reconcile it with the docs
  status --json            machine-readable status
  context <unit>           the minimal read-list for a unit

Standard library only.
"""
import json
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import af_lib as L  # noqa: E402

SCHEMA = Path(__file__).resolve().parent / "state.schema.json"
TYPES = {"object": dict, "array": list, "string": str, "integer": int, "number": (int, float),
         "boolean": bool, "null": type(None)}


class StateError(Exception):
    pass


# ---------------------------------------------------------------- schema (stdlib subset)
def validate(inst, schema, root_schema=None, path="$"):
    """→ [error strings]. Supports $ref (#/$defs/…), type, enum, required, properties,
    additionalProperties (bool), patternProperties, items, pattern, minimum."""
    root_schema = root_schema or schema
    if "$ref" in schema:
        ref = schema["$ref"].split("/")[-1]
        return validate(inst, root_schema["$defs"][ref], root_schema, path)
    errs = []
    if "enum" in schema and inst not in schema["enum"]:
        return [f"{path}: {inst!r} is not one of {schema['enum']}"]
    if "type" in schema:
        ts = schema["type"] if isinstance(schema["type"], list) else [schema["type"]]
        ok = any(isinstance(inst, TYPES[t]) and not (t in ("integer", "number") and isinstance(inst, bool))
                 for t in ts)
        if not ok:
            return [f"{path}: expected {'/'.join(ts)}, got {type(inst).__name__}"]
    if isinstance(inst, dict):
        for r in schema.get("required", []):
            if r not in inst:
                errs.append(f"{path}: missing required key '{r}'")
        props, pats = schema.get("properties", {}), schema.get("patternProperties", {})
        for k, v in inst.items():
            matched = False
            if k in props:
                errs += validate(v, props[k], root_schema, f"{path}.{k}")
                matched = True
            for pat, sub in pats.items():
                if re.search(pat, k):
                    errs += validate(v, sub, root_schema, f"{path}.{k}")
                    matched = True
            if not matched and schema.get("additionalProperties") is False:
                errs.append(f"{path}: unexpected key '{k}'")
    if isinstance(inst, list) and "items" in schema:
        for i, v in enumerate(inst):
            errs += validate(v, schema["items"], root_schema, f"{path}[{i}]")
    if isinstance(inst, str) and "pattern" in schema and not re.search(schema["pattern"], inst):
        errs.append(f"{path}: {inst!r} does not match /{schema['pattern']}/")
    if isinstance(inst, (int, float)) and not isinstance(inst, bool) and "minimum" in schema \
            and inst < schema["minimum"]:
        errs.append(f"{path}: {inst} < {schema['minimum']}")
    return errs


def schema_errors(state):
    try:
        schema = json.loads(SCHEMA.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as e:
        return [f"schema file unreadable: {e}"]
    return validate(state, schema)


# ---------------------------------------------------------------- transition
def do_transition(root, uid_arg, to, reason=None, by=None):
    """Validate and apply a status change. → (uid, from, to). Raises StateError."""
    state = L.load_state(root)
    kind, key, entry = L.find_unit(state, uid_arg)
    if not key:
        raise StateError(f"{uid_arg} not found in state.json (atoms/findings).")
    uid, frm = L.unit_id(key), entry.get("status")
    to = to.upper()
    allowed = L.ATOM_STATUSES if kind == "atoms" else L.FINDING_STATUSES
    if to not in allowed:
        raise StateError(f"{to} is not a {kind[:-1]} status ({' | '.join(allowed)}).")
    if frm == to:
        raise StateError(f"{uid} is already {to}.")
    ok, why = L.transition_ok(root, kind, uid, frm, to, entry)
    if not ok:
        raise StateError(why)
    entry["status"] = to
    state[kind][key] = entry
    L.save_state(root, state)
    L.set_doc_status(root, entry, to)
    L.record_transition(root, uid, frm, to, by or L.actor(), via="transition",
                        **({"reason": reason} if reason else {}))
    return uid, frm, to


# ---------------------------------------------------------------- next-id
def _max_num(names, prefix):
    nums = [int(m.group(1)) for n in names for m in [re.match(rf"{prefix}-(\d+)", n)] if m]
    return max(nums, default=0)


def next_id(root, kind, branch_safe=None):
    """Allocate the next number for atom | finding | prd | adr and advance the counter.
    branch-safe (flag, or state.json ids.branchSafe): atoms/findings get a random 4-char
    suffix (atom-07.k3f9) so two branches allocating the same number cannot collide."""
    state = L.load_state(root)
    if branch_safe is None:
        branch_safe = bool((state.get("ids") or {}).get("branchSafe"))
    docs = Path(root) / "docs"
    if kind == "adr":
        names = [p.name for p in (docs / "decisions").glob("ADR-*.md")]
        n = _max_num([x.replace("ADR", "adr") for x in names], "adr") + 1
        return f"ADR-{n:04d}"
    counter, coll, prefix, glob = {
        "atom": ("nextAtom", "atoms", "atom", "atoms/phase-*/atom-*.md"),
        "finding": ("nextFinding", "findings", "finding", "findings/finding-*.md"),
        "prd": ("nextPrd", "prds", "prd", "prd/prd-*.md"),
    }[kind]
    seen = list((state.get(coll) or {}).keys()) + [p.name for p in docs.glob(glob)]
    cur = state.get(counter) if isinstance(state.get(counter), int) else 1
    n = max(cur, _max_num(seen, prefix) + 1)  # never reuse
    state[counter] = n + 1
    L.save_state(root, state)
    uid = f"{prefix}-{n:02d}"
    if branch_safe and kind in ("atom", "finding"):
        import secrets
        uid += "." + "".join(secrets.choice("abcdefghjkmnpqrstuvwxyz23456789") for _ in range(4))
    L.audit(root, "next-id", unit=uid, counter=counter)
    return uid


# ---------------------------------------------------------------- doctor
def doctor(root):
    """→ [(level, check, message)]; level ∈ ERROR | WARN | INFO."""
    out = []
    try:
        state = L.load_state(root)
    except (OSError, json.JSONDecodeError) as err:
        return [("ERROR", "state", f".atomforge/state.json unreadable: {err}")]
    for msg in schema_errors(state):
        out.append(("ERROR", "schema", msg))
    man = Path(root) / ".atomforge" / "manifest.json"
    if man.exists():
        mv = L.read_json(man).get("version")
        if mv and state.get("version") != mv:
            out.append(("WARN", "version", f"state.json version {state.get('version')} ≠ installed {mv}"))
    seen_ids = {}
    for kind, prefix in (("atoms", "atom"), ("findings", "finding")):
        docs_glob = "docs/atoms/phase-*/atom-*.md" if kind == "atoms" else "docs/findings/finding-*.md"
        registered = set()
        for key, e in (state.get(kind) or {}).items():
            uid = L.unit_id(key)
            if uid in seen_ids:
                out.append(("ERROR", "duplicate-id", f"{uid} is registered twice ({seen_ids[uid]}, {key})"))
            seen_ids[uid] = key
            f = (e or {}).get("file")
            registered.add(f)
            if not f or not (Path(root) / f).exists():
                out.append(("ERROR", "missing-doc", f"{key}: file {f} does not exist"))
                continue
            doc_status = (L.header(L.doc_text(root, e), "Status") or "").split()[0:1]
            ds = doc_status[0].upper() if doc_status else None
            if ds != e.get("status"):
                out.append(("ERROR", "status-mismatch",
                            f"{key}: state.json says {e.get('status')}, the doc says {ds}. A human "
                            "decides which is right, then `af.py transition` (or edit the doc)."))
            if e.get("reviews") and not (Path(root) / e["reviews"]).exists():
                out.append(("WARN", "dangling-ref", f"{key}: reviews file {e['reviews']} does not exist"))
        for p in sorted(Path(root).glob(docs_glob)):
            rel = p.relative_to(root).as_posix()
            if rel not in registered:
                out.append(("WARN", "orphan-doc", f"{rel} is not registered in state.json.{kind}"))
        counter = "nextAtom" if kind == "atoms" else "nextFinding"
        mx = _max_num(list((state.get(kind) or {}).keys()), prefix)
        if isinstance(state.get(counter), int) and state[counter] <= mx:
            out.append(("ERROR", "counter", f"{counter}={state[counter]} but {prefix}-{mx:02d} exists "
                        "(numbers would be reused); `af.py next-id` repairs it on next use"))
    lock = Path(root) / ".atomforge" / "active.json"
    if lock.exists():
        cur = L.read_json(lock)
        _, k, e = L.find_unit(state, cur.get("unit") or "")
        if not k:
            out.append(("ERROR", "lock", f"active.json names {cur.get('unit')}, which is not registered; "
                        "`af.py abort` it"))
        else:
            out.append(("INFO", "lock", f"{cur.get('unit')} is in implement since {cur.get('ts')}"))
    cm = Path(root) / "CLAUDE.md"
    if cm.exists():
        t = cm.read_text(encoding="utf-8-sig")
        b, en = t.count("<!-- ATOMFORGE:BEGIN"), t.count("<!-- ATOMFORGE:END -->")
        if (b, en) != (1, 1) or t.find("<!-- ATOMFORGE:BEGIN") > t.find("<!-- ATOMFORGE:END -->"):
            out.append(("ERROR", "claude-md", f"CLAUDE.md has {b} BEGIN / {en} END markers (need 1/1, in order)"))
    st = Path(root) / ".claude" / "settings.json"
    if (Path(root) / ".claude").is_dir():
        if not st.exists() or "af_gate.py" not in st.read_text(encoding="utf-8-sig"):
            out.append(("WARN", "hook", "the PreToolUse gate hook is not installed in .claude/settings.json; "
                        "re-run setup"))
    if (state.get("gate") or {}).get("enabled") is False:
        out.append(("WARN", "hook", "the gate is switched off (state.json gate.enabled = false)"))
    for rel, problem in L.provenance(root):
        enforcing = rel.startswith(L.ENFORCING)
        out.append(("ERROR" if enforcing else "WARN", "provenance",
                    f"{rel} is locally {problem} (≠ manifest.json from setup)"
                    + ("; it enforces the gate or runs the reviewer: restore it by re-running setup"
                       if enforcing else "; re-run setup to restore, or keep it knowingly")))
    import af_hitl as H
    for x in H.expiring(root):
        out.append(("WARN", "hitl", f"{x['kind']} {x['id']} ({x['file']}): {x['state']}"
                    + (f" {x['expires']}" if x.get("expires") else "")
                    + "; a human re-accepts it (`af.py accept-risk` / `af.py override`) or it gets fixed"))
    return out


# ---------------------------------------------------------------- gate
def check_implement(root, state, uid_arg):
    """The implement gate without side effects. → (ok, message)."""
    kind, key, entry = L.find_unit(state, uid_arg)
    if not key:
        return False, f"{uid_arg} not found in state.json (atoms/findings)."
    uid, st = L.unit_id(key), entry.get("status")
    level, why = L.risk(root, entry)
    if kind == "atoms":
        reviews = (Path(root) / entry["reviews"]) if entry.get("reviews") else None
        approved = bool(reviews and reviews.exists() and
                        re.search(r"\|\s*APPROVED\s*\|", reviews.read_text(encoding="utf-8-sig")))
        if not (st == "READY" or (st in ("IMPLEMENTED", "VALIDATED") and approved)):
            return False, (f"implement needs atom READY (or IMPLEMENTED/VALIDATED with an APPROVED review "
                           f"finding); {uid} is {st}. Next: review-atom {uid}.")
        if level == "high" and not entry.get("certifiedBy"):
            return False, (f"{uid} is high-risk ({'; '.join(why)}) and has no human approval. "
                           f"A human runs `python3 .atomforge/scripts/af.py approve {uid}`.")
        if entry.get("approvedDocSha") and entry["approvedDocSha"] != L.doc_sha(root, entry):
            return False, (f"{uid}'s specification changed after it was approved by "
                           f"{entry.get('certifiedBy')} (Files, code or text; logs and Status do not "
                           "count). Re-run review-atom, then the human re-approves.")
    else:
        if st not in ("DRAFT", "IMPLEMENTED"):
            return False, f"implement needs finding DRAFT or IMPLEMENTED; {uid} is {st}."
        appr = entry.get("approval") or {}
        if level == "high":
            if not appr:
                return False, (f"{uid} is risk-tagged ({'; '.join(why)}). A human approves it first: "
                               f"`python3 .atomforge/scripts/af.py approve {uid}`.")
            if appr.get("docSha") != L.doc_sha(root, entry):
                return False, (f"{uid}'s specification changed after {appr.get('by')} approved it "
                               "(logs and Status do not count); the human re-approves.")
    if not L.planned_files(L.doc_text(root, entry)):
        return False, f"{uid} has no paths in its `## Files` table; fix the unit doc first."
    return True, f"{uid} may enter implement (risk {level})."


def unresolved_high(root):
    """HIGH rows that block validate/commit: OPEN/APPROVED, or accepted/deferred without a valid
    human signature (pending second approver, unsigned, or expired). See af_hitl."""
    import af_hitl as H
    return [f"{f.name}: {c[0]}" for f, _, c in H.rows(root) if H.unresolved(c)]


def gate(root, cmd, unit=None):
    """→ (ok, message). The Gate Matrix (master-instructions §4) in code."""
    import af_review as R
    state = L.load_state(root)
    doc_ok = lambda k: (state.get(k) or {}).get("status") == "READY"  # noqa: E731
    need_unit = {"review-atom", "implement", "review", "validate", "review-change", "commit", "create-atoms"}
    if cmd in need_unit and not unit:
        return False, f"`gate {cmd}` needs a unit (or a phase for create-atoms)."
    if cmd in ("initial-setup", "create-prd", "capture-design", "status"):
        return True, "setup complete."
    if cmd == "define-stack":
        return (True, "SRS READY.") if doc_ok("srs") else (False, "define-stack needs the SRS READY. Next: mark-ready srs.")
    if cmd == "create-plan":
        if not doc_ok("srs"):
            return False, "create-plan needs the SRS READY. Next: mark-ready srs."
        if not state.get("stack") or state.get("mode") not in ("tdd", "normal"):
            return False, "create-plan needs stack and mode. Next: define-stack."
        return True, "SRS READY, stack and mode set."
    if cmd == "create-atoms":
        m = re.match(r"phase-(\d+)", unit)
        hit = [(k, v) for k, v in (state.get("plans") or {}).items()
               if m and re.match(rf"phase-0*{int(m.group(1))}\b", k)]
        if not hit:
            return False, f"{unit} is not a registered plan. Next: create-plan."
        return (True, f"{hit[0][0]} READY.") if hit[0][1] == "READY" else \
            (False, f"{hit[0][0]} is {hit[0][1]}. Next: mark-ready {hit[0][0]}.")
    if cmd in ("metrics", "eval"):
        if not (state.get("metrics") or {}).get("enabled"):
            return False, f"{cmd} needs metrics enabled (re-run setup with --metrics)."
        if cmd == "eval" and not any((Path(root) / "evals" / "golden").glob("task-*")):
            return False, "eval needs a golden set with at least one task (evals/golden/task-*)."
        return True, "metrics enabled."
    kind, key, entry = L.find_unit(state, unit)
    if not key:
        return False, f"{unit} not found in state.json."
    uid, st = L.unit_id(key), entry.get("status")
    if cmd == "review-atom":
        return (True, f"{uid} exists.") if kind == "atoms" else (False, "review-atom is for atoms.")
    if cmd == "implement":
        return check_implement(root, state, unit)
    if cmd == "review":
        ok_st = ("IMPLEMENTED", "VALIDATED") if kind == "atoms" else ("IMPLEMENTED",)
        return (True, f"{uid} is {st}.") if st in ok_st else \
            (False, f"post-implement review needs {uid} {'/'.join(ok_st)}; it is {st} "
                    f"(use `af.py review-session {uid} --pre` before implement).")
    if cmd == "validate":
        if kind != "atoms" or st != "IMPLEMENTED":
            return False, f"validate needs an IMPLEMENTED atom; {uid} is {st}."
        import af_testq as TQ
        why = []
        ok, msg = R.check_reviewed(root, uid)
        if not ok:
            why.append(msg)
        high = unresolved_high(root)
        if high:
            why.append("unresolved HIGH review finding(s): " + ", ".join(high))
        fails = [m for l, m in TQ.check(root, uid) if l == "FAIL"]
        if fails:
            why.append("test quality: " + "; ".join(fails[:5]))
        return (True, f"{uid} IMPLEMENTED, reviewed, test quality met.") if not why else (False, " | ".join(why))
    if cmd == "review-change":
        good = (kind == "atoms" and st == "VALIDATED") or (kind == "findings" and st == "IMPLEMENTED")
        return True, (f"{uid} is {st}." if good else f"advisory: {uid} is {st} (review-change is runnable any time).")
    if cmd == "commit":
        good = (kind == "atoms" and st == "VALIDATED") or (kind == "findings" and st == "IMPLEMENTED")
        if not good:
            return False, f"commit needs atom VALIDATED or finding IMPLEMENTED; {uid} is {st}."
        import af_security as SEC
        why = []
        high = unresolved_high(root)
        if high:
            why.append("unresolved HIGH review finding(s): " + ", ".join(high))
        dok, problems, _ = SEC.deps_check(root, uid)
        if not dok:
            why.append("dependency policy: " + "; ".join(problems[:5])
                       + (f" (+{len(problems) - 5} more)" if len(problems) > 5 else ""))
        ok, msg = R.check_reviewed(root, uid)
        if not ok:
            why.append(msg)
        return (True, f"{uid} may be committed.") if not why else (False, " | ".join(why))
    return False, f"unknown command '{cmd}'."


# ---------------------------------------------------------------- status / context
def status_json(root):
    import af_hitl as H
    state = L.load_state(root)
    lock = Path(root) / ".atomforge" / "active.json"
    units = {}
    awaiting = []
    for kind in ("atoms", "findings"):
        for key, e in (state.get(kind) or {}).items():
            units.setdefault(e.get("status"), []).append(L.unit_id(key))
            level, why = L.risk(root, e)
            if e.get("status") == "REVIEWED" or (kind == "findings" and e.get("status") == "DRAFT"
                                                 and level == "high" and not e.get("approval")):
                awaiting.append({"unit": L.unit_id(key), "reasons": why})
    proposed = []
    for f in sorted((Path(root) / "docs" / "guardrails").glob("*.md")):
        for gid, (st, stmt) in L.guardrail_rows(f.read_text(encoding="utf-8-sig")).items():
            if st.upper().startswith("PROPOSED"):
                proposed.append({"id": gid, "file": f.name, "rule": stmt})
    return {
        "version": state.get("version"), "mode": state.get("mode"), "stack": state.get("stack"),
        "srs": (state.get("srs") or {}).get("status"), "design": (state.get("design") or {}).get("status"),
        "dbSchema": (state.get("dbSchema") or {}).get("status"), "plans": state.get("plans") or {},
        "active": L.read_json(lock) if lock.exists() else None,
        "unitsByStatus": units, "awaitingHumanApproval": awaiting,
        "proposedGuardrails": proposed, "unresolvedHigh": unresolved_high(root),
        "gateEnabled": (state.get("gate") or {}).get("enabled", True),
        "expiringAcceptances": H.expiring(root),
        "overrides": state.get("overrides") or {},
    }


PERSIST = re.compile(r"(^|/)(migrations?|models?|entities|repositor(y|ies)|schema|db|database|prisma)(/|\.|$)|\.sql$", re.I)
UI = (".tsx", ".jsx", ".vue", ".svelte", ".css", ".scss", ".html")


def context(root, unit):
    """→ [{"path", "why"}]: what to read for this unit, nothing more."""
    import af_review as R
    state = L.load_state(root)
    kind, key, entry = L.find_unit(state, unit)
    if not key:
        raise StateError(f"{unit} not found in state.json.")
    text = L.doc_text(root, entry)
    files = L.planned_files(text)
    out = [{"path": entry["file"], "why": "the unit document (full code and tests)"}]
    frs = sorted(set(re.findall(r"\b(?:FR|NFR)-\d+\b", text)))
    srs = (state.get("srs") or {}).get("file") or "docs/srs.md"
    if frs and (Path(root) / srs).exists():
        out.append({"path": srs, "why": "requirements " + ", ".join(frs)})
    if kind == "atoms" and entry.get("phase"):
        for p in sorted((Path(root) / "docs" / "plans").glob(f"{entry['phase']}*.md")):
            out.append({"path": p.relative_to(root).as_posix(), "why": "the phase plan"})
    langs = R.languages(Path(root), files, text, state)
    applied, _ = R.wanted_skills(Path(root), langs, files, R.manifests(Path(root)), state)
    for s in applied:
        out.append({"path": f".atomforge/skills/{s}.md", "why": "binding skill rules"})
    for f in sorted((Path(root) / "docs" / "guardrails").glob("*.md")):
        act = [g for g, (st, _) in L.guardrail_rows(f.read_text(encoding="utf-8-sig")).items()
               if st.upper().startswith("ACTIVE")]
        if act:
            out.append({"path": f.relative_to(root).as_posix(), "why": "ACTIVE guardrails " + ", ".join(act)})
    if (state.get("dbSchema") or {}).get("status") == "READY" and any(PERSIST.search(f) for f in files):
        out.append({"path": (state["dbSchema"].get("file") or "docs/db-schema.md"), "why": "touches persistence"})
    if (state.get("design") or {}).get("status") == "READY" and any(f.endswith(UI) for f in files):
        out.append({"path": (state["design"].get("file") or "docs/design/design-guide.md"), "why": "touches UI"})
    for rel in [entry.get("reviews")] + list(entry.get("topicReviews") or []):
        if rel and (Path(root) / rel).exists():
            out.append({"path": rel, "why": "review findings (APPROVED rows are the fix-cycle work)"})
    rel_atom = L.header(text, "Related Atom")
    if rel_atom and L.unit_id(rel_atom.split()[0]):
        _, ak, ae = L.find_unit(state, rel_atom.split()[0])
        if ak:
            out.append({"path": ae["file"], "why": f"Related Atom {L.unit_id(ak)}"})
    out += [{"path": f, "why": "planned file (exists)"} for f in files if (Path(root) / f).exists()]
    return out


# ---------------------------------------------------------------- rebuild (P1-8)
def _doc_status(text):
    v = (L.header(text, "Status") or "").split()
    return v[0].upper() if v else None


def rebuild_state(root):
    """Derive state.json from the documents. → (new_state, notes).

    Kept from the current state.json: everything that is not derivable from docs (mode,
    stack, testRunner, metrics, gate, review, ids, iterationCap, ...). Re-derived: atoms,
    findings, plans, prds, srs/design/dbSchema status, counters. Human approvals are NOT
    taken from documents: certifiedBy/approvedDocSha/approval are restored from the
    audit log (`approve` records), and a high-risk atom whose doc says READY or later without
    such a record is set to REVIEWED, so an edited Status line cannot fake an approval."""
    root = Path(root)
    try:
        old = L.load_state(root)
    except (OSError, json.JSONDecodeError):
        old = {"framework": "atomforge", "version": "0.0.0"}
    new = {k: v for k, v in old.items() if k not in ("atoms", "findings", "plans", "prds")}
    notes = []
    approvals = {}
    for r in L.read_audit(root):
        if r.get("action") == "approve" and r.get("unit"):
            approvals[r["unit"]] = r
    for kind, glob in (("atoms", "docs/atoms/phase-*/atom-*.md"), ("findings", "docs/findings/finding-*.md")):
        coll = {}
        for p in sorted(root.glob(glob)):
            key = p.stem
            uid = L.unit_id(key)
            if not uid:
                continue
            rel = p.relative_to(root).as_posix()
            text = p.read_text(encoding="utf-8-sig")
            st = _doc_status(text)
            prev = (old.get(kind) or {}).get(key) or {}
            e = {k: v for k, v in prev.items() if k not in ("status", "file", "certifiedBy",
                                                          "approvedDocSha", "approval")}
            e.update(status=st, file=rel)
            if kind == "atoms":
                e["phase"] = p.parent.name
            rv = L.header(text, "Reviews") or ""
            m = re.search(r"docs/atoms/reviews/[\w.-]+\.md", rv)
            if m and "reviews" not in e:
                e["reviews"] = m.group(0)
            ap = approvals.get(uid)
            if ap:
                if kind == "atoms":
                    e.update(certifiedBy=ap.get("by"), approvedDocSha=ap.get("docSha"))
                else:
                    e["approval"] = {"by": ap.get("by"), "ts": ap.get("ts"), "docSha": ap.get("docSha"),
                                     "reason": ap.get("reason")}
            entry_for_risk = {"file": rel}
            level, _ = L.risk(root, entry_for_risk)
            if kind == "atoms" and level == "high" and not ap and st in (
                    "READY", "IMPLEMENTED", "VALIDATED", "COMMITTED"):
                notes.append(f"{uid}: doc says {st} but no human approval is on record; set REVIEWED "
                             f"(a human runs `af.py approve {uid}`)")
                e["status"] = "REVIEWED"
            if st is None:
                notes.append(f"{rel}: no Status line; registered as DRAFT")
                e["status"] = "DRAFT"
            if prev and prev.get("status") != e["status"]:
                notes.append(f"{uid}: status {prev.get('status')} -> {e['status']} (from the doc)")
            if not prev:
                notes.append(f"{uid}: registered from {rel}")
            coll[key] = e
        for key in set(old.get(kind) or {}) - set(coll):
            notes.append(f"{key}: in state.json but its doc is gone; dropped")
        new[kind] = coll
    plans = {}
    for p in sorted((root / "docs" / "plans").glob("phase-*.md")):
        plans[p.stem] = _doc_status(p.read_text(encoding="utf-8-sig")) or "IN-PROGRESS"
    new["plans"] = plans
    prds = {}
    for p in sorted((root / "docs" / "prd").glob("prd-*.md")):
        prds[p.stem] = {"status": _doc_status(p.read_text(encoding="utf-8-sig")) or "IN-PROGRESS",
                        "file": p.relative_to(root).as_posix()}
    new["prds"] = prds
    for key, default in (("srs", "docs/srs.md"), ("design", "docs/design/design-guide.md"),
                         ("dbSchema", "docs/db-schema.md")):
        f = (old.get(key) or {}).get("file") or default
        if (root / f).exists():
            new[key] = {**(old.get(key) or {}), "file": f,
                        "status": _doc_status((root / f).read_text(encoding="utf-8-sig")) or "IN-PROGRESS"}
    for counter, kind, prefix in (("nextAtom", "atoms", "atom"), ("nextFinding", "findings", "finding"),
                                  ("nextPrd", "prds", "prd")):
        mx = _max_num(list(new.get(kind) or {}), prefix)
        cur = old.get(counter) if isinstance(old.get(counter), int) else 1
        new[counter] = max(cur, mx + 1)
    return new, notes

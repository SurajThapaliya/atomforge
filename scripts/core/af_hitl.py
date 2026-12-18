"""af_hitl.py: human-in-the-loop records (P1-13). Standard library only.

Review rows (docs/atoms/reviews/*.md, columns ID | Severity | Finding | Suggested fix | Status |
Found by | Label | Final severity):

  accepted risk   Status `WONT-FIX accepted-risk: <reason> [by <name>; expires <YYYY-MM-DD>]`.
                  On a HIGH row only `af.py accept-risk` (human) writes it; a HIGH *security*
                  row also needs `af.py second-approve` by a different person, until then the
                  marker reads `PENDING second approver`. MEDIUM/LOW rows may be recorded by
                  the agent (the user's answer) but must carry `expires <date>`.
  unresolved      HIGH and OPEN/APPROVED, or HIGH accepted-risk that is pending, unsigned or
                  expired: these block validate/commit (`check-high`).
  overrides       state.json `overrides[<doc>] = {by, reason, ts, expires}`, written by
                  `af.py override` (human) when a document is made READY despite failed checks.
"""
import datetime as dt
import re
from pathlib import Path

import af_lib as L

ACC = re.compile(r"accepted-risk", re.I)
HELD = re.compile(r"^\s*WONT-FIX\s+(accepted-risk|deferred):", re.I)
# Only a signature at the very END of the status counts (a reason cannot smuggle one in).
SIGNED = re.compile(r"\[by ([^;\]\[]+); expires ([^;\]\[]+?)(?:; (PENDING second approver|2nd ([^\]\[]+)))?\]\s*$")
RESOLVED = re.compile(r"^\s*(FIXED\b|WONT-FIX\s+invalid:)", re.I)


def parse_date(s):
    try:
        return dt.date.fromisoformat(str(s).strip())
    except ValueError:
        return None


def clean_reason(s):
    """A reason is free text inside a table cell: no pipes, brackets or newlines."""
    return re.sub(r"[|\[\]\r\n]+", " ", str(s or "")).strip()
EXPIRES = re.compile(r"expires (\d{4}-\d{2}-\d{2})")
SECURITY = re.compile(r"; security\)|\bA(0[1-9]|10)\b|\b(security|injection|xss|csrf|ssrf|auth[nz]?|authenticat|authoriz|"
                      r"secret|credential|password|token|encrypt|pii|npi|ssn|privilege)\b", re.I)


def today():
    return dt.date.today()


def effective_severity(cols):
    final = cols[7].upper() if len(cols) >= 8 else ""
    return final if final in ("HIGH", "MEDIUM", "LOW") else cols[1].upper()


def is_security(cols):
    return bool(SECURITY.search(cols[2] if len(cols) > 2 else ""))


def acceptance(status):
    """→ {"by", "expires", "pending", "second"} or None when the status carries no signature."""
    m = SIGNED.search(status)
    if not m:
        return None
    return {"by": m.group(1).strip(), "expires": m.group(2),
            "pending": m.group(3) == "PENDING second approver", "second": m.group(4)}


def is_high(cols):
    return cols[1].upper() == "HIGH" or effective_severity(cols) == "HIGH"


def unresolved(cols, on=None):
    """True when this row must block validate/commit. A HIGH row (by Severity OR Final severity:
    a downgrade does not count) is resolved only by FIXED, `WONT-FIX invalid: …`, or a
    `WONT-FIX accepted-risk|deferred: …` carrying a valid, complete, unexpired human signature.
    Anything else, including misspellings, stays unresolved (allow-list, fail closed)."""
    on = on or today()
    if not is_high(cols):
        return False
    st = cols[4]
    if RESOLVED.match(st):
        return False
    if HELD.match(st):
        a = acceptance(st)
        if not a or a["pending"]:
            return True
        d = parse_date(a["expires"])
        return d is None or d < on
    return True


def row_change_error(old, new):
    """Hook rule for an agent edit of one review row (old None = new row). → message or None."""
    if old is not None and is_high(old) and effective_severity(new) != "HIGH":
        return (f"{new[0]} is HIGH; lowering its severity is the user's decision with their name on "
                f"it: `af.py accept-risk {new[0]} …` (or mark it `WONT-FIX invalid:` if it was wrong).")
    if old is not None and old[4] == new[4]:
        return None
    st = new[4]
    if "[by " in st:
        return (f"{new[0]}: approver signatures (`[by …]`) are written only by `af.py accept-risk` / "
                "`af.py second-approve` in the user's own terminal.")
    high = new[1].upper() == "HIGH" or effective_severity(new) == "HIGH" or (old is not None and (
        old[1].upper() == "HIGH" or effective_severity(old) == "HIGH"))
    if high and HELD.search(st):
        return (f"{new[0]} is HIGH: accepting or deferring it is the user's decision with their name on it. "
                f"Ask the user to run `python3 .atomforge/scripts/af.py accept-risk {new[0]} --reason \"…\" "
                "--expires YYYY-MM-DD` in their own terminal (a security finding also needs "
                "`af.py second-approve` by a second person).")
    if ACC.search(st):
        m = EXPIRES.search(st)
        d = parse_date(m.group(1)) if m else None
        if d is None or d <= today() or d > today() + dt.timedelta(days=366):
            return (f"{new[0]}: an accepted risk needs a real end date within a year. Record the "
                    "user's answer as `WONT-FIX accepted-risk: <reason> expires YYYY-MM-DD`.")
    return None


def rows(root):
    """Yield (path, line_index, cols) for every review row."""
    for f in sorted((Path(root) / L.REVIEWS_DIR).glob("*.md")):
        for i, line in enumerate(f.read_text(encoding="utf-8-sig").splitlines()):
            s = line.strip()
            if s.startswith("| F-"):
                cols = [c.strip() for c in s.strip("|").split("|")]
                if len(cols) >= 5:
                    yield f, i, cols


def find_row(root, fid, file=None):
    hits = [(f, i, c) for f, i, c in rows(root) if c[0] == fid and (not file or f.name == Path(file).name)]
    if not hits:
        raise ValueError(f"review row {fid} not found" + (f" in {file}" if file else "") + ".")
    if len(hits) > 1:
        raise ValueError(f"{fid} exists in several review files ({', '.join(h[0].name for h in hits)}); pass --file.")
    return hits[0]


def write_row(path, idx, cols):
    lines = path.read_text(encoding="utf-8-sig").splitlines(keepends=True)
    while len(cols) < 8:
        cols.append("")
    lines[idx] = "| " + " | ".join(cols) + " |\n"
    path.write_text("".join(lines), encoding="utf-8")


def expiring(root, within_days=14, on=None):  # noqa: C901
    """Accepted risks and READY overrides that expired or expire soon. → [dict]"""
    on = on or today()
    soon = on + dt.timedelta(days=within_days)
    out = []
    for f, _, c in rows(root):
        if ACC.search(c[4]):
            m = EXPIRES.search(c[4])
            if not m:
                out.append({"kind": "accepted-risk", "id": c[0], "file": f.name, "expires": None,
                            "state": "no expiry recorded"})
                continue
            d = parse_date(m.group(1))
            if d is None:
                out.append({"kind": "accepted-risk", "id": c[0], "file": f.name, "expires": m.group(1),
                            "state": "INVALID date"})
            elif d <= soon:
                out.append({"kind": "accepted-risk", "id": c[0], "file": f.name, "expires": m.group(1),
                            "state": "EXPIRED" if d < on else "expires soon"})
    try:
        state = L.load_state(root)
    except OSError:
        state = {}
    for target, o in (state.get("overrides") or {}).items():
        exp = (o or {}).get("expires")
        d = parse_date(exp) if exp else None
        if exp and (d is None or d <= soon):
            out.append({"kind": "readyOverride", "id": target, "file": "state.json", "expires": exp,
                        "state": "INVALID date" if d is None else "EXPIRED" if d < on else "expires soon"})
    return out


def valid_date(s):
    try:
        d = dt.date.fromisoformat(s)
    except (TypeError, ValueError):
        raise ValueError(f"--expires must be YYYY-MM-DD, got {s!r}")
    if d <= today():
        raise ValueError("--expires must be in the future.")
    if d > today() + dt.timedelta(days=366):
        raise ValueError("--expires may be at most one year ahead; re-accept when it expires.")
    return d.isoformat()

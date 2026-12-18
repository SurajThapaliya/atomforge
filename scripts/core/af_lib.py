"""af_lib.py: shared helpers for the AtomForge gate scripts (af.py, af_gate.py).

Standard library only. Reads/writes only files under the project's .atomforge/ and docs/,
never application code. Installed to <project>/.atomforge/scripts/ by bootstrap.
"""
import datetime as _dt
import hashlib
import json
import os
import re
import subprocess
from pathlib import Path

# atom-07, or branch-safe atom-07.k3f9 (a 4-char suffix allocated per branch; part of the id)
UNIT_RE = re.compile(r"^(atom|finding)-\d+(?:\.[a-z0-9]{4})?")

# Paths the agent must never write through its tools. They change only via af.py, the
# metrics scripts, the harness hooks, or a human. Relative to the project root.
PROTECTED_PREFIXES = (
    ".atomforge/active.json",
    ".atomforge/audit.jsonl",
    ".atomforge/transitions.jsonl",
    ".atomforge/metrics/evidence/",
    ".atomforge/metrics/pruned.jsonl",
    ".atomforge/metrics/events.jsonl",
    ".atomforge/scripts/",
    ".atomforge/ci/",
    ".atomforge/commands/",
    ".atomforge/master-instructions.md",
    ".claude/settings.json",
    ".claude/settings.local.json",
    ".claude/agents/atom-reviewer.md",
    ".claude/agents/design-capture.md",
    ".atomforge/review-base/",
    ".atomforge/checkpoints/",
    ".atomforge/manifest.json",
)
REVIEWS_DIR = "docs/atoms/reviews/"
COMPLIANCE_OWNER = "atomforge:owner=compliance"   # marker: an org-owned guardrail file (P1-4)
# Framework files setup installs; manifest.json keeps a sha256 of each (P1-7).
MANAGED_DIRS = (".atomforge/blueprints", ".atomforge/ci", ".atomforge/commands", ".atomforge/scripts",
                ".atomforge/skills")
MANAGED_FILES = (".atomforge/master-instructions.md", ".claude/agents/atom-reviewer.md",
                 ".claude/agents/design-capture.md")
# A change here weakens enforcement or the reviewer: doctor reports it as an ERROR.
ENFORCING = (".atomforge/scripts/", ".atomforge/ci/", ".claude/agents/")
REVIEW_BASE_DIR = ".atomforge/review-base/"   # files as the last review session saw them (local)
# Writes here are framework/doc writes: allowed without an active unit.
FRAMEWORK_PREFIXES = ("docs/", ".atomforge/", ".claude/", "CLAUDE.md", ".gitignore")

ATOM_STATUSES = ("DRAFT", "REVIEWED", "READY", "IMPLEMENTED", "VALIDATED", "COMMITTED", "MERGED", "BLOCKED")
FINDING_STATUSES = ("DRAFT", "IMPLEMENTED", "COMMITTED", "MERGED", "BLOCKED")

# ---------------------------------------------------------------- risk heuristics
# A unit is high-risk when its doc declares Risk: high, lists any risk tag, or when one of
# these patterns matches its planned paths / code. Deliberately narrow: false "high" costs a
# human approval; false "low" lets the agent certify its own sensitive work.
RISK_PATH_PATTERNS = {
    "auth": r"(^|/)(auth|authn|authz|login|logout|session|sessions|permissions?|rbac|acl|oauth|sso|mfa|passwords?)(/|\.|_|-|$)",
    "crypto": r"(^|/)(crypto|encryption|encrypt|secrets?|kms|vault|certs?|keys?)(/|\.|_|-|$)",
    "migration": r"(^|/)(migrations?|migrate|flyway|liquibase)(/|\.|_|-|$)|(^|/)schema\.(sql|prisma|rb)$",
    "infra": r"(^|/)(\.github/|\.gitlab-ci|Jenkinsfile|Dockerfile|docker-compose|terraform/|k8s/|helm/|infra/)|\.tf$",
    "money": r"(^|/|_|-)(payments?|billing|invoices?|ledger|pricing|fees?|loans?|apr|interest|escrow)(/|\.|_|-|$)",
    "pii": r"(^|/|_|-)(pii|npi|ssn|borrowers?|applicants?|kyc|credit)(/|\.|_|-|$)",
}
RISK_TEXT_PATTERNS = {
    "auth": r"\bpassword\b|\bjwt\b|\bbcrypt\b|\bargon2\b",
    "pii": r"\bssn\b|social security|date of birth|\bdob\b",
    "crypto": r"\bencrypt|\bdecrypt|private key|\bapi[_-]?key\b|\bhmac\b",
    "migration": r"\b(drop|alter|truncate)\s+table\b",
}


def now_iso():
    return _dt.datetime.now(_dt.timezone.utc).isoformat(timespec="milliseconds").replace("+00:00", "Z")


def find_root(start=None):
    """Project root: $CLAUDE_PROJECT_DIR, else the nearest ancestor holding .atomforge/, else git top."""
    env = os.environ.get("CLAUDE_PROJECT_DIR")
    if env and (Path(env) / ".atomforge").is_dir():
        return Path(env).resolve()
    p = Path(start or os.getcwd()).resolve()
    for d in (p, *p.parents):
        if (d / ".atomforge").is_dir():
            return d
    top = git(p, "rev-parse", "--show-toplevel").strip()
    return Path(top).resolve() if top else p


def git(root, *args):
    r = subprocess.run(["git", "-C", str(root), *args], capture_output=True, text=True)
    return r.stdout if r.returncode == 0 else ""


def read_json(path):
    return json.loads(Path(path).read_text(encoding="utf-8-sig"))


def write_json_atomic(path, data):
    path = Path(path)
    tmp = path.with_name(path.name + ".tmp")
    tmp.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")
    os.replace(tmp, path)


def load_state(root):
    return read_json(Path(root) / ".atomforge" / "state.json")


def save_state(root, state):
    write_json_atomic(Path(root) / ".atomforge" / "state.json", state)


def unit_id(key):
    m = UNIT_RE.match(key or "")
    return m.group(0) if m else None


def find_unit(state, uid):
    """'atom-03' or 'atom-03-login' → (kind, key, entry) or (None, None, None)."""
    want = unit_id(uid)
    if not want:
        return None, None, None
    kind = "atoms" if want.startswith("atom-") else "findings"
    for key, entry in (state.get(kind) or {}).items():
        if unit_id(key) == want:
            return kind, key, entry
    return kind, None, None


def doc_text(root, entry):
    f = (entry or {}).get("file")
    p = Path(root) / f if f else None
    return p.read_text(encoding="utf-8-sig") if p and p.exists() else ""


# Lines/sections af.py maintains as links (review-session, review-change). They are left out of
# the approval hash so that recording a review does not invalidate a human approval.
# The approval hash covers the unit's specification only: not its Status line, `- Reviews:`
# links, log sections (Implementation/Review/Validation Log, written by implement and review)
# or `## Related Findings` backlinks. So a fix-cycle can re-check the approval, and recording
# a review does not invalidate it, while any change to Purpose/Files/code blocks does.
_LINK_LINE = re.compile(r"^-\s*(Reviews|Status):.*\n?", re.M)
_LINK_SECTIONS = re.compile(r"^##\s+([^\n]*\bLogs?\b[^\n]*|Related Findings)\s*$.*?(?=^##\s|\Z)",
                            re.M | re.S)


def approval_text(text):
    return _LINK_SECTIONS.sub("", _LINK_LINE.sub("", text)).rstrip() + "\n"


def doc_sha(root, entry):
    return hashlib.sha256(approval_text(doc_text(root, entry)).encode("utf-8")).hexdigest()[:16]


def header(text, field):
    m = re.search(rf"^-\s*{re.escape(field)}:\s*(.*)$", text, re.M)
    return m.group(1).strip() if m else None


def set_doc_status(root, entry, status):
    f = (entry or {}).get("file")
    p = Path(root) / f if f else None
    if not p or not p.exists():
        return False
    text = p.read_text(encoding="utf-8-sig")
    new, n = re.subn(r"^(-\s*Status:\s*).*$", rf"\g<1>{status}", text, count=1, flags=re.M)
    if n:
        p.write_text(new, encoding="utf-8")
    return bool(n)


def planned_files(text):
    """Paths from the unit doc's `## Files` table (first column, backticks stripped)."""
    m = re.search(r"^##\s+Files\s*$(.*?)(?=^##\s|\Z)", text, re.M | re.S)
    if not m:
        return []
    out = []
    for line in m.group(1).splitlines():
        line = line.strip()
        if not line.startswith("|") or re.match(r"^\|\s*-", line):
            continue
        cell = line.strip("|").split("|")[0].strip().strip("`").strip()
        if cell and cell.lower() != "path" and not cell.startswith("exact/path"):
            out.append(cell[2:] if cell.startswith("./") else cell)
    return out


def risk(root, entry):
    """→ ("low"|"high", [reasons]). Missing/invalid declaration counts as high (fail closed)."""
    text = doc_text(root, entry)
    reasons = []
    declared = (header(text, "Risk") or "").lower()
    if declared not in ("low", "high"):
        reasons.append("Risk not declared as low|high in the unit doc")
    elif declared == "high":
        reasons.append("declared Risk: high")
    tags = re.findall(r"[a-z-]+", (header(text, "Risk tags") or "").lower())
    if tags:
        reasons.append("risk tags: " + ", ".join(tags))
    for f in planned_files(text):
        for tag, pat in RISK_PATH_PATTERNS.items():
            if re.search(pat, f, re.I):
                reasons.append(f"{tag} (path {f})")
    code = "\n".join(re.findall(r"```.*?```", text, re.S))
    for tag, pat in RISK_TEXT_PATTERNS.items():
        if re.search(pat, code, re.I):
            reasons.append(f"{tag} (code mentions /{pat.split('|')[0]}/)")
    return ("high" if reasons else "low"), reasons


def transition_ok(root, kind, uid, a, b, entry):
    if b == "MERGED" or a == "MERGED":
        return False, (f"MERGED is set by CI after the merge (`af.py mark-merged`, the atomforge-merged workflow), never by the agent; {uid} stays {a}.")
    if b == "BLOCKED":
        return False, (f"BLOCKED is set by `af.py begin` when {uid} reaches the iteration cap, "
                       "not by hand.")
    if a == "BLOCKED":
        return False, (f"{uid} is BLOCKED (iteration cap reached); a human runs "
                       f"`python3 .atomforge/scripts/af.py unblock {uid} --reason ...`.")
    if kind == "atoms":
        if a is None:
            return b == "DRAFT", "new atoms start as DRAFT"
        free = {("DRAFT", "REVIEWED"), ("REVIEWED", "DRAFT"), ("READY", "DRAFT"),
                ("READY", "REVIEWED")}
        if (a, b) in free:
            return True, ""
        if (a, b) == ("IMPLEMENTED", "VALIDATED"):
            import af_state as S                  # the Gate Matrix decides (P1-5)
            return S.gate(root, "validate", uid)
        if (a, b) == ("DRAFT", "READY"):
            level, why = risk(root, entry)
            if level == "low":
                return True, ""
            return False, (f"{uid} is high-risk ({'; '.join(why)}). Set it REVIEWED; a human "
                           f"approves it with `python3 .atomforge/scripts/af.py approve {uid}` "
                           "in their own terminal.")
        if b == "READY":
            return False, f"only a human makes {uid} READY from {a}: `af.py approve {uid}`."
        if b == "IMPLEMENTED":
            return False, f"IMPLEMENTED is set by `python3 .atomforge/scripts/af.py end {uid}`, not by hand."
        if (a, b) == ("VALIDATED", "COMMITTED"):
            return commit_ok(root, uid)
        return False, f"atom transition {a} -> {b} is not allowed."
    # findings
    if a is None:
        return b == "DRAFT", "new findings start as DRAFT"
    if b == "IMPLEMENTED":
        return False, f"IMPLEMENTED is set by `python3 .atomforge/scripts/af.py end {uid}`, not by hand."
    if (a, b) == ("IMPLEMENTED", "COMMITTED"):
        return commit_ok(root, uid)
    return False, f"finding transition {a} -> {b} is not allowed."


def actor():
    """Who is acting: "agent" inside Claude Code, else "user:<git name>"."""
    if os.environ.get("CLAUDECODE") or os.environ.get("CLAUDE_CODE_CHILD_SESSION"):
        return "agent"
    name = subprocess.run(["git", "config", "user.name"], capture_output=True, text=True).stdout.strip()
    return "user:" + (name or os.environ.get("USER") or os.environ.get("USERNAME") or "unknown")


def record_transition(root, uid, frm, to, by, **extra):
    """Append-only status history, always on (not a metrics feature)."""
    rec = {"ts": now_iso(), "unit": uid, "from": frm, "to": to, "actor": by,
           "sha": git(root, "rev-parse", "--short", "HEAD").strip() or None, **extra}
    p = Path(root) / ".atomforge" / "transitions.jsonl"
    with open(p, "a", encoding="utf-8") as f:
        f.write(json.dumps(rec, separators=(",", ":")) + "\n")
    return rec


def audit(root, action, **fields):
    rec = {"ts": now_iso(), "action": action, **fields}
    p = Path(root) / ".atomforge" / "audit.jsonl"
    with open(p, "a", encoding="utf-8") as f:
        f.write(json.dumps(rec, separators=(",", ":")) + "\n")
    return rec


def read_audit(root):
    p = Path(root) / ".atomforge" / "audit.jsonl"
    if not p.exists():
        return []
    out = []
    for line in p.read_text(encoding="utf-8").splitlines():
        try:
            out.append(json.loads(line))
        except json.JSONDecodeError:
            pass
    return out


def commit_ok(root, uid):
    """COMMITTED needs the Gate Matrix `commit` row to pass AND a [uid] commit to exist."""
    import af_state as S
    ok, msg = S.gate(root, "commit", uid)
    if not ok:
        return False, f"the commit gate fails: {msg}"
    if not has_unit_commit(root, uid):
        return False, f"no commit with [{uid}] in its subject yet; commit first, then set COMMITTED."
    return True, ""


def has_unit_commit(root, uid):
    subjects = git(root, "log", "-500", "--format=%s")
    return f"[{uid}]" in subjects


def review_rows(text):
    """[(cols)] for `| F-… |` finding rows in a review file (cols stripped, ID first)."""
    out = []
    for line in text.splitlines():
        s = line.strip()
        if s.startswith("| F-"):
            cols = [c.strip() for c in s.strip("|").split("|")]
            if len(cols) >= 5:
                out.append(cols)
    return out


def source_fingerprint(root):
    """sha256 over every tracked or untracked (not ignored) non-framework file: the code a
    review saw. Reads files only; writes nothing to .git."""
    out = subprocess.run(["git", "-C", str(root), "ls-files", "-z", "-co", "--exclude-standard"],
                         capture_output=True).stdout.decode("utf-8", "replace")
    h = hashlib.sha256()
    for rel in sorted(set(filter(None, out.split("\0")))):
        if rel.startswith(FRAMEWORK_PREFIXES) or ".bak." in rel:
            continue
        f = Path(root) / rel
        h.update(rel.encode() + b"\0")
        h.update(hashlib.sha256(f.read_bytes()).digest() if f.is_file() else b"<deleted>")
    return h.hexdigest()[:16]


def _plain(cell):
    """Cell text without markdown emphasis/code markup: `**ACTIVE**` → `ACTIVE`."""
    return re.sub(r"[*_`~]", "", cell).strip()


def guardrail_list(text):
    """[(id, status, statement)] in file order, duplicates kept, markup stripped."""
    out = []
    for line in text.splitlines():
        s = line.strip()
        if not s.startswith("|"):
            continue
        cols = [c.strip() for c in s.strip("|").split("|")]
        if len(cols) >= 5 and re.match(r"^G-", _plain(cols[0])):
            out.append((_plain(cols[0]), _plain(cols[-1]), cols[1]))
    return out


def guardrail_rows(text):
    """{id: (status, statement)} for `| G-xx | statement | sev | source | status |` rows."""
    return {gid: (st, stmt) for gid, st, stmt in guardrail_list(text)}


def _rel(root, p):
    """Project-relative POSIX path, or None when outside. Falls back to a case-insensitive
    prefix match (macOS/Windows file systems) when the root's spelling differs."""
    rp = p.resolve()
    try:
        return rp.relative_to(root).as_posix()
    except ValueError:
        a, b = str(rp), str(root)
        if a.casefold().startswith(b.casefold() + os.sep):
            return Path(a[len(b) + 1:]).as_posix()
        if a.casefold() == b.casefold():
            return "."
        return None


def classify(root, path):
    """→ (kind, rel). kind ∈ outside | protected | state | guardrails | reviews | framework | source.

    Comparisons are case-insensitive (`.atomforge/State.json` is state.json on macOS and
    Windows), and a directory that CONTAINS protected paths (`.atomforge/scripts`, `docs`,
    the project root) counts as protected, so `cp x .atomforge/scripts` or `rm -rf .atomforge`
    cannot slip through as a framework write."""
    root = Path(root).resolve()
    p = Path(path)
    p = (p if p.is_absolute() else root / p)
    rel = _rel(root, p)
    if rel is None:
        return "outside", str(path)
    low = "" if rel == "." else rel.casefold().rstrip("/")
    if low == ".atomforge/state.json":
        return "state", rel
    if low.startswith(tuple(x.casefold() for x in PROTECTED_PREFIXES)):
        return "protected", rel
    if low.startswith(".claude/commands/"):
        name = rel.rsplit("/", 1)[-1]
        cmds = root / ".atomforge" / "commands"
        if cmds.is_dir() and name.casefold() in {c.name.casefold() for c in cmds.iterdir()}:
            return "protected", rel
    if low.startswith("docs/guardrails/"):
        return "guardrails", rel
    if low.startswith(REVIEWS_DIR) and low.endswith(".md"):
        return "reviews", rel
    sensitive = tuple(x.casefold() for x in PROTECTED_PREFIXES) + (
        ".atomforge/state.json", "docs/guardrails/", REVIEWS_DIR, ".claude/commands/")
    if low == "" or any(x.startswith(low + "/") for x in sensitive):
        return "protected", rel                      # a directory holding gate files
    if low.startswith(tuple(x.casefold() for x in FRAMEWORK_PREFIXES)):
        return "framework", rel
    return "source", rel


def sha256_file(p):
    return hashlib.sha256(Path(p).read_bytes()).hexdigest()


def managed_file_hashes(root):
    """{repo-relative path: sha256} of the installed framework files (no state, logs, backups;
    .claude/commands only for names that are framework commands)."""
    root = Path(root)
    out = {}
    for d in MANAGED_DIRS:
        base = root / d
        if base.is_dir():
            for f in sorted(base.rglob("*")):
                if f.is_file() and ".bak." not in f.name and "__pycache__" not in f.parts \
                        and not f.name.endswith(".pyc"):
                    out[f.relative_to(root).as_posix()] = sha256_file(f)
    for rel in MANAGED_FILES:
        if (root / rel).is_file():
            out[rel] = sha256_file(root / rel)
    cmds = root / ".atomforge" / "commands"
    if cmds.is_dir():
        for c in sorted(cmds.glob("*.md")):
            twin = root / ".claude" / "commands" / c.name
            if twin.is_file():
                out[twin.relative_to(root).as_posix()] = sha256_file(twin)
    return out


def provenance(root):
    """→ [(path, problem)] where problem ∈ modified | missing, against manifest.json."""
    man = Path(root) / ".atomforge" / "manifest.json"
    try:
        files = (json.loads(man.read_text(encoding="utf-8-sig")).get("files")) or {}
    except (OSError, json.JSONDecodeError):
        return []
    out = []
    for rel, want in sorted(files.items()):
        p = Path(root) / rel
        if not p.is_file():
            out.append((rel, "missing"))
        elif sha256_file(p) != want:
            out.append((rel, "modified"))
    return out

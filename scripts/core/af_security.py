"""af_security.py: security scans and the new-dependency policy (P1-3). Standard library only.

scan(root, uid)       run gitleaks / semgrep / osv-scanner / npm audit / pip-audit when installed
                      on the unit's files and record each hit as a review row (Found by:
                      review-change). Never records a matched secret value.
deps_check(root, uid) every dependency added or changed since the unit's base must be pinned,
                      have an allowed license (or a human-recorded exception) and be approved
                      by a human (`af.py approve-dep`, state.json dependencyPolicy.approved).
"""
import json
import re
import shutil
import subprocess
import tempfile
from pathlib import Path

import af_lib as L

DEFAULT_LICENSES = ["MIT", "Apache-2.0", "BSD-2-Clause", "BSD-3-Clause", "ISC"]
SEMGREP_SEV = {"ERROR": "HIGH", "WARNING": "MEDIUM", "INFO": "LOW"}
AUDIT_SEV = {"critical": "HIGH", "high": "HIGH", "moderate": "MEDIUM", "medium": "MEDIUM", "low": "LOW"}


class SecError(Exception):
    pass


def _run(cmd, cwd, timeout=300):
    r = subprocess.run(cmd, cwd=str(cwd), capture_output=True, text=True, timeout=timeout)
    return r.returncode, r.stdout, r.stderr


def unit_base(root, uid):
    """The commit the unit started from: its last `af.py begin` startSha, else HEAD."""
    base = None
    audit = Path(root) / ".atomforge" / "audit.jsonl"
    if audit.exists():
        for line in audit.read_text(encoding="utf-8").splitlines():
            try:
                r = json.loads(line)
            except json.JSONDecodeError:
                continue
            if r.get("action") == "begin" and r.get("unit") == uid and r.get("startSha"):
                base = r["startSha"]
    return base or L.git(root, "rev-parse", "HEAD").strip() or None


def unit_files(root, entry):
    root = Path(root)
    return [f for f in L.planned_files(L.doc_text(root, entry)) if (root / f).is_file()]


# ---------------------------------------------------------------- scanners
def scan_findings(root, files):
    """→ (findings, notes). finding = {tool, severity, rule, file, line, text}."""
    root = Path(root)
    out, notes = [], []
    if shutil.which("gitleaks"):
        with tempfile.TemporaryDirectory() as td:
            hits = []
            for i, f in enumerate(files):
                rp = Path(td) / f"r{i}.json"
                try:
                    _run(["gitleaks", "detect", "--no-git", "--redact", "--no-banner", "--exit-code", "0",
                          "--report-format", "json", "--report-path", str(rp), "--source", f], root)
                    data = json.loads(rp.read_text(encoding="utf-8") or "[]") if rp.exists() else []
                except (OSError, subprocess.TimeoutExpired, json.JSONDecodeError):
                    notes.append(f"gitleaks: failed on {f}")
                    continue
                for h in data or []:
                    hf = h.get("File") or f
                    hf = (L._rel(root, Path(hf)) or hf) if Path(hf).is_absolute() else hf
                    hits.append({"tool": "gitleaks", "severity": "HIGH", "rule": h.get("RuleID", "?"),
                                 "file": hf if hf in files else f, "line": h.get("StartLine") or 0,
                                 "text": f"possible secret (gitleaks {h.get('RuleID', '?')})"})
            out += hits
            notes.append(f"gitleaks: {len(hits)} hit(s) in {len(files)} file(s)")
    else:
        notes.append("gitleaks: not installed (the CI template runs it on every PR)")
    if shutil.which("semgrep") and files:
        try:
            _, so, _ = _run(["semgrep", "scan", "--json", "--quiet", "--metrics", "off",
                             "--config", L.load_state(root).get("security", {}).get("semgrepConfig", "auto"),
                             *files], root, timeout=600)
            res = json.loads(so or "{}").get("results", [])
            for r in res:
                ex = r.get("extra") or {}
                out.append({"tool": "semgrep", "severity": SEMGREP_SEV.get(str(ex.get("severity")).upper(), "MEDIUM"),
                            "rule": r.get("check_id", "?"), "file": r.get("path", "?"),
                            "line": (r.get("start") or {}).get("line", 0),
                            "text": f"semgrep {r.get('check_id', '?')}: {ex.get('message', '')}"})
            notes.append(f"semgrep: {len(res)} result(s)")
        except (OSError, subprocess.TimeoutExpired, json.JSONDecodeError, AttributeError):
            notes.append("semgrep: failed to run or parse (run it locally)")
    elif not shutil.which("semgrep"):
        notes.append("semgrep: not installed")
    out += sca(root, notes)
    return out, notes


def sca(root, notes):
    out = []
    if shutil.which("npm") and (root / "package-lock.json").exists():
        try:
            _, so, _ = _run(["npm", "audit", "--json"], root, timeout=300)
            for name, v in (json.loads(so or "{}").get("vulnerabilities") or {}).items():
                sev = AUDIT_SEV.get(str(v.get("severity")).lower(), "MEDIUM")
                out.append({"tool": "npm audit", "severity": sev, "rule": name, "file": "package-lock.json",
                            "line": 0, "text": f"npm audit: {name} has a known {v.get('severity')} vulnerability"})
            notes.append("npm audit: run")
        except (OSError, subprocess.TimeoutExpired, json.JSONDecodeError, AttributeError):
            notes.append("npm audit: failed to run or parse")
    if shutil.which("osv-scanner"):
        try:
            _, so, _ = _run(["osv-scanner", "--format", "json", "-r", "."], root, timeout=300)
            for res in json.loads(so or "{}").get("results", []):
                for p in res.get("packages", []):
                    pk = p.get("package") or {}
                    for v in p.get("vulnerabilities", []):
                        sev = str(((v.get("database_specific") or {}).get("severity")) or "").lower()
                        out.append({"tool": "osv-scanner", "severity": AUDIT_SEV.get(sev, "MEDIUM"),
                                    "rule": v.get("id", "?"), "file": (res.get("source") or {}).get("path", "?"),
                                    "line": 0, "text": f"osv-scanner: {pk.get('name')}@{pk.get('version')} {v.get('id')}"})
            notes.append("osv-scanner: run")
        except (OSError, subprocess.TimeoutExpired, json.JSONDecodeError, AttributeError):
            notes.append("osv-scanner: failed to run or parse")
    if shutil.which("pip-audit") and (root / "requirements.txt").exists():
        try:
            _, so, _ = _run(["pip-audit", "-f", "json", "-r", "requirements.txt"], root, timeout=300)
            d = json.loads(so or "{}")
            for dep in d.get("dependencies", []) if isinstance(d, dict) else []:
                for v in dep.get("vulns", []):
                    out.append({"tool": "pip-audit", "severity": "MEDIUM", "rule": v.get("id", "?"),
                                "file": "requirements.txt", "line": 0,
                                "text": f"pip-audit: {dep.get('name')}@{dep.get('version')} {v.get('id')}"})
            notes.append("pip-audit: run")
        except (OSError, subprocess.TimeoutExpired, json.JSONDecodeError, AttributeError):
            notes.append("pip-audit: failed to run or parse")
    if not any(n.split(":")[0] in ("npm audit", "osv-scanner", "pip-audit") for n in notes):
        notes.append("dependency scanners: none installed (osv-scanner, npm audit or pip-audit)")
    return out


def _cell(s, n=200):
    import af_redact
    return re.sub(r"\s+", " ", af_redact.redact(str(s))).replace("|", "/")[:n]


def record(root, entry, uid, findings):
    """Append new scan rows to the unit's review file (dedup on tool+rule+file:line). → (path, added)."""
    root = Path(root)
    rel = entry.get("reviews") or f"{L.REVIEWS_DIR}{Path(entry['file']).stem}.md"
    p = root / rel
    if not p.exists():
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(f"# Review Findings — {Path(rel).stem}\n\n", encoding="utf-8")
    text = p.read_text(encoding="utf-8-sig")
    existing = "\n".join(c[2] for c in L.review_rows(text))
    n = 1 + max([int(m) for m in re.findall(r"^\| F-scan(\d+)\.", text, re.M)] or [0])
    rows, k = [], 1
    for f in findings:
        key = f"{f['file']}:{f['line']}" if f["line"] else f["file"]
        sig = f"[{f['tool']} {_cell(f['rule'], 80)}]"
        if f"(`{key}`; {sig};" in existing:
            continue
        existing += f"\n(`{key}`; {sig};"
        rows.append(f"| F-scan{n}.{k} | {f['severity']} | {_cell(f['text'])} (`{key}`; {sig}; security) | "
                    f"see the scanner's rule {_cell(f['rule'], 80)} | OPEN | review-change | | |")
        k += 1
    if rows:
        block = (f"\n## Scan {n} — {L.now_iso()} (`af.py scan`)\n\n"
                 "| ID | Severity | Finding | Suggested fix | Status | Found by | Label | Final severity |\n"
                 "|---|---|---|---|---|---|---|---|\n" + "\n".join(rows) + "\n")
        p.write_text(text.rstrip("\n") + "\n" + block, encoding="utf-8")
    return rel, len(rows)


# ---------------------------------------------------------------- dependency policy
def _npm(text):
    try:
        d = json.loads(text or "{}")
    except json.JSONDecodeError:
        return {}
    out = {}
    for sec in ("dependencies", "devDependencies", "optionalDependencies", "peerDependencies"):
        out.update({k: str(v) for k, v in (d.get(sec) or {}).items()})
    return out


REQ = re.compile(r"^\s*([A-Za-z0-9_.\-\[\]]+)\s*(.*?)\s*(?:#.*)?$")


def _req(text):
    out = {}
    for line in (text or "").splitlines():
        if not line.strip() or line.strip().startswith(("#", "-")):
            continue
        m = REQ.match(line)
        if m:
            out[re.sub(r"\[.*\]", "", m.group(1)).lower()] = m.group(2).strip()
    return out


def _gomod(text):
    out = {}
    for m in re.finditer(r"^\s*(?:require\s+)?([\w./\-]+\.[\w./\-]+)\s+(v[\w.\-+]+)", text or "", re.M):
        out[m.group(1)] = m.group(2)
    return out


MANIFESTS = {"package.json": ("npm", _npm), "requirements.txt": ("pypi", _req), "go.mod": ("go", _gomod)}


def pinned(eco, spec):
    if eco == "npm":
        return bool(re.fullmatch(r"\d+\.\d+\.\d+(-[\w.]+)?", spec))
    if eco == "pypi":
        return bool(re.fullmatch(r"==\s*[\w.\-+]+", spec))
    return True                                   # go.mod + go.sum pin by construction


def version_of(eco, spec):
    return re.sub(r"^==\s*", "", spec) if eco == "pypi" else spec


def license_of(root, eco, name):
    if eco == "npm":
        p = Path(root) / "node_modules" / name / "package.json"
        try:
            lic = json.loads(p.read_text(encoding="utf-8")).get("license")
            return lic if isinstance(lic, str) else None
        except (OSError, json.JSONDecodeError):
            return None
    return None


SKIP_DIRS = ("node_modules/", "vendor/", ".atomforge/", ".venv/", "venv/")
SOURCE_LINE = re.compile(r"^\s*(-e\b|--editable\b|-i\b|--index-url\b|--extra-index-url\b|-f\b|"
                         r"--find-links\b|--trusted-host\b)|git\+|https?://|\s@\s", re.I)


def manifests(root):
    """Every dependency manifest in the repo (tracked or new, not ignored), at any depth."""
    root = Path(root)
    listed = L.git(root, "ls-files", "--cached", "--others", "--exclude-standard").splitlines()
    if not listed:
        listed = [p.relative_to(root).as_posix() for p in root.rglob("*") if p.is_file()]
    out = []
    for rel in listed:
        name = rel.rsplit("/", 1)[-1]
        if any(rel.startswith(d) or f"/{d}" in rel for d in SKIP_DIRS):
            continue
        if name in MANIFESTS or re.fullmatch(r"requirements[\w.\-]*\.txt", name):
            out.append(rel)
    return sorted(set(out))


def source_problems(root, base):
    """Package-source lines added since base: VCS/URL installs, custom indexes, go.mod replace.
    These bypass name@version review, so each needs the user to list it in
    dependencyPolicy.allowedSources (a human-only key)."""
    root = Path(root)
    allowed = set((L.load_state(root).get("dependencyPolicy") or {}).get("allowedSources") or [])
    out = []
    for rel in manifests(root):
        name = rel.rsplit("/", 1)[-1]
        if name == "package.json":
            continue                                   # npm URL/git specs already fail "not pinned"
        now = (root / rel).read_text(encoding="utf-8-sig", errors="replace").splitlines()
        before = set((L.git(root, "show", f"{base}:{rel}") if base else "").splitlines())
        for line in now:
            s = line.strip()
            if not s or s.startswith("#") or line in before or s in allowed:
                continue
            bad = (name == "go.mod" and re.match(r"replace\b", s)) or \
                (name != "go.mod" and SOURCE_LINE.search(s))
            if bad:
                out.append(f"{rel}: package source `{s}` is not a pinned registry release; a human "
                           "adds it to dependencyPolicy.allowedSources if it is intended")
    return out


def new_deps(root, base):
    """→ [{eco, manifest, name, spec, version}] added or changed vs base (working tree)."""
    root = Path(root)
    out = []
    for f in manifests(root):
        name = f.rsplit("/", 1)[-1]
        eco, parse = MANIFESTS.get(name, ("pypi", _req))
        p = root / f
        if not p.exists():
            continue
        now = parse(p.read_text(encoding="utf-8-sig"))
        before = parse(L.git(root, "show", f"{base}:{f}")) if base else {}
        for name, spec in sorted(now.items()):
            if before.get(name) != spec:
                out.append({"eco": eco, "manifest": f, "name": name, "spec": spec,
                            "version": version_of(eco, spec)})
    return out


def policy(state):
    pol = state.get("dependencyPolicy") or {}
    return pol.get("allowedLicenses") or DEFAULT_LICENSES, pol.get("approved") or {}


def deps_check(root, uid, base=None):
    """→ (ok, [problem lines], [dep dicts]). base: compare to this ref (CI: origin/<base branch>)."""
    state = L.load_state(root)
    allowed, approved = policy(state)
    if not base:
        base = unit_base(root, uid) if uid else L.git(root, "rev-parse", "HEAD").strip()
    deps = new_deps(root, base)
    problems = source_problems(root, base)
    for d in deps:
        ident = f"{d['name']}@{d['version']}"
        lic = license_of(root, d["eco"], d["name"])
        d["license"] = lic
        why = []
        if not pinned(d["eco"], d["spec"]):
            why.append(f"not pinned ({d['spec'] or 'no version'}; use an exact version)")
        rec = approved.get(ident)
        if rec is None:
            if lic and lic not in allowed:
                why.append(f"license {lic} is not in the allowed licenses ({', '.join(allowed)})")
            why.append(f"license {lic or 'unknown'}; not approved (`af.py approve-dep {ident}` by a human)")
        problems += [f"{d['manifest']}: {ident}: {w}" for w in why]
    return not problems, problems, deps

#!/usr/bin/env python3
"""doc_lint.py: invariants between the framework's docs and its code (P1-6 / 04 §4.4).

Exit 0 when every check passes. Run from anywhere: python3 tests/doc_lint.py
"""
import json
import re
import sys
from pathlib import Path

FW = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(FW / "scripts" / "core"))
import af_lib as L  # noqa: E402

errors = []


def err(msg):
    errors.append(msg)


def read(rel):
    return (FW / rel).read_text(encoding="utf-8")


DOCS = [p for p in (list((FW / "commands").glob("*.md")) + list((FW / "core").glob("*.md")) +
                    list((FW / "skills").rglob("*.md")) + list((FW / "agents").glob("*.md")) +
                    list((FW / "templates").glob("*.md")) + [FW / "README.md", FW / "BOOTSTRAP.md"])]

# 1. every `af.py <sub>` named inside backticks exists in af.py's parser
af_src = read("scripts/core/af.py")
subs = set(re.findall(r'sub\.add_parser\("([a-z-]+)"', af_src)) | {"begin", "end", "abort", "risk"}
for d in DOCS:
    for m in re.finditer(r"`[^`\n]*?af\.py ([a-z][a-z-]+)(?=[\s`]|$)", d.read_text(encoding="utf-8")):
        if m.group(1) not in subs:
            err(f"{d.relative_to(FW)}: `af.py {m.group(1)}` is not an af.py command")

# 2. commands: count in README/bootstrap text = files; each listed in the CLAUDE.md template
cmds = sorted(p.stem for p in (FW / "commands").glob("*.md"))
n = len(cmds)
for rel in ("README.md", "bootstrap.sh", "docs/bootstrap_architecture.md"):
    for m in re.finditer(r"\b(\d+) commands?\b", read(rel)):
        if int(m.group(1)) != n:
            err(f"{rel}: says {m.group(1)} commands; there are {n}")
tmpl = read("core/claude-template.md")
for c in cmds:
    if f"`{c}" not in tmpl:
        err(f"core/claude-template.md: command `{c}` is not in the routing table")

# 3. blueprints: count matches, every referenced blueprint exists
bps = sorted(p.name for p in (FW / "templates").glob("*-blueprint.md"))
for rel in ("README.md", "bootstrap.sh"):
    for m in re.finditer(r"\b(\d+) blueprints\b", read(rel)):
        if int(m.group(1)) != len(bps):
            err(f"{rel}: says {m.group(1)} blueprints; there are {len(bps)}")
for d in DOCS:
    for m in re.finditer(r"\b([a-z-]+-blueprint\.md)\b", d.read_text(encoding="utf-8")):
        if m.group(1) not in bps and "{{" not in m.group(1):
            err(f"{d.relative_to(FW)}: references missing blueprint {m.group(1)}")

# 4. core scripts: bootstrap.sh and bootstrap.ps1 copy the same list, and each file exists
sh = re.search(r'CORE_SCRIPTS="([^"]+)"', read("bootstrap.sh")).group(1).split()
ps = re.findall(r"'([^']+)'", re.search(r"\$CoreScripts = @\(([^)]*)\)", read("bootstrap.ps1")).group(1))
if sh != ps:
    err(f"core script lists differ: bootstrap.sh {sh} vs bootstrap.ps1 {ps}")
for f in sh:
    if not (FW / "scripts" / "core" / f).exists():
        err(f"CORE_SCRIPTS names missing file scripts/core/{f}")
imports = set()
for f in sh:
    if f.endswith(".py"):
        imports |= set(re.findall(r"^\s*import (af_[a-z]+)", read(f"scripts/core/{f}"), re.M))
for mod in sorted(imports):
    if f"{mod}.py" not in sh and mod != "af_manifest":
        err(f"{mod}.py is imported by an installed script but not in CORE_SCRIPTS")

# 5. statuses in the manual match the code; the schema enum matches too
mi = read("core/master-instructions.md")
m = re.search(r"Atom statuses ∈ `([^`]+)`", mi)
if not m or [s.strip() for s in m.group(1).split("|")] != [s for s in L.ATOM_STATUSES if s != "BLOCKED"]:
    err(f"master-instructions atom statuses ≠ af_lib.ATOM_STATUSES {L.ATOM_STATUSES}")
m = re.search(r"Finding statuses ∈ `([^`]+)`", mi)
if not m or [s.strip() for s in m.group(1).split("|")] != [s for s in L.FINDING_STATUSES if s != "BLOCKED"]:
    err(f"master-instructions finding statuses ≠ af_lib.FINDING_STATUSES {L.FINDING_STATUSES}")
schema = json.loads(read("scripts/core/state.schema.json"))
enum_text = json.dumps(schema)
for s in L.ATOM_STATUSES + L.FINDING_STATUSES:
    if f'"{s}"' not in enum_text:
        err(f"state.schema.json has no status {s}")

# 6. VERSION matches the newest CHANGELOG entry and the manual's state example
ver = read("VERSION").strip()
top = re.search(r"^## (\d+\.\d+\.\d+)", read("CHANGELOG.md"), re.M)
if not top or top.group(1) != ver:
    err(f"CHANGELOG top entry {top.group(1) if top else None} ≠ VERSION {ver}")
if f'"version": "{ver}"' not in mi:
    err(f"master-instructions state example is not version {ver}")

# 7. skills named in README's install list exist
for name in re.findall(r"\b(git|github|react|nextjs|typescript|java|spring|laravel|mysql|postgres|docker|owasp|secrets|dependencies)\b",
                       re.search(r"Available: (.+?)\"", read("README.md"), re.S).group(1)):
    if not list((FW / "skills").rglob(f"{name}.md")):
        err(f"README lists skill {name}, which does not exist")

# 8. human-only commands in the hook = the ones af.py guards with human()
hook = read("scripts/core/af_gate.py")
human_cmds = set(re.findall(r"def cmd_([a-z_]+)\(root, a\):\n(?:    \"\"\"[^\n]*\n(?:[^\n]*\n)*?    \"\"\"\n)?    name, tty = human\(root\)", af_src))
hook_list = re.search(r"HUMAN_ONLY = re\.compile\((.*?)\)\n", hook, re.S).group(1)
for c in sorted(human_cmds):
    cli = c.replace("_", "-")
    if cli not in ("rebuild", "prune") and cli not in hook_list:
        err(f"af.py {cli} asks for a human (human()) but the hook does not block it for the agent")

for e in errors:
    print("DOC-LINT: " + e)
print(f"doc_lint: {len(errors)} problem(s)")
sys.exit(1 if errors else 0)

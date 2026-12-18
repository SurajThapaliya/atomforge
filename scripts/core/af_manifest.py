#!/usr/bin/env python3
"""af_manifest.py: write .atomforge/manifest.json with a sha256 per installed framework file.

Run by bootstrap.sh / bootstrap.ps1 from the FRAMEWORK copy (it is not installed into
targets, so the agent in a target has no command that re-blesses modified files).
`af.py doctor` compares the installed files with these hashes (P1-7).

Usage: af_manifest.py --target DIR --version X --date YYYY-MM-DD [--skills a b ...]
"""
import argparse
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import af_lib as L  # noqa: E402


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--target", required=True)
    ap.add_argument("--version", required=True)
    ap.add_argument("--date", required=True)
    ap.add_argument("--skills", nargs="*", default=[])
    a = ap.parse_args()
    root = Path(a.target)
    man = {"framework": "atomforge", "version": a.version, "installedAt": a.date,
           "skills": a.skills, "files": L.managed_file_hashes(root)}
    out = root / ".atomforge" / "manifest.json"
    out.write_text(json.dumps(man, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""af_extract.py: safe handling of untrusted design archives for `capture-design`.

  af_extract.py <archive.zip> [--max-mb 50] [--max-files 2000]
      Extracts into a NEW temp directory outside the project and prints its path.
      Rejects the whole archive on: absolute paths, '..' components, drive letters,
      symlinks/special files, encrypted members, more than --max-files members, or more than
      --max-mb uncompressed bytes (counted while reading, not trusted from the header).
      Members with an extension outside the allowlist are skipped (listed on stderr).

  af_extract.py --stage <extracted-dir> [--project ROOT]
      Copies allowlisted asset files into docs/design/assets/{logo,css,images,fonts,pages}/
      (never overwrites a different file: it adds a numeric suffix) and prints a JSON list of
      {source, dest, kind}. Executable/script content is never copied.

The design-capture agent has no shell; this script is the only thing that touches archives.
"""
import argparse
import json
import shutil
import stat
import sys
import tempfile
import zipfile
from pathlib import Path, PurePosixPath

ALLOWED = {".html", ".htm", ".css", ".svg", ".png", ".jpg", ".jpeg", ".webp", ".gif",
           ".woff", ".woff2", ".ttf", ".otf", ".json", ".md", ".txt"}
STAGE = {".css": "css", ".woff": "fonts", ".woff2": "fonts", ".ttf": "fonts", ".otf": "fonts",
         ".html": "pages", ".htm": "pages", ".svg": "images", ".png": "images", ".jpg": "images",
         ".jpeg": "images", ".webp": "images", ".gif": "images"}


def die(msg, code=1):
    print(f"af_extract: {msg}", file=sys.stderr)
    sys.exit(code)


def safe_name(name):
    if "\\" in name or name.startswith("/") or (len(name) > 1 and name[1] == ":"):
        return None
    parts = PurePosixPath(name).parts
    if any(p in ("..", "") for p in parts):
        return None
    return PurePosixPath(*parts) if parts else None


def extract(archive, max_bytes, max_files):
    try:
        zf = zipfile.ZipFile(archive)
    except (zipfile.BadZipFile, OSError) as e:
        die(f"cannot open {archive}: {e}")
    with zf:
        infos = zf.infolist()
        if len(infos) > max_files:
            die(f"{len(infos)} members > limit {max_files}")
        plan = []
        for zi in infos:
            ftype = stat.S_IFMT((zi.external_attr >> 16) & 0o177777)   # 0 = not recorded
            if ftype and ftype not in (stat.S_IFREG, stat.S_IFDIR):
                die(f"rejected: {zi.filename!r} is a symlink or special file")
            if zi.flag_bits & 0x1:
                die(f"rejected: {zi.filename!r} is encrypted")
            rel = safe_name(zi.filename.rstrip("/") if zi.is_dir() else zi.filename)
            if rel is None:
                die(f"rejected: unsafe path {zi.filename!r}")
            plan.append((zi, rel))
        out = Path(tempfile.mkdtemp(prefix="af-design-"))
        total, skipped = 0, []
        for zi, rel in plan:
            if zi.is_dir():
                continue
            if rel.suffix.lower() not in ALLOWED:
                skipped.append(str(rel))
                continue
            dest = out.joinpath(*rel.parts)
            if out.resolve() not in dest.resolve().parents:
                shutil.rmtree(out, ignore_errors=True)
                die(f"rejected: {zi.filename!r} escapes the extraction dir")
            dest.parent.mkdir(parents=True, exist_ok=True)
            with zf.open(zi) as src, open(dest, "wb") as dst:
                while True:
                    chunk = src.read(1 << 20)
                    if not chunk:
                        break
                    total += len(chunk)
                    if total > max_bytes:
                        dst.close()
                        shutil.rmtree(out, ignore_errors=True)
                        die(f"rejected: uncompressed size exceeds {max_bytes // (1 << 20)} MB")
                    dst.write(chunk)
        for s in skipped:
            print(f"skipped (extension not allowed): {s}", file=sys.stderr)
        print(out)


def stage(src_dir, project):
    src_dir, project = Path(src_dir).resolve(), Path(project).resolve()
    assets = project / "docs" / "design" / "assets"
    moved = []
    for f in sorted(src_dir.rglob("*")):
        if f.is_symlink() or not f.is_file():
            continue
        kind = STAGE.get(f.suffix.lower())
        if not kind:
            continue
        if kind == "images" and "logo" in f.name.lower():
            kind = "logo"
        dest_dir = assets / kind
        dest_dir.mkdir(parents=True, exist_ok=True)
        dest, n = dest_dir / f.name, 1
        while dest.exists() and dest.read_bytes() != f.read_bytes():
            dest, n = dest_dir / f"{f.stem}-{n}{f.suffix}", n + 1
        if not dest.exists():
            shutil.copyfile(f, dest)
        moved.append({"source": str(f.relative_to(src_dir)),
                      "dest": dest.relative_to(project).as_posix(), "kind": kind})
    print(json.dumps(moved, indent=2))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("archive", nargs="?")
    ap.add_argument("--max-mb", type=int, default=50)
    ap.add_argument("--max-files", type=int, default=2000)
    ap.add_argument("--stage", metavar="DIR")
    ap.add_argument("--project", default=".")
    a = ap.parse_args()
    if a.stage:
        stage(a.stage, a.project)
    elif a.archive:
        extract(a.archive, a.max_mb << 20, a.max_files)
    else:
        ap.error("give an archive or --stage DIR")


if __name__ == "__main__":
    main()

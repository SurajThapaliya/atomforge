#!/usr/bin/env python3
"""af_gate.py: Claude Code PreToolUse hook that enforces the AtomForge gates.

The HARNESS runs this before Edit/Write/MultiEdit/NotebookEdit/Bash. Exit 2 blocks the call
and the message on stderr goes back to the model; exit 0 allows it.

What it enforces (project files only; paths outside the project are left to Claude Code's
own permission system):
  * Source code can be written only while a unit is in `implement` (.atomforge/active.json,
    created by `af.py begin`), and only the files listed in that unit's `## Files` table.
  * Gate files (lock, audit log, evidence, events, scripts, CI template, commands, Claude
    settings) are never written by the agent.
  * state.json status changes follow the allowed-transition table: the agent cannot skip
    states, mark a high-risk unit READY, set IMPLEMENTED by hand (only `af end` does), mark
    COMMITTED without a `[unit]` commit, forge approval fields, or switch the gate off.
  * Guardrail rows: the agent may add PROPOSED rows; only a human (`af approve-guardrail`)
    makes a row ACTIVE or changes/removes an ACTIVE one.
  * Review rows (docs/atoms/reviews/*.md): existing `| F-` rows cannot be removed, and their
    ID, Severity, Finding, Suggested fix and Found by cannot change; Status, Label and Final
    severity may (the user's triage). New rows may be added (review-change).
  * Bash: best-effort detection of writes (redirections, tee, sed -i, cp/mv/rm, find -delete,
    curl -o / wget -O, git checkout/restore/apply/reset --hard/clean, nested `bash -c`/`-lc`,
    `eval`), with `cd` inside the command followed and $PWD/$CLAUDE_PROJECT_DIR/$HOME
    expanded; other unresolved targets are blocked outside `implement`. Paths are compared
    case-insensitively, and a directory holding gate files counts as a gate file.
    Inline interpreter code (python -c, node -e, heredocs) is blocked only when it names a
    gate file and looks like a write; other interpreter writes are NOT detected; CI on a
    clean checkout is the backstop. Writes to git-ignored paths (node_modules, build output)
    are allowed outside `implement`.

Escape hatch for humans: set "gate": {"enabled": false} in state.json with your own editor.
The agent cannot change the "gate" key.
"""
import json
import os
import re
import shlex
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import af_lib as L
import af_hitl as H  # noqa: E402

HUMAN_ONLY = re.compile(r"\baf(\.py)?['\"]?\s+['\"]?(approve|approve-guardrail|retire-guardrail|"
                        r"unblock|repair|accept-risk|second-approve|approve-dep|mark-merged)\b")
SENSITIVE_MENTIONS = tuple(x.casefold() for x in L.PROTECTED_PREFIXES) + (
    ".atomforge/state.json", "docs/guardrails/", L.REVIEWS_DIR)
WRITE_IN_CODE = re.compile(
    r"""['"](w|a|x|wb|ab|xb|w\+|a\+|r\+)['"]|\bwrite|\bunlink|\bremove|\brename|\breplace\(|"""
    r"""\btruncate|\bdump\(|rmtree|copyfile|\bcopy\(|\bmove\(|chmod|appendFile|writeFile|rmSync|"""
    r"""unlinkSync|renameSync|cpSync|\bopen\([^)]*['"][wax]""", re.I)
INTERPRETERS = re.compile(r"^(python[\d.]*|node|nodejs|ruby|perl|php|deno|bun)$")
WRAPPERS = {"af-test.sh", "env", "sudo", "command", "time", "nice", "nohup", "exec", "xargs"}
SHELLS = {"bash", "sh", "zsh", "dash", "ksh"}
UNRESOLVED = "<unresolved>"


def block(msg):
    print("AtomForge gate: " + msg, file=sys.stderr)
    sys.exit(2)


# ---------------------------------------------------------------- file tools
def new_content(path, tool, ti):
    """Resulting file text after the tool call, or None if it cannot be computed."""
    if tool == "Write":
        return ti.get("content", "")
    try:
        cur = Path(path).read_text(encoding="utf-8-sig")
    except OSError:
        cur = ""
    edits = ti.get("edits") if tool == "MultiEdit" else [ti] if tool == "Edit" else None
    if edits is None:
        return None
    for e in edits:
        old, new = e.get("old_string", ""), e.get("new_string", "")
        if old not in cur:
            return None                  # the tool itself will fail; nothing to judge
        cur = cur.replace(old, new) if e.get("replace_all") else cur.replace(old, new, 1)
    return cur


def overrides_in(obj, path=""):
    """Every `readyOverride` key anywhere in state.json → {path: value}."""
    out = {}
    if isinstance(obj, dict):
        for k, v in obj.items():
            if k == "readyOverride":
                out[path] = v
            out.update(overrides_in(v, f"{path}/{k}"))
    return out


CONFIG_KEYS = ("testQuality", "security", "iterationCap", "metrics", "retention", "review")


def check_state(root, old, text):
    try:
        new = json.loads(text)
    except (json.JSONDecodeError, TypeError):
        block("this edit would leave .atomforge/state.json as invalid JSON.")
    if old.get("gate") != new.get("gate"):
        block("the \"gate\" key in state.json is human-only.")
    for key in CONFIG_KEYS:
        o, n = old.get(key), new.get(key)
        if key == "metrics" and isinstance(o, dict) and isinstance(n, dict):
            o = {k: v for k, v in o.items() if k != "testRunnerRaw"}
            n = {k: v for k, v in n.items() if k != "testRunnerRaw"}
        if o != n:
            block(f"state.json \"{key}\" holds gate settings; only a human changes it (re-run setup, "
                  "or edit it in their own editor). Inside \"metrics\" only testRunnerRaw is yours.")
    if old.get("dependencyPolicy") != new.get("dependencyPolicy"):
        block("dependency approvals and the license policy are human-only: the user runs "
              "`python3 .atomforge/scripts/af.py approve-dep <name>@<version> --reason \"…\"` in their "
              "own terminal; the license list is legal's (state.json dependencyPolicy).")
    if old.get("overrides") != new.get("overrides") or overrides_in(old) != overrides_in(new):
        block("READY overrides are recorded only by `python3 .atomforge/scripts/af.py override <target> "
              "--reason \"…\" --expires YYYY-MM-DD` (it records who, why, when and until when).")
    for kind in ("atoms", "findings"):
        olds, news = old.get(kind) or {}, new.get(kind) or {}
        for key in set(olds) - set(news):
            if (olds[key] or {}).get("status") != "DRAFT":
                block(f"removing {key} ({olds[key].get('status')}) from state.json is not allowed.")
        for key, ne in news.items():
            oe = olds.get(key) or {}
            for fld in ("certifiedBy", "approval", "approvedDocSha"):
                if oe.get(fld) != (ne or {}).get(fld):
                    block(f"{key}.{fld} records a human approval; only `af.py approve` writes it.")
            a, b = oe.get("status"), (ne or {}).get("status")
            if a == b:
                continue
            uid = L.unit_id(key) or key
            if a is not None:
                block(f"status changes go through `python3 .atomforge/scripts/af.py transition {uid} "
                      f"{b}` (it checks the transition, updates the doc's Status line and records "
                      "it in .atomforge/transitions.jsonl); do not edit the status in state.json.")
            ok, why = L.transition_ok(root, kind, uid, a, b, ne)
            if not ok:
                block(why)


def check_guardrails(old_text, new_text):
    if L.COMPLIANCE_OWNER in old_text or L.COMPLIANCE_OWNER in new_text:
        block("this guardrail file is owned by security/compliance (atomforge:owner=compliance); "
              "the agent never edits it. Put project rules in another docs/guardrails/ file; "
              "changes to the org pack go through the compliance team (CODEOWNERS).")
    ids = [gid for gid, _, _ in L.guardrail_list(new_text)]
    dup = sorted({g for g in ids if ids.count(g) > 1})
    if dup:
        block(f"guardrail id(s) {', '.join(dup)} appear more than once; ids must be unique "
              "(a duplicate could shadow an ACTIVE rule).")
    o, n = L.guardrail_rows(old_text), L.guardrail_rows(new_text)
    for gid, (st, stmt) in o.items():
        if st.upper().startswith("ACTIVE") and n.get(gid) != (st, stmt):
            block(f"guardrail {gid} is ACTIVE; changing or removing it is human-only "
                  "(`af.py retire-guardrail`).")
    for gid, (st, _) in n.items():
        if st.upper().startswith("ACTIVE") and not (gid in o and o[gid][0].upper().startswith("ACTIVE")):
            block(f"guardrail {gid}: new or changed rules are written as PROPOSED; a human "
                  "activates them with `af.py approve-guardrail`.")


REVIEW_FIXED_COLS = ((0, "ID"), (1, "Severity"), (2, "Finding"), (3, "Suggested fix"), (5, "Found by"))


def check_reviews(old_text, new_text):
    ids = [c[0] for c in L.review_rows(new_text)]
    old_ids = [c[0] for c in L.review_rows(old_text)]
    dup = sorted({i for i in ids if ids.count(i) > 1 and old_ids.count(i) < ids.count(i)})
    if dup:
        block(f"review finding id(s) {', '.join(dup)} would appear twice; ids are unique.")
    new_rows = {c[0]: c for c in L.review_rows(new_text)}
    old_rows = {c[0]: c for c in L.review_rows(old_text)}
    for fid, n in new_rows.items():
        err = H.row_change_error(old_rows.get(fid), n)
        if err:
            block(err)
    for c in L.review_rows(old_text):
        n = new_rows.get(c[0])
        if n is None:
            block(f"review finding {c[0]} may not be removed (review files are append-only).")
        for i, name in REVIEW_FIXED_COLS:
            if len(c) > i and (len(n) <= i or n[i] != c[i]):
                block(f"review finding {c[0]}: {name} is fixed once recorded. Change only Status, "
                      "Label or Final severity (the user's triage), or add a new row.")


def source_write(root, rel):
    lock = root / ".atomforge" / "active.json"
    if not lock.exists():
        block(f"no unit is in `implement`, so source writes are blocked ({rel}). Start one with "
              "`python3 .atomforge/scripts/af.py begin <atom-NN|finding-NN>` (needs a READY atom "
              "or a DRAFT/IMPLEMENTED finding).")
    try:
        active = L.read_json(lock)
    except (OSError, json.JSONDecodeError):
        block("`.atomforge/active.json` is unreadable; run `af.py abort` and `af.py begin` again.")
    if rel not in active.get("files", []):
        block(f"{rel} is not in {active.get('unit')}'s `## Files` table. Add it to the unit doc "
              "(review-atom), then `af.py abort` + `af.py begin` again, or split the work.")


def read_or_empty(p):
    try:
        return Path(p).read_text(encoding="utf-8-sig")
    except OSError:
        return ""


def gate_file(root, state, path, tool, ti):
    kind, rel = L.classify(root, path)
    if kind == "outside" or kind == "framework":
        sys.exit(0)
    if kind == "protected":
        block(f"{rel} is changed only by af.py, the AtomForge scripts/hooks, or a human.")
    if kind in ("state", "guardrails", "reviews") and new_content(root / rel, tool, ti) is None:
        block(f"cannot check this edit of {rel}: its old_string does not match the file byte for "
              "byte (curly vs straight quotes, whitespace?). Re-read the file and use the exact text.")
    if kind == "state":
        if state is None:
            block("state.json is unreadable; a human must repair it before the agent edits it.")
        check_state(root, state, new_content(root / rel, tool, ti))
        sys.exit(0)
    if kind == "guardrails":
        text = new_content(root / rel, tool, ti)
        try:
            old_text = (root / rel).read_text(encoding="utf-8-sig")
        except OSError:
            old_text = ""
        check_guardrails(old_text, text)
        sys.exit(0)
    if kind == "reviews":
        check_reviews(read_or_empty(root / rel), new_content(root / rel, tool, ti))
        sys.exit(0)
    source_write(root, rel)
    sys.exit(0)


# ---------------------------------------------------------------- Bash
def tokens_of(cmd):
    lex = shlex.shlex(cmd, posix=True, punctuation_chars=True)
    lex.whitespace_split = True
    return list(lex)


def expand(t, ctx):
    """Expand the variables we can know ($PWD, $CLAUDE_PROJECT_DIR, $HOME, ~); anything else
    that is dynamic → UNRESOLVED."""
    for name in ("PWD", "CLAUDE_PROJECT_DIR", "HOME"):
        val = ctx["vars"].get(name)
        if val:
            t = t.replace("${" + name + "}", val).replace("$" + name, val)
    if t.startswith("~"):
        t = ctx["vars"]["HOME"] + t[1:]
    if "$" in t or "`" in t:
        return UNRESOLVED
    return t


def join(cwd, t):
    if t == UNRESOLVED or cwd is None:
        return UNRESOLVED
    return t if os.path.isabs(t) else os.path.normpath(os.path.join(cwd, t))


def split_segments(toks):
    """→ [(words, redirect_targets)] split on ; | & ( )."""
    segs, cur, red, i = [], [], [], 0
    while i < len(toks):
        t = toks[i]
        if t in (">", ">>", "&>", ">|", "&>>"):
            if cur and cur[-1].isdigit():
                cur.pop()
            if i + 1 < len(toks):
                red.append(toks[i + 1])
            i += 2
            continue
        if t in (">&", "<&"):
            if cur and cur[-1].isdigit():
                cur.pop()
            nxt = toks[i + 1] if i + 1 < len(toks) else ""
            if t == ">&" and nxt and not nxt.isdigit() and nxt != "-":
                red.append(nxt)
            i += 2
            continue
        if t in ("<", "<<", "<<<", "<<-"):
            i += 2
            continue
        if t and set(t) <= set(";|&()"):
            segs.append((cur, red)); cur, red = [], []
            i += 1
            continue
        cur.append(t)
        i += 1
    segs.append((cur, red))
    return segs


def bash_targets(cmd, ctx, depth=0):
    """Best-effort list of paths a shell command writes (absolute, or relative to the payload
    cwd), plus markers: <git-…>/<patch> (unknown target), UNRESOLVED, <sensitive-interp>."""
    try:
        toks = tokens_of(cmd)
    except ValueError:
        return [join(ctx["cwd"], expand(m.group(1), ctx))
                for m in re.finditer(r"(?<![0-9&])>>?\|?\s*([^\s;&|<>]+)", cmd)] or []
    out = []
    for words, red in split_segments(toks):
        out += [join(ctx["cwd"], expand(r, ctx)) for r in red if r != "/dev/null"]
        out += seg_targets(words, ctx, depth)
    return out


def seg_targets(words, ctx, depth):
    while words and (re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", words[0]) or
                     os.path.basename(words[0]) in WRAPPERS):
        words = words[1:]
    if not words:
        return []
    cmd0, args = os.path.basename(words[0]), words[1:]
    nonflag = [a for a in args if not a.startswith("-")]
    here = lambda ts: [join(ctx["cwd"], expand(t, ctx)) for t in ts]  # noqa: E731
    if cmd0 in ("cd", "pushd"):
        dest = nonflag[0] if nonflag else ctx["vars"]["HOME"]
        e = expand(dest, ctx)
        ctx["cwd"] = None if e == UNRESOLVED or ctx["cwd"] is None else join(ctx["cwd"], e)
        return []
    if depth < 3 and cmd0 == "eval":
        return bash_targets(" ".join(args), ctx, depth + 1)
    if depth < 3 and cmd0 in SHELLS:
        for k, a in enumerate(args):
            if re.match(r"^-[a-zA-Z]*c[a-zA-Z]*$", a):
                return bash_targets(args[k + 1], ctx, depth + 1) if k + 1 < len(args) else []
        return []
    if INTERPRETERS.match(cmd0):
        code = " ".join(a for k, a in enumerate(args) if k > 0 and args[k - 1] in
                        ("-c", "-e", "-E", "-r", "--eval", "-p", "--print"))
        if code and any(m in code.casefold() for m in SENSITIVE_MENTIONS) and WRITE_IN_CODE.search(code):
            return ["<sensitive-interp>"]
        return []
    if cmd0 == "tee":
        return here(nonflag)
    if cmd0 == "sed" and any(a.startswith("-i") or a.startswith("--in-place") for a in args):
        cand = [a for a in nonflag if a != ""]
        return here(cand if ("-e" in args or "-f" in args) else cand[1:])
    if cmd0 == "perl" and any(re.match(r"^-\w*i", a) for a in args):
        skip = {args[k + 1] for k, a in enumerate(args) if a == "-e" and k + 1 < len(args)}
        return here([a for a in nonflag if a not in skip])
    tdir = [args[k + 1] for k, a in enumerate(args) if a in ("-t",) and k + 1 < len(args)] + \
        [a.split("=", 1)[1] for a in args if a.startswith("--target-directory=")]
    if cmd0 in ("cp", "install", "rsync", "mv") and tdir:
        return here(tdir + (nonflag if cmd0 == "mv" else []))
    if cmd0 == "ln":
        sym = any(a in ("-s", "--symbolic") or re.match(r"^-[a-zA-Z]*s", a) for a in args if a.startswith("-"))
        return here(nonflag[-1:] if sym else nonflag)   # a hard link aliases its source too
    if cmd0 in ("cp", "install", "rsync"):
        return here(nonflag[-1:])
    if cmd0 in ("mv", "rm", "unlink", "shred", "touch", "rmdir"):
        return here(nonflag)
    if cmd0 in ("tar", "bsdtar", "gtar"):
        first = args[0] if args else ""
        extract = any(a in ("-x", "--extract", "--get") for a in args) or \
            (first and not first.startswith("--") and "x" in first.lstrip("-"))
        if extract:
            dest = [args[k + 1] for k, a in enumerate(args) if a in ("-C", "--directory") and k + 1 < len(args)]
            dest += [a.split("=", 1)[1] for a in args if a.startswith("--directory=")]
            return here(dest[-1:] or ["."])
        return []
    if cmd0 == "unzip":
        dest = [args[k + 1] for k, a in enumerate(args) if a == "-d" and k + 1 < len(args)]
        return here(dest[-1:] or ["."])
    if cmd0 in ("cpio", "7z", "7za"):
        return here(["."])
    if cmd0 in ("chmod", "chown", "truncate"):
        return here(nonflag[1:])
    if cmd0 == "dd":
        return here([a[3:] for a in args if a.startswith("of=")])
    if cmd0 == "curl":
        outs = []
        for k, a in enumerate(args):
            if a.startswith("--output="):
                outs.append(a.split("=", 1)[1])
            elif (a == "--output" or re.match(r"^-[a-zA-Z]*o$", a)) and k + 1 < len(args):
                outs.append(args[k + 1])
        return here([o for o in outs if o != "-"])
    if cmd0 == "wget":
        outs = []
        for k, a in enumerate(args):
            if a.startswith("--output-document="):
                outs.append(a.split("=", 1)[1])
            elif a in ("-O", "--output-document") and k + 1 < len(args):
                outs.append(args[k + 1])
            elif a.startswith("-O") and len(a) > 2:
                outs.append(a[2:])
        return here([o for o in outs if o != "-"]) if outs else ["<wget>"]
    if cmd0 == "find" and any(a in args for a in ("-delete", "-exec", "-execdir", "-ok", "-okdir")):
        roots = []
        for a in args:
            if a.startswith(("-", "(", "!")):
                break
            roots.append(a)
        return here(roots or ["."])
    if cmd0 == "git" and args:
        k = 0
        while k < len(args) and args[k].startswith("-"):      # git -C dir / -c k=v
            k += 2 if args[k] in ("-C", "-c") else 1
        if k >= len(args):
            return []
        sub, rest = args[k], args[k + 1:]
        if sub in ("mv", "rm"):
            return here([a for a in rest if not a.startswith("-")])
        if sub in ("switch", "read-tree", "checkout-index", "update-index", "restore-index", "worktree"):
            return ["<git-" + sub + ">"]
        if sub == "restore":
            return here([a for a in rest if not a.startswith("-")])
        if sub == "checkout":
            if "--" in rest:
                return here(rest[rest.index("--") + 1:])
            nf = [a for a in rest if not a.startswith("-")]
            return here(nf[1:] if len(nf) >= 2 else [a for a in nf if a in (".", "..")])
        if sub in ("apply", "am", "cherry-pick", "merge", "revert", "pull", "stash"):
            return ["<git-" + sub + ">"]
        if sub == "reset" and "--hard" in rest:
            return ["<git-reset --hard>"]
        if sub == "clean" and any(re.match(r"^-\w*f", a) for a in rest):
            return ["<git-clean>"]
    if cmd0 == "patch":
        return ["<patch>"]
    return []


def ignored(root, rel):
    """git-ignored? Asked also with a trailing slash: `node_modules/` patterns match only
    directories, and the target may not exist yet."""
    for q in (rel, rel.rstrip("/") + "/"):
        r = subprocess.run(["git", "-C", str(root), "check-ignore", "-q", "--", q], capture_output=True)
        if r.returncode == 0:
            return True
    return False


REBUILD = re.compile(r"\baf(\.py)?['\"]?\s+['\"]?rebuild\b(?![^;&|\n]*--preview)")
PRUNE_YES = re.compile(r"\baf(\.py)?['\"]?\s+['\"]?prune\b[^;&|\n]*--yes")


AGENT_AF = {"begin", "end", "abort", "risk", "check-high", "review-session", "check-reviewed", "status",
            "gate", "transition", "next-id", "doctor", "context", "rollback", "scan", "deps-check",
            "test-quality", "pr-body", "override", "rebuild", "prune"}
READERS = {"cat", "less", "more", "head", "tail", "grep", "egrep", "rg", "wc", "ls", "file", "stat", "diff",
           "git", "sha256sum", "shasum", "md5", "md5sum", "bat", "nl", "od", "xxd", "realpath", "dirname",
           "basename", "test", "["}
AF_CODE = re.compile(r"\baf_(lib|hitl|state|gate|security|pr|recover|review|testq|extract|redact|manifest)\b|"
                     r"\baf\.py\b")    # what interpreter code would load (not af-test.sh)
AF_MODULE = re.compile(r"\.atomforge/scripts|\baf_(lib|hitl|state|gate|security|pr|recover|review|testq|"
                       r"extract|redact|manifest)\b|\baf\.py\b")
TAMPER = re.compile(r"CLAUDECODE|CLAUDE_CODE_CHILD_SESSION|GIT_CONFIG_|GIT_(AUTHOR|COMMITTER)_NAME|"
                    r"\bgit\b[^;&|\n]*\s-c\s+['\"]?user\.|\bpty\.(fork|spawn|openpty)|\bscript\s+-q\b")


def af_calls(cmd):
    """Block every way of running af.py that is not a plain call of an agent subcommand, and any
    attempt to look like the human (environment, git identity, a fake terminal)."""
    norm = re.sub(r"[\"'\\]", "", cmd)                 # af''.py / "accept-ris"k → plain words
    if TAMPER.search(norm):
        block("this command changes who af.py thinks is running it (Claude Code variables, git "
              "identity, or a scripted terminal). Approvals are the user's: they run them in their "
              "own terminal.")
    if not AF_MODULE.search(norm):
        return
    if AF_CODE.search(norm) and \
            re.search(r"\b(python[\d.]*|node|ruby|perl|php|deno|bun)\b(\s+-\w+)*\s+-(c|e|E|r|p|m)\b", norm):
        block("interpreter code that loads AtomForge's scripts is not allowed; call "
              "`python3 .atomforge/scripts/af.py <command>` directly.")
    if "<<" in cmd and AF_CODE.search(norm) and re.search(r"\b(python[\d.]*|node|ruby|perl|php)\b", norm):
        block("interpreter code that loads AtomForge's scripts is not allowed; call "
              "`python3 .atomforge/scripts/af.py <command>` directly.")
    try:
        toks = tokens_of(norm)
    except ValueError:
        block("cannot parse this command that mentions af.py; write it as a plain call.")
    for words, _ in split_segments(toks):
        w = list(words)
        while w and (re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", w[0]) or os.path.basename(w[0]) in WRAPPERS):
            w = w[1:]
        if not w or not AF_MODULE.search(" ".join(w)):
            continue
        cmd0 = os.path.basename(w[0])
        if INTERPRETERS.match(cmd0) and any(a in ("-c", "-e", "-E", "-r", "--eval", "-p", "--print", "-m")
                                            for a in w[1:]):
            block("interpreter code that loads AtomForge's scripts is not allowed; call "
                  "`python3 .atomforge/scripts/af.py <command>` directly.")
        pos = [k for k, x in enumerate(w) if x.endswith("af.py")]
        if cmd0 in READERS and not (cmd0 == "git" and False):
            continue
        if not pos:
            continue
        rest = w[pos[0] + 1:]
        while rest and rest[0].startswith("-"):
            rest = rest[2:] if rest[0] == "--root" else rest[1:]
        sub = rest[0] if rest else ""
        if "$" in sub or "`" in sub or sub not in AGENT_AF:
            block(f"`af.py {sub or '…'}` is not an agent command (approvals, sign-offs, merge marking "
                  "and deletions are the user's: they run them in their own terminal).")
        if sub == "rebuild" and "--preview" not in rest:
            block("`af.py rebuild` rewrites state.json: the user runs it; you may run `--preview`.")
        if sub == "prune" and any(x.startswith("--y") for x in rest):
            block("deleting is the user's step: `af.py prune … --yes` runs in their terminal.")


def gate_bash(root, state, cmd, cwd):
    af_calls(cmd)
    if HUMAN_ONLY.search(cmd) or REBUILD.search(cmd) or PRUNE_YES.search(cmd):
        block("approvals are human-only. Ask the user to run that `af.py` command in their own "
              "terminal (not through the agent).")
    locked = (root / ".atomforge" / "active.json").exists()
    # heredoc-fed interpreter code (`python3 - <<'PY' … PY`) is not visible as an argument
    if "<<" in cmd and re.search(r"\b(python[\d.]*|node|ruby|perl|php)\b", cmd) and \
            any(m in cmd.casefold() for m in SENSITIVE_MENTIONS) and WRITE_IN_CODE.search(cmd):
        block("this interpreter code looks like it writes a gate file (state.json, guardrails, "
              "reviews, lock, audit, evidence, scripts or settings). Use the Edit tool for "
              "state.json, guardrails and reviews; the rest are written only by af.py and the scripts.")
    ctx = {"cwd": str(cwd), "vars": {"PWD": str(cwd), "CLAUDE_PROJECT_DIR": str(root),
                                     "HOME": os.path.expanduser("~")}}
    for t in bash_targets(cmd, ctx):
        if t == "<sensitive-interp>":
            block("this interpreter code looks like it writes a gate file (state.json, guardrails, "
                  "reviews, lock, audit, evidence, scripts or settings); use the Edit tool or af.py.")
        if t == UNRESOLVED:
            if not locked:
                block("a write target in this command cannot be resolved (a variable, command "
                      "substitution or `cd` to one); outside `implement` that is blocked. Use a "
                      "literal path.")
            continue
        if t.startswith("<"):                          # git apply / patch / wget: target unknown
            if not locked:
                block(f"`{t[1:-1]}` changes files; start a unit with `af.py begin` first.")
            continue
        kind, rel = L.classify(root, Path(t))
        if kind in ("outside", "framework"):
            continue
        if kind in ("protected", "state", "guardrails", "reviews"):
            block(f"{rel} may not be written from Bash.")
        if not locked and ignored(root, rel):
            continue                                   # node_modules, build output, logs
        source_write(root, rel)
    sys.exit(0)


def main():
    try:
        p = json.load(sys.stdin)
        if not isinstance(p, dict):
            raise ValueError("payload is not a JSON object")
    except (json.JSONDecodeError, ValueError):
        proj = os.environ.get("CLAUDE_PROJECT_DIR")
        if proj and (Path(proj) / ".atomforge" / "state.json").exists():
            block("the hook input is not a JSON object; blocking to be safe (fail closed).")
        sys.exit(0)
    root = Path(os.environ.get("CLAUDE_PROJECT_DIR") or p.get("cwd") or ".").resolve()
    state_p = root / ".atomforge" / "state.json"
    if not state_p.exists():
        sys.exit(0)                                    # not an AtomForge project
    try:
        state = L.read_json(state_p)
    except (OSError, json.JSONDecodeError):
        state = None
    if state is not None and (state.get("gate") or {}).get("enabled") is False:
        sys.exit(0)
    tool, ti = p.get("tool_name"), p.get("tool_input")
    if tool in ("Bash", "Edit", "Write", "MultiEdit", "NotebookEdit") and not isinstance(ti, dict):
        block(f"{tool} hook input has no tool_input object; blocking to be safe (fail closed).")
    ti = ti or {}
    if tool == "PowerShell":
        block("the PowerShell tool is not checked by the AtomForge gate; use the Bash tool (Git Bash) "
              "in this project.")
    if tool == "Bash":
        gate_bash(root, state, ti.get("command") or "", Path(p.get("cwd") or root).resolve())
    if tool in ("Edit", "Write", "MultiEdit", "NotebookEdit"):
        f = ti.get("file_path") or ti.get("notebook_path")
        if not f:
            block(f"{tool} hook input names no file_path/notebook_path; blocking to be safe.")
        gate_file(root, state, f, tool, ti)
    sys.exit(0)


if __name__ == "__main__":
    # Claude Code treats any exit code other than 2 as "allow". An unexpected error inside
    # the gate must therefore block (fail closed), never crash with exit 1.
    try:
        main()
    except SystemExit:
        raise
    except Exception as e:  # noqa: BLE001
        block(f"internal error ({type(e).__name__}: {e}); blocking to be safe. "
              "A human can set \"gate\": {\"enabled\": false} in state.json while it is fixed.")

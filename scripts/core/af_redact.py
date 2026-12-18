"""af_redact.py: strip credentials from command lines before anything is persisted.

Used by af-test.sh and af-toolcall-hook.sh. Best-effort pattern matching: it reduces what
lands in evidence files; it does not make it safe to put secrets on a command line. Keep
secrets in the environment or your approved secrets manager.
"""
import hashlib
import re

R = "[REDACTED]"
_PATTERNS = [
    # URL userinfo: scheme://user:pass@host
    (re.compile(r"(\b[a-zA-Z][a-zA-Z0-9+.-]*://)[^/\s:@]+:[^/\s@]+@"), r"\1" + R + "@"),
    # Authorization headers / bearer and basic tokens
    (re.compile(r"(?i)\b(bearer|basic|token)\s+[A-Za-z0-9._~+/=-]{6,}"), r"\1 " + R),
    # --password=x, --api-key x, --token=x, -p<pass> (mysql style, attached value only)
    (re.compile(r"(?i)(--?[\w-]*(?:pass(?:word|wd)?|secret|token|api[-_]?key|auth|credential)[\w-]*)(=|\s+)"
                r"(\"[^\"]*\"|'[^']*'|\S+)"), r"\1\2" + R),
    (re.compile(r"(?<=\s)-p(?!\s)\S+"), "-p" + R),
    # NAME=value assignments (env prefixes, export, inline vars): value always dropped
    (re.compile(r"(?<![\w./-])([A-Za-z_][A-Za-z0-9_]*)=(\"[^\"]*\"|'[^']*'|[^\s;&|]+)"), r"\1=" + R),
    # Well-known token shapes
    (re.compile(r"\bAKIA[0-9A-Z]{16}\b"), R),
    (re.compile(r"\bgh[pousr]_[A-Za-z0-9]{20,}\b"), R),
    (re.compile(r"\bxox[abprs]-[A-Za-z0-9-]{10,}\b"), R),
    (re.compile(r"\bsk-(?:ant-)?[A-Za-z0-9_-]{20,}\b"), R),
    (re.compile(r"\beyJ[\w-]{8,}\.[\w-]{8,}\.[\w-]{8,}\b"), R),
    (re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----.*?(-----END [A-Z ]*PRIVATE KEY-----|$)", re.S), R),
]


def redact(text):
    if not text:
        return text
    for pat, rep in _PATTERNS:
        text = pat.sub(rep, text)
    return text


def sha256(text):
    return hashlib.sha256((text or "").encode("utf-8")).hexdigest()


if __name__ == "__main__":
    import sys
    print(redact(" ".join(sys.argv[1:])))

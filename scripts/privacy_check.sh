#!/usr/bin/env bash
# Scan the repository for sensitive information.
# Private terms are loaded from a file outside the repository so that the
# published checker does not itself disclose those terms.
#
# Usage:
#   ./scripts/privacy_check.sh [--require-private]
#   PRIVACY_BLOCKLIST=/path/to/blocklist.txt ./scripts/privacy_check.sh
#
# Blocklist format: one term per line. Lines starting with # are comments.
# Prefix a term with ~ to match it anywhere, including inside other words.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REQUIRE_PRIVATE=0

for arg in "$@"; do
  case "$arg" in
    --require-private) REQUIRE_PRIVATE=1 ;;
    -h|--help) sed -n '2,11p' "$0"; exit 0 ;;
    *) echo "Unknown argument: $arg" >&2; exit 2 ;;
  esac
done

if ! command -v python3 >/dev/null 2>&1; then
  echo "python3 is required to run the privacy check." >&2
  exit 2
fi

BLOCKLIST="${PRIVACY_BLOCKLIST:-}"
if [[ -z "$BLOCKLIST" && -f "$ROOT/../finance-os-private/blocklist.txt" ]]; then
  BLOCKLIST="$ROOT/../finance-os-private/blocklist.txt"
fi
if [[ -n "$BLOCKLIST" && ! -r "$BLOCKLIST" ]]; then
  echo "Private blocklist cannot be read." >&2
  exit 2
fi
if [[ "$REQUIRE_PRIVATE" -eq 1 && -z "$BLOCKLIST" ]]; then
  echo "A private blocklist is required but was not provided." >&2
  exit 2
fi
ROOT="$ROOT" BLOCKLIST="$BLOCKLIST" python3 - <<'PY'
import os
import re
import subprocess
import sys
import unicodedata
from pathlib import Path

root = Path(os.environ["ROOT"]).resolve()
blocklist = os.environ.get("BLOCKLIST", "")

def normalize(text):
    text = unicodedata.normalize("NFKD", text)
    return "".join(c for c in text if not unicodedata.combining(c)).casefold()

private = []
if blocklist:
    path = Path(blocklist).resolve()
    if path == root or root in path.parents:
        print("The private blocklist must be stored outside the repository.", file=sys.stderr)
        sys.exit(2)
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        term = line.strip()
        if not term or term.startswith("#"):
            continue
        anywhere = term.startswith("~")
        if anywhere:
            term = term[1:].strip()
        parts = [p for p in re.split(r"[\W_]+", normalize(term)) if p]
        if not parts:
            continue
        body = r"[\W_]*".join(re.escape(p) for p in parts)
        if not anywhere:
            body = r"(?<![a-z0-9])" + body + r"(?![a-z0-9])"
        private.append((f"private term #{number}", re.compile(body)))
    if not private:
        print("The private blocklist is empty.", file=sys.stderr)
        sys.exit(2)

patterns = {
    "email address": r"[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}",
    "private key": r"-----BEGIN [A-Z ]*PRIVATE KEY-----",
    "JWT": r"\beyJ[A-Z0-9_-]{8,}\.[A-Z0-9_-]{8,}\.[A-Z0-9_-]{8,}",
    "Supabase key": r"\bsb_(?:secret|publishable)_[A-Z0-9_-]{8,}",
    "Supabase access token": r"\bsbp_[A-Z0-9]{16,}",
    "Supabase project URL": r"\b[a-z0-9-]+\.supabase\.(?:co|in|net)\b",
    "GitHub token": r"\b(?:gh[pousr]_[A-Z0-9]{20,}|github_pat_[A-Z0-9_]{20,})",
    "API key": r"\b(?:sk-[A-Z0-9_-]{16,}|sk_(?:live|test)_[A-Z0-9]{10,}|AKIA[A-Z0-9]{16}|AIza[A-Z0-9_-]{30,}|xox[baprs]-[A-Z0-9-]{10,})",
    "assigned secret": r"""(?i)\b(?:password|passwd|secret|api[_-]?key|access[_-]?token|client[_-]?secret)\b\s*[:=]\s*['"][^'"\s]{8,}['"]""",
    "credential in URL": r"[a-z][a-z0-9+.-]*://[^\s/:@]+:[^\s/@]+@",
    "US social security number": r"(?<!\d)\d{3}-\d{2}-\d{4}(?!\d)",
    "US employer identification number": r"(?i)\bEIN\b\s*[:#]?\s*\d{2}-?\d{7}",
    "Brazilian CPF": r"(?<!\d)\d{3}\.\d{3}\.\d{3}-\d{2}(?!\d)",
    "Brazilian CNPJ": r"(?<!\d)\d{2}\.\d{3}\.\d{3}/\d{4}-\d{2}(?!\d)",
    "phone number": r"(?<!\w)\+\d{1,3}[\s().-]*\d{2,4}[\s().-]*\d{3,5}[\s.-]*\d{3,5}(?!\w)",
    "long numeric identifier": r"(?<![A-Za-z0-9])\d{9,}(?![A-Za-z0-9])",
    "internal or local path": r"/(?:home|Users|workspace|cursor/stores)/[^\s'\"<>]+",
    "em dash": "\u2014",
}
compiled = [
    (name, re.compile(rx, re.IGNORECASE if name in ("email address", "Supabase project URL") else 0))
    for name, rx in patterns.items()
]

uuid_rx = re.compile(r"\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\b", re.I)
demo_uuid = re.compile(r"^00000000-0000-4000-\d{4}-\d{12}$")
url_rx = re.compile(r"""https?://[^\s<>()\[\]'"]+""", re.I)
allowed_urls = (
    "https://supabase.com/docs/",
    "http://localhost:54321",
)

findings = []

def scan(label, text):
    for lineno, line in enumerate(text.splitlines(), 1):
        norm = normalize(line)
        for name, rx in private:
            if rx.search(norm):
                findings.append((label, lineno, name))
        for name, rx in compiled:
            candidate = line
            if name == "long numeric identifier":
                # Only the reserved, obviously fictional demo identifiers are exempt.
                candidate = uuid_rx.sub(
                    lambda m: "" if demo_uuid.fullmatch(m.group(0)) else m.group(0),
                    candidate,
                )
                if label.startswith("git object ") and re.match(r"^(author|committer|Co-authored-by:) ", candidate):
                    # Git hosting identities and commit timestamps are metadata, not repository content.
                    candidate = re.sub(r"<[^>]+>", "<>", candidate)
                    candidate = re.sub(r"> \d{10} [+-]\d{4}$", ">", candidate)
            if name == "email address" and label.startswith("git object "):
                # Commit identity trailers come from Git hosting metadata.
                # Working-tree files are still scanned for email addresses.
                if candidate.startswith(("author ", "committer ", "Co-authored-by: ")):
                    candidate = re.sub(r"<[^>]+>", "<>", candidate)
            if rx.search(candidate):
                findings.append((label, lineno, name))
        for match in uuid_rx.finditer(line):
            if not demo_uuid.fullmatch(match.group(0)):
                findings.append((label, lineno, "non-demo UUID"))
        for match in url_rx.finditer(line):
            url = match.group(0)
            if not any(url.startswith(allowed) for allowed in allowed_urls):
                findings.append((label, lineno, "unexpected URL"))

count = 0
for base, dirs, files in os.walk(root, followlinks=False):
    dirs[:] = sorted(d for d in dirs if not (Path(base) == root and d == ".git"))
    for d in list(dirs):
        p = Path(base) / d
        if p.is_symlink():
            findings.append((str(p.relative_to(root)), 0, "symbolic link"))
            dirs.remove(d)
    for name in sorted(files):
        p = Path(base) / name
        rel = str(p.relative_to(root))
        count += 1
        scan(rel + " (filename)", rel)
        if p.is_symlink():
            findings.append((rel, 0, "symbolic link"))
            continue
        try:
            data = p.read_bytes()
        except OSError:
            findings.append((rel, 0, "unreadable file"))
            continue
        scan(rel, data.decode("utf-8", errors="replace"))

# Include Git history and commit metadata, which are also published on push.
if (root / ".git").exists():
    try:
        objects = subprocess.check_output(
            ["git", "-C", str(root), "rev-list", "--objects", "--all"],
            stderr=subprocess.DEVNULL, text=True
        )
        for entry in objects.splitlines():
            oid = entry.split(" ", 1)[0]
            kind = subprocess.check_output(["git", "-C", str(root), "cat-file", "-t", oid], text=True).strip()
            if kind in ("blob", "commit", "tag"):
                data = subprocess.check_output(["git", "-C", str(root), "cat-file", "-p", oid])
                scan("git object " + oid[:12], data.decode("utf-8", errors="replace"))
    except subprocess.CalledProcessError:
        print("Could not scan Git history.", file=sys.stderr)
        sys.exit(2)

if findings:
    print(f"Privacy check FAILED: {len(findings)} finding(s).", file=sys.stderr)
    for label, lineno, name in findings:
        safe_label = label
        for _, rx in private:
            safe_label = rx.sub("[redacted]", normalize(safe_label))
        print(f"  {safe_label}:{lineno}: {name}", file=sys.stderr)
    sys.exit(1)

mode = f"{len(private)} private terms and generic patterns" if blocklist else "generic patterns only; no private blocklist provided"
print(f"Privacy check passed: {count} files scanned, 0 findings ({mode}).")
PY

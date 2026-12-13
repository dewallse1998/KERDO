#!/usr/bin/env python3
"""Small stdlib-only secret scanner for the public Kerdo repository.

Reports file and line numbers only; secret values are never printed.
This is defense in depth, not a substitute for GitHub secret scanning.
"""
from __future__ import annotations

import argparse
import base64
import json
import os
import re
import sys
from pathlib import Path
from typing import Iterable

SKIP_DIRS = {
    ".git", ".dart_tool", ".idea", ".pytest_cache", ".venv", "venv",
    "node_modules", "build", "dist", "coverage", ".gradle", "Pods", "__pycache__",
}
SKIP_SUFFIXES = {
    ".apk", ".aab", ".jar", ".class", ".so", ".dll", ".exe", ".png",
    ".jpg", ".jpeg", ".webp", ".gif", ".ico", ".pdf", ".zip", ".7z",
    ".mp4", ".mov", ".woff", ".woff2", ".ttf", ".otf",
}
MAX_FILE_BYTES = 5 * 1024 * 1024

PATTERNS: tuple[tuple[str, re.Pattern[str]], ...] = (
    ("private-key", re.compile(r"-----BEGIN (?:RSA |EC |OPENSSH |DSA )?PRIVATE KEY-----")),
    ("github-token", re.compile(r"\b(?:gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{30,})\b")),
    ("stripe-secret", re.compile(r"\bsk_(?:live|test)_[A-Za-z0-9]{16,}\b")),
    ("supabase-secret-key", re.compile(r"\bsb_secret_[A-Za-z0-9_-]{20,}\b")),
    (
        "sensitive-assignment",
        re.compile(
            r"(?i)\b(?:SUPABASE_SERVICE_ROLE_KEY|SUPABASE_DB_PASSWORD|"
            r"STRIPE_SECRET_KEY|PAYMENT_SECRET_KEY|WEBHOOK_SECRET|DATABASE_URL)"
            r"\s*[:=]\s*['\"]?([^\s'\"<>]{8,})"
        ),
    ),
)
PLACEHOLDERS = {
    "your_secret_here", "replace_me", "changeme", "example_secret",
    "<redacted>", "placeholder", "xxxxxxxx", "your-key-here",
}


def _looks_like_service_role_jwt(candidate: str) -> bool:
    """Detect legacy Supabase JWTs whose payload explicitly says role=service_role."""
    parts = candidate.split(".")
    if len(parts) != 3:
        return False
    try:
        payload = parts[1] + "=" * (-len(parts[1]) % 4)
        decoded = base64.urlsafe_b64decode(payload.encode("ascii"))
        data = json.loads(decoded.decode("utf-8"))
        return isinstance(data, dict) and data.get("role") == "service_role"
    except (ValueError, UnicodeError):
        return False


def iter_text_files(root: Path) -> Iterable[Path]:
    for current, dirs, files in os.walk(root):
        dirs[:] = sorted(d for d in dirs if d not in SKIP_DIRS)
        for name in sorted(files):
            path = Path(current) / name
            if path.is_symlink() or path.suffix.lower() in SKIP_SUFFIXES:
                continue
            try:
                if path.stat().st_size > MAX_FILE_BYTES:
                    continue
                raw = path.read_bytes()
            except OSError:
                continue
            if b"\x00" in raw:
                continue
            yield path


def scan_text(text: str) -> list[tuple[int, str]]:
    findings: list[tuple[int, str]] = []
    for line_number, line in enumerate(text.splitlines(), start=1):
        for label, pattern in PATTERNS:
            match = pattern.search(line)
            if not match:
                continue
            if label == "sensitive-assignment":
                value = match.group(1).strip("\'\";,")
                if value.lower() in PLACEHOLDERS or value.startswith("$" + "{") or value.startswith("<"):
                    continue
                if _looks_like_service_role_jwt(value):
                    findings.append((line_number, "supabase-service-role-jwt"))
                elif "service_role" in line.lower() and value.count(".") == 2:
                    findings.append((line_number, "supabase-service-role-value"))
                else:
                    findings.append((line_number, label))
            else:
                findings.append((line_number, label))
        for token in re.findall(r"\beyJ[A-Za-z0-9_-]{20,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\b", line):
            if _looks_like_service_role_jwt(token):
                findings.append((line_number, "supabase-service-role-jwt"))
    return sorted(set(findings))


def scan_path(root: Path) -> list[tuple[Path, int, str]]:
    findings: list[tuple[Path, int, str]] = []
    for path in iter_text_files(root):
        try:
            content = path.read_text(encoding="utf-8")
        except (OSError, UnicodeError):
            continue
        for line_number, label in scan_text(content):
            findings.append((path.relative_to(root), line_number, label))
    return findings


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("path", nargs="?", default=".", help="directory to scan")
    parser.add_argument("--fail-on-findings", action="store_true", help="return exit code 1 when findings exist")
    args = parser.parse_args()
    root = Path(args.path).resolve()
    if not root.is_dir():
        print(f"error: not a directory: {root}", file=sys.stderr)
        return 2
    findings = scan_path(root)
    if findings:
        print("Potential secrets found (values intentionally hidden):")
        for path, line, label in findings:
            print(f"  {path}:{line}: {label}")
    else:
        print("Secret scan passed: no configured high-confidence patterns found.")
    return 1 if findings and args.fail_on_findings else 0


if __name__ == "__main__":
    raise SystemExit(main())

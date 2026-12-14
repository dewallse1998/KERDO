#!/usr/bin/env python3
"""Stdlib-only high-confidence secret scanner for the public Kerdo repository.

Reports file and line numbers only; secret values are never printed.
Scans the current working tree and, optionally, all reachable Git history blobs.
This is defense in depth, not a substitute for GitHub secret scanning or rotation.
"""
from __future__ import annotations

import argparse
import base64
import json
import os
import re
import subprocess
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
    ("gitlab-token", re.compile(r"\bglpat-[A-Za-z0-9_-]{20,}\b")),
    ("aws-access-key", re.compile(r"\b(?:AKIA|ASIA)[A-Z0-9]{16}\b")),
    ("slack-token", re.compile(r"\bxox[baprs]-[A-Za-z0-9-]{10,}\b")),
    ("npm-token", re.compile(r"\bnpm_[A-Za-z0-9]{36}\b")),
    ("pypi-token", re.compile(r"\bpypi-[A-Za-z0-9_-]{30,}\b")),
    ("google-api-key", re.compile(r"\bAIza[0-9A-Za-z_-]{35}\b")),
    ("stripe-secret", re.compile(r"\bsk_(?:live|test)_[A-Za-z0-9]{16,}\b")),
    ("stripe-webhook-secret", re.compile(r"\bwhsec_[A-Za-z0-9]{20,}\b")),
    ("supabase-secret-key", re.compile(r"\bsb_secret_[A-Za-z0-9_-]{20,}\b")),
    (
        "sensitive-assignment",
        re.compile(
            r"(?i)\b(?:SUPABASE_SERVICE_ROLE_KEY|SUPABASE_ACCESS_TOKEN|SUPABASE_DB_PASSWORD|"
            r"STRIPE_SECRET_KEY|PAYMENT_SECRET_KEY|WEBHOOK_SECRET|DATABASE_URL|"
            r"AWS_SECRET_ACCESS_KEY|AWS_SESSION_TOKEN|ANDROID_KEYSTORE_PASSWORD|"
            r"KEYSTORE_PASSWORD|PRIVATE_SIGNING_KEY)"
            r"\s*[:=]\s*['\"]?([^\s'\"<>]{8,})"
        ),
    ),
)
PLACEHOLDERS = {
    "your_secret_here", "replace_me", "changeme", "example_secret",
    "<redacted>", "placeholder", "xxxxxxxx", "your-key-here",
}


def _looks_like_placeholder(value: str) -> bool:
    normalized = value.strip().strip("'\";,")
    lowered = normalized.lower()
    return (
        lowered in PLACEHOLDERS
        or normalized.startswith("${")
        or normalized.startswith("$")
        or normalized.startswith("%")
        or normalized.startswith("<")
        or lowered.startswith("your_")
        or lowered.startswith("example_")
    )


def _looks_like_service_role_jwt(candidate: str) -> bool:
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


def _skip_relative_path(path: str) -> bool:
    parts = Path(path).parts
    return any(part in SKIP_DIRS for part in parts) or Path(path).suffix.lower() in SKIP_SUFFIXES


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
                value = match.group(1)
                if _looks_like_placeholder(value):
                    continue
                if _looks_like_service_role_jwt(value):
                    findings.append((line_number, "supabase-service-role-jwt"))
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


def scan_git_history(root: Path) -> list[tuple[str, int, str]]:
    """Scan reachable historical blobs in the local clone; checkout full history first."""
    listing = subprocess.run(
        ["git", "-C", str(root), "rev-list", "--objects", "--all"],
        check=False, capture_output=True,
    )
    if listing.returncode != 0:
        message = listing.stderr.decode("utf-8", errors="replace").strip()
        raise RuntimeError(message or "git rev-list failed")

    objects: dict[str, str] = {}
    for raw_line in listing.stdout.splitlines():
        try:
            oid, path = raw_line.decode("utf-8").split(" ", 1)
        except (UnicodeError, ValueError):
            continue
        if not _skip_relative_path(path):
            objects.setdefault(oid, path)
    if not objects:
        return []

    request = ("\n".join(objects) + "\n").encode("ascii")
    batch = subprocess.run(
        ["git", "-C", str(root), "cat-file", "--batch"],
        input=request, check=False, capture_output=True,
    )
    if batch.returncode != 0:
        message = batch.stderr.decode("utf-8", errors="replace").strip()
        raise RuntimeError(message or "git cat-file --batch failed")

    data = batch.stdout
    offset = 0
    findings: list[tuple[str, int, str]] = []
    while offset < len(data):
        header_end = data.find(b"\n", offset)
        if header_end < 0:
            break
        header = data[offset:header_end].decode("ascii", errors="replace").split()
        offset = header_end + 1
        if len(header) != 3:
            continue
        try:
            size = int(header[2])
        except ValueError:
            break
        object_payload = data[offset:offset + size]
        offset += size + 1  # Advance past every object, including trees and commits.
        if header[1] != "blob":
            continue
        blob = object_payload
        if size > MAX_FILE_BYTES or b"\x00" in blob:
            continue
        try:
            text = blob.decode("utf-8")
        except UnicodeError:
            continue
        path = objects.get(header[0], "unknown-path")
        for line_number, label in scan_text(text):
            findings.append((f"git-history:{path}", line_number, label))
    return sorted(set(findings))


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("path", nargs="?", default=".", help="directory to scan")
    parser.add_argument("--fail-on-findings", action="store_true", help="return exit code 1 when findings exist")
    parser.add_argument("--git-history", action="store_true", help="also scan all reachable Git history blobs")
    args = parser.parse_args()
    root = Path(args.path).resolve()
    if not root.is_dir():
        print(f"error: not a directory: {root}", file=sys.stderr)
        return 2

    findings: list[tuple[str, int, str]] = [
        (str(path), line, label) for path, line, label in scan_path(root)
    ]
    if args.git_history:
        try:
            findings.extend(scan_git_history(root))
        except RuntimeError as error:
            print(f"error: Git history scan failed: {error}", file=sys.stderr)
            return 2

    if findings:
        print("Potential secrets found (values intentionally hidden):")
        for path, line, label in sorted(set(findings)):
            print(f"  {path}:{line}: {label}")
    else:
        print("Secret scan passed: no configured high-confidence patterns found.")
    return 1 if findings and args.fail_on_findings else 0


if __name__ == "__main__":
    raise SystemExit(main())

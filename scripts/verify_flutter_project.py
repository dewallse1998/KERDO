"""Preflight structural checks for the Kerdo Flutter Android project.

This verifies only the expected source layout. It does not run Flutter or test
that the application builds; GitHub Actions performs those checks afterwards.
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

REQUIRED_FILES = (
    "pubspec.yaml",
    "lib/main.dart",
    "android/app/src/main/AndroidManifest.xml",
)
REQUIRED_DIRS = (
    "test",
    "supabase/migrations",
)


def inspect_project(root: Path) -> list[str]:
    """Return all structural problems; an empty list means layout checks pass."""
    problems: list[str] = []
    for relative in REQUIRED_FILES:
        candidate = root / relative
        if not candidate.is_file():
            problems.append(f"missing required file: {relative}")
        elif relative in {"pubspec.yaml", "lib/main.dart"} and candidate.stat().st_size == 0:
            problems.append(f"required file is empty: {relative}")

    for relative in REQUIRED_DIRS:
        candidate = root / relative
        if not candidate.is_dir():
            problems.append(f"missing required directory: {relative}")

    test_root = root / "test"
    if test_root.is_dir():
        dart_tests = list(test_root.rglob("*_test.dart"))
        if not dart_tests:
            problems.append("no Dart test file matching test/**/*_test.dart")

    migration_root = root / "supabase" / "migrations"
    if migration_root.is_dir():
        migrations = sorted(migration_root.glob("*.sql"))
        if not migrations:
            problems.append("no SQL migration found in supabase/migrations")

    return problems


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("path", nargs="?", default=".", help="Flutter project root")
    args = parser.parse_args()
    root = Path(args.path).resolve()
    if not root.is_dir():
        print(f"error: project root is not a directory: {root}", file=sys.stderr)
        return 2

    problems = inspect_project(root)
    if problems:
        print("Flutter project structure is incomplete:")
        for problem in problems:
            print(f"  - {problem}")
        return 1

    print("Flutter project structure preflight passed.")
    print("Note: this does not replace flutter analyze, flutter test, or Android build.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

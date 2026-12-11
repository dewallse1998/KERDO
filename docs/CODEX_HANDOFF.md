# Codex handoff

## Start here

1. Read `AGENTS.md`, `docs/PROJECT_STATUS.md`, `docs/ROADMAP.md`, and `docs/SECURITY_CHECKLIST.md`.
2. Inspect current branch, git status, recent commits, and repository file tree.
3. The initial repository commit contains coordination scaffolding only. Import the authoritative Flutter application from the owner's Windows workspace before app implementation.
4. Do not treat this repository's initial commit as a replacement for local project source.
5. Preserve existing workspace changes. Create a backup/branch before source import or structural changes.

## First execution after source import

- Verify `pubspec.yaml`, `lib/`, `test/`, `android/`, `supabase/migrations/`, and SQL tests exist.
- Compare the local source's documented version with the previously reported 0.2.0+4 debug APK, but inspect actual pubspec/build configuration instead of assuming they match.
- Run baseline `flutter pub get`, format check, `flutter analyze`, `flutter test`, and debug build.
- Record command output, exit codes, and exact test count.
- Inspect all migrations and security tests before applying them to a disposable local/dev database.
- Prioritize duplicate booking protection, trusted provider-role approval, RLS isolation, and wallet ledger invariants.
- Keep real payments disabled until provider sandbox credentials and a tested server-side webhook implementation exist.

## Handoff report format

Update `docs/PROJECT_STATUS.md` with:
- verified facts and evidence;
- completed implementation;
- tests actually executed and exit codes;
- tests skipped and why;
- security findings and their remediation status;
- blockers requiring owner input;
- next exact action.

Do not inflate percentages. Never report a mocked or static check as production verification.

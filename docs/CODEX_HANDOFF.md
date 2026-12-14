# Codex handoff

## Start here

1. Read `AGENTS.md`, `docs/PROJECT_STATUS.md`, `docs/ROADMAP.md`, and `docs/SECURITY_CHECKLIST.md`.
2. Inspect current branch, git status, recent commits, and repository file tree.
3. The initial repository commit contains coordination scaffolding only. Import the authoritative Flutter application from the owner's Windows workspace before app implementation.
4. Do not treat this repository's initial commit as a replacement for local project source.
5. Preserve existing workspace changes. Create a backup/branch before source import or structural changes.

## Connect the Windows Codex workspace safely

Repository remote: `https://github.com/dewallse1998/KERDO.git`  
Collaboration branch: `KERDO`

Before connecting or pulling:
1. Run `git status --short`, `git branch --show-current`, and `git remote -v` in the existing Kerdo workspace.
2. Preserve every uncommitted file. Create a timestamped backup or a local safety branch before changing remotes or branches.
3. If the workspace already has a Git remote, inspect it and its history. Do not replace it blindly.
4. Fetch `origin` and inspect `origin/KERDO` and its file tree before merging.
5. Reconcile files and histories deliberately. Never use `git reset --hard`, `git clean -fd`, force-push, or blind overwrite to make the trees match.
6. Keep the local source authoritative if it is newer than the assistant-prepared baseline; bring its current source into this public repository only after secret scanning.
7. Push a normal commit to a dedicated synchronization branch or open a pull request when history conflicts need review.

The repository is intentionally public by owner instruction. That does not authorize uploading secrets, signing keys, production data, machine-local configuration, or user personal data.

## First execution after source import

- Verify `pubspec.yaml`, `lib/`, `test/`, `android/`, `supabase/migrations/`, and SQL tests exist.
- Compare the local source's documented version with the previously reported 0.2.0+4 debug APK, but inspect actual pubspec/build configuration instead of assuming they match.
- Run `python scripts/security_scan.py . --fail-on-findings --git-history` from a full clone before pushing/importing files.
- Run `python scripts/verify_flutter_project.py .` to validate the Android/Flutter/test/Supabase layout.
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

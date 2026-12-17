# Windows source recovery and safe synchronization

## Current repository evidence

The default branch `KERDO` does not contain the Flutter project root. However, branch `feat/flutter-supabase-app-flows` (PR #23) contains a substantial **repository candidate**:

- `pubspec.yaml`
- `lib/main.dart` and `lib/src/`
- `android/gradlew` and Android Gradle wrapper files
- Flutter CI steps for dependency resolution, formatting, analysis, tests, and a debug APK build

This candidate is not proven to be the latest source from the owner's Windows machine. Do not overwrite the Windows workspace with it, and do not call it authoritative until the owner confirms its provenance or the local workspace is compared.

## Safe owner-side capture (PowerShell)

Run these commands **from the existing Kerdo project folder**. They are read-only except for creating a backup copy.

```powershell
# 1. Confirm you are in the existing project folder
Get-Location

# 2. Record repository state before changing anything
git status --short --branch
git branch --show-current
git remote -v
git log -5 --oneline --decorate

# 3. Inventory the app source and platform files
Get-ChildItem -Force
Test-Path .\pubspec.yaml
Test-Path .\lib\main.dart
Test-Path .\android\gradlew
Get-ChildItem .\lib -Recurse -File -ErrorAction SilentlyContinue |
  Select-Object -ExpandProperty FullName

# 4. Make a timestamped backup OUTSIDE the project folder
$backup = Join-Path (Split-Path (Get-Location) -Parent) ("Kerdo-backup-" + (Get-Date -Format "yyyyMMdd-HHmmss"))
New-Item -ItemType Directory -Path $backup | Out-Null
Copy-Item . $backup -Recurse -Force
Write-Output "Backup created at: $backup"
```

Do not run `git reset`, `git clean`, force-push, or overwrite files as part of this capture. Keep the backup until the synchronized branch has passed CI.

## What to provide for comparison

Preferred: upload a ZIP of the backed-up project source, excluding generated and secret material:

- Exclude `.git/`, `.dart_tool/`, `build/`, `.gradle/`, and cache folders.
- Exclude `.env`, signing keystores, service-role keys, payment server keys, database passwords, and all other secrets.
- Keep `pubspec.yaml`, `pubspec.lock`, `lib/`, `test/`, `android/`, `assets/`, and Supabase migration/config files that are part of the actual project.
- If Git reports uncommitted changes, preserve them in the backup and do not discard them.

Alternatively, provide the output of the read-only inventory commands plus a source archive. Never paste credentials into chat.

## Reconciliation procedure after source is available

1. Compare the Windows source with PR #23 branch `feat/flutter-supabase-app-flows` and the historical snapshot audit.
2. Identify source-only changes, migration history, package identifiers, Android signing configuration, and assets.
3. Create a new synchronization branch from the selected base; preserve the existing PRs.
4. Apply only reviewed, non-secret source changes; run the repository secret scanner.
5. Run Flutter dependency resolution, format, analyze, widget/unit tests, and Android debug build in CI.
6. Reconcile the app schema with the `kerdo_` database migrations in a disposable development environment.
7. Do not deploy hosted or production Supabase, enable payouts, or run live payment transactions during source recovery.

## Acceptance criteria

- Owner confirms which Windows project folder and branch/version are authoritative.
- The synchronized source is committed on a reviewable branch without losing local work.
- Flutter CI executes (not skips) dependency resolution, format, analyze, tests, and debug APK build.
- Database/schema reconciliation and app integration are separately reviewed and tested.
- No secret or production data is committed.

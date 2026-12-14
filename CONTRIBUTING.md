# Contributing to Kerdo

## Before changing code
- Run `python scripts/security_scan.py . --fail-on-findings --git-history` from a full clone before adding or pushing files to this intentionally public repository; the same command runs in GitHub Actions.
- Review scanner findings manually; the scanner covers configured high-confidence patterns only and does not guarantee that every secret is detected.
- Read `AGENTS.md` and the relevant documents under `docs/`.
- Confirm the active branch and clean/dirty working tree.
- Do not overwrite local work or rewrite shared history.
- Keep changes small and explain the behavior being changed.

## Flutter change checklist
When Flutter source exists:
1. Run `flutter pub get`.
2. Run `dart format --output=none --set-exit-if-changed .`.
3. Run `flutter analyze`.
4. Run `flutter test --reporter expanded`.
5. Build `flutter build apk --debug` for Android-facing changes.
6. Add tests for regressions and update documentation.

## Database changes
- Add forward migrations; do not edit an already-applied migration in a shared environment.
- Test migrations on a disposable local or dedicated development database.
- Add RLS/pgTAP tests for new tables, columns, functions, and role transitions.
- Never run destructive migration/reset against production without explicit approval and backup verification.

## Pull requests
- Describe the user-visible change and trust boundary affected.
- Include test commands and actual results, including skipped checks.
- Call out migration order, manual setup, and any new environment variables.
- Never include credentials, service-role keys, payment secrets, private signing keys, APKs, or local machine configuration.

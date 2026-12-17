# Build Kerdo for Android

The Android Gradle project and wrapper are committed in this repository. GitHub Actions runs formatting, analysis, widget tests, and a debug APK build on each pull-request update.

## Local development

With Flutter stable installed:

```sh
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```

The debug APK is written to:

```
build/app/outputs/flutter-apk/app-debug.apk
```

## Supabase client configuration

The current Kerdo app embeds only the public Supabase project URL and publishable key as defaults in `lib/main.dart`. This lets CI and local debug builds connect to the hosted Kerdo project without requiring GitHub Secrets.

These values are public client configuration. Supabase Row Level Security and database grants remain the security boundary. Do not embed a database password, `SUPABASE_SERVICE_ROLE_KEY`, or `MIDTRANS_SERVER_KEY` in Flutter, Dart defines, repository variables, or an APK.

For an alternate environment, public values can override the defaults at build time:

```sh
flutter build apk --debug \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT_REF.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_SUPABASE_PUBLISHABLE_KEY
```

The source retains compatibility with the legacy `SUPABASE_ANON_KEY` define for older local builds.

## Release build

The current CI artifact is a **debug APK**, not a Play Store release. Release signing, production backend configuration, Midtrans production credentials, settlement reconciliation, and real-device acceptance testing remain separate release steps.

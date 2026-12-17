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

## Release build connected to Supabase

Use the public Supabase project URL and anon/publishable key at build time:

```sh
flutter build apk --release \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT_REF.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=YOUR_SUPABASE_ANON_KEY
```

Do not pass `SUPABASE_SERVICE_ROLE_KEY` or `MIDTRANS_SERVER_KEY` to Flutter or any APK build. Those secrets belong only in Supabase Edge Function secrets.

The current CI artifact is a **debug APK**, not a Play Store release. Release signing, production backend configuration, and real-device acceptance testing remain separate release steps.

## Build a Supabase-connected debug APK with GitHub Actions

The repository workflow can embed only the public client configuration into the debug APK. In the GitHub repository, open **Settings → Secrets and variables → Actions → New repository secret** and add:

- `SUPABASE_URL`: `https://stvybwaqrpkvwxufiijk.supabase.co`
- `SUPABASE_ANON_KEY`: the project's public anon/legacy key, or publishable key.

Then rerun **Flutter CI** for this branch or push a new commit. The uploaded `kerdo-debug-apk` artifact will be configured to connect to that Supabase project. If either setting is missing, CI deliberately creates an unconfigured debug APK and emits a warning rather than silently pretending the backend is connected.

These values are client configuration, not server credentials. Never add `SUPABASE_SERVICE_ROLE_KEY`, a database password, or `MIDTRANS_SERVER_KEY` to GitHub Actions build settings or Flutter build arguments.

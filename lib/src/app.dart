import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'features/auth/auth_screen.dart';
import 'features/navigation/main_navigation_shell.dart';
import 'theme/kerdo_theme.dart';

class KerdoApp extends StatelessWidget {
  const KerdoApp({required this.backendConfigured, super.key});
  final bool backendConfigured;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Kerdo',
        debugShowCheckedModeBanner: false,
        theme: KerdoTheme.light,
        home:
            backendConfigured ? const _AuthGate() : const _BackendSetupScreen(),
      );
}

class _AuthGate extends StatelessWidget {
  const _AuthGate();
  @override
  Widget build(BuildContext context) {
    final client = Supabase.instance.client;
    return StreamBuilder<AuthState>(
      stream: client.auth.onAuthStateChange,
      builder: (context, snapshot) {
        final session = snapshot.data?.session ?? client.auth.currentSession;
        return session == null
            ? const AuthScreen()
            : const MainNavigationShell();
      },
    );
  }
}

class _BackendSetupScreen extends StatelessWidget {
  const _BackendSetupScreen();
  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
            child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.cloud_off_rounded, size: 48),
            const SizedBox(height: 16),
            Text('Kerdo belum terhubung',
                style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 8),
            const Text(
                'Konfigurasi Supabase belum tersedia. Jalankan dengan SUPABASE_URL dan SUPABASE_ANON_KEY melalui --dart-define. Jangan masukkan service-role key ke aplikasi.',
                textAlign: TextAlign.center),
          ]),
        )),
      );
}

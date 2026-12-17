import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'src/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://stvybwaqrpkvwxufiijk.supabase.co',
  );
  const publishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: 'sb_publishable_NTRYdWfB9RhYs_3-cKU1Aw_cENnBlXk',
  );
  // Keep compatibility with older local builds that provide the legacy anon define.
  const legacyAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  final key = legacyAnonKey.isNotEmpty ? legacyAnonKey : publishableKey;
  final configured = url.isNotEmpty && key.isNotEmpty;
  if (configured) {
    await Supabase.initialize(url: url, publishableKey: key);
  }
  runApp(KerdoApp(backendConfigured: configured));
}

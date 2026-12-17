import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'src/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const url = String.fromEnvironment('SUPABASE_URL');
  const publishableKey =
      String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  // Keep compatibility with existing local builds using the legacy anon name.
  const legacyAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  final key = publishableKey.isNotEmpty ? publishableKey : legacyAnonKey;
  final configured = url.isNotEmpty && key.isNotEmpty;
  if (configured) {
    await Supabase.initialize(url: url, publishableKey: key);
  }
  runApp(KerdoApp(backendConfigured: configured));
}

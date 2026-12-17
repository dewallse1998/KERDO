import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'src/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const url = String.fromEnvironment('SUPABASE_URL');
  const key = String.fromEnvironment('SUPABASE_ANON_KEY');
  final configured = url.isNotEmpty && key.isNotEmpty;
  if (configured) await Supabase.initialize(url: url, anonKey: key);
  runApp(KerdoApp(backendConfigured: configured));
}

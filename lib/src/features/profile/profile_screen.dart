import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'provider_screen.dart';
import 'admin_review_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _name = TextEditingController();
  bool _loading = true, _saving = false, _isAdmin = false;
  String? _message;
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final user = Supabase.instance.client.auth.currentUser!;
      final row = await Supabase.instance.client
          .from('kerdo_profiles')
          .select('display_name')
          .eq('user_id', user.id)
          .maybeSingle();
      _name.text = (row?['display_name'] as String?) ??
          (user.userMetadata?['display_name'] as String? ?? '');
      try {
        _isAdmin =
            await Supabase.instance.client.rpc('kerdo_is_admin') as bool? ??
                false;
      } catch (_) {
        _isAdmin = false;
      }
    } catch (_) {
      _message = 'Profil belum dapat dimuat. Coba lagi nanti.';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _message = null;
    });
    try {
      final uid = Supabase.instance.client.auth.currentUser!.id;
      await Supabase.instance.client
          .from('kerdo_profiles')
          .update({'display_name': _name.text.trim()}).eq('user_id', uid);
      if (mounted) setState(() => _message = 'Profil berhasil diperbarui.');
    } catch (_) {
      if (mounted)
        setState(() => _message = 'Profil gagal disimpan. Coba lagi.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Profil')),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(padding: const EdgeInsets.all(20), children: [
                const CircleAvatar(
                    radius: 36, child: Icon(Icons.person, size: 36)),
                const SizedBox(height: 20),
                Text(
                    'Email: ${Supabase.instance.client.auth.currentUser?.email ?? '-'}'),
                const SizedBox(height: 16),
                TextField(
                    controller: _name,
                    decoration: const InputDecoration(
                        labelText: 'Nama tampilan',
                        border: OutlineInputBorder())),
                if (_message != null)
                  Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(_message!)),
                const SizedBox(height: 16),
                FilledButton(
                    onPressed: _saving ? null : _save,
                    child: _saving
                        ? const CircularProgressIndicator()
                        : const Text('Simpan profil')),
                const SizedBox(height: 12),
                if (_isAdmin) ...[
                  OutlinedButton.icon(
                      onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                              builder: (_) => const AdminReviewScreen())),
                      icon: const Icon(Icons.admin_panel_settings_outlined),
                      label: const Text('Verifikasi penyedia')),
                  const SizedBox(height: 12),
                ],
                OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                            builder: (_) => const ProviderScreen())),
                    icon: const Icon(Icons.storefront_outlined),
                    label: const Text('Kelola akun penyedia')),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                    onPressed: () async {
                      await Supabase.instance.client.auth.signOut();
                    },
                    icon: const Icon(Icons.logout),
                    label: const Text('Keluar')),
              ]),
      );
}

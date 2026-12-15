import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ProviderScreen extends StatefulWidget {
  const ProviderScreen({super.key});
  @override
  State<ProviderScreen> createState() => _ProviderScreenState();
}

class _ProviderScreenState extends State<ProviderScreen> {
  final _business = TextEditingController();
  final _about = TextEditingController();
  final _title = TextEditingController();
  final _details = TextEditingController();
  final _price = TextEditingController();
  bool _loading = true, _saving = false, _approved = false;
  Map<String, dynamic>? _application;
  List<Map<String, dynamic>> _services = [];
  String? _message;
  SupabaseClient get _db => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _business.dispose();
    _about.dispose();
    _title.dispose();
    _details.dispose();
    _price.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _message = null;
    });
    try {
      final uid = _db.auth.currentUser!.id;
      final account = await _db
          .from('kerdo_provider_accounts')
          .select('user_id')
          .eq('user_id', uid)
          .maybeSingle();
      final application = await _db
          .from('kerdo_provider_applications')
          .select('business_name,status,decision_note,submitted_at')
          .eq('user_id', uid)
          .order('submitted_at', ascending: false)
          .limit(1)
          .maybeSingle();
      final services = await _db
          .from('kerdo_service_listings')
          .select('service_id,title,base_price_idr,is_active')
          .eq('provider_user_id', uid)
          .order('created_at', ascending: false);
      if (!mounted) return;
      setState(() {
        _approved = account != null;
        _application = application;
        _services = List<Map<String, dynamic>>.from(services);
      });
    } catch (_) {
      if (mounted)
        setState(
            () => _message = 'Data penyedia belum dapat dimuat. Coba lagi.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _saving = true;
      _message = null;
    });
    try {
      await action();
    } catch (_) {
      if (mounted)
        setState(() => _message = 'Perubahan gagal disimpan. Coba lagi.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _apply() async {
    if (_business.text.trim().length < 2 || _about.text.trim().length < 10) {
      setState(() => _message =
          'Nama usaha minimal 2 karakter dan deskripsi minimal 10 karakter.');
      return;
    }
    await _run(() async {
      await _db.from('kerdo_provider_applications').insert({
        'user_id': _db.auth.currentUser!.id,
        'business_name': _business.text.trim(),
        'service_description': _about.text.trim(),
      });
      await _load();
      if (mounted)
        setState(
            () => _message = 'Pengajuan terkirim. Menunggu verifikasi Kerdo.');
    });
  }

  Future<void> _addService() async {
    final amount = int.tryParse(_price.text.trim());
    if (_title.text.trim().length < 3 ||
        _details.text.trim().length < 10 ||
        amount == null ||
        amount < 1) {
      setState(
          () => _message = 'Isi nama jasa, deskripsi, dan harga yang valid.');
      return;
    }
    await _run(() async {
      await _db.from('kerdo_service_listings').insert({
        'provider_user_id': _db.auth.currentUser!.id,
        'title': _title.text.trim(),
        'description': _details.text.trim(),
        'base_price_idr': amount,
      });
      _title.clear();
      _details.clear();
      _price.clear();
      await _load();
      if (mounted) setState(() => _message = 'Jasa berhasil ditambahkan.');
    });
  }

  Future<void> _toggle(Map<String, dynamic> service) async {
    await _run(() async {
      await _db.from('kerdo_service_listings').update({
        'is_active': !(service['is_active'] as bool),
      }).eq('service_id', service['service_id']);
      await _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final pending = _application?['status'] == 'pending';
    return Scaffold(
      appBar: AppBar(title: const Text('Akun penyedia')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.all(20), children: [
                Text('Kelola layanan Kerdo',
                    style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 8),
                const Text(
                    'Daftarkan usaha untuk menawarkan jasa. Persetujuan akun hanya dapat diberikan oleh tim Kerdo.'),
                if (_message != null)
                  Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(_message!)),
                if (!_approved && pending)
                  Card(
                      child: ListTile(
                    leading: const Icon(Icons.hourglass_top),
                    title: const Text('Pengajuan sedang ditinjau'),
                    subtitle:
                        Text(_application?['business_name'] as String? ?? ''),
                  )),
                if (!_approved && !pending) ...[
                  if (_application?['status'] == 'rejected')
                    Text(
                        'Pengajuan sebelumnya ditolak: ${_application?['decision_note'] ?? 'Silakan perbaiki lalu ajukan kembali.'}'),
                  const SizedBox(height: 12),
                  TextField(
                      controller: _business,
                      decoration: const InputDecoration(
                          labelText: 'Nama usaha',
                          border: OutlineInputBorder())),
                  const SizedBox(height: 12),
                  TextField(
                      controller: _about,
                      minLines: 3,
                      maxLines: 5,
                      decoration: const InputDecoration(
                          labelText: 'Deskripsi layanan',
                          border: OutlineInputBorder())),
                  const SizedBox(height: 12),
                  FilledButton(
                      onPressed: _saving ? null : _apply,
                      child: const Text('Kirim pengajuan')),
                ],
                if (_approved) ...[
                  const Card(
                      child: ListTile(
                          leading: Icon(Icons.verified, color: Colors.green),
                          title: Text('Akun penyedia terverifikasi'))),
                  const SizedBox(height: 16),
                  Text('Tambah jasa',
                      style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 12),
                  TextField(
                      controller: _title,
                      decoration: const InputDecoration(
                          labelText: 'Nama jasa',
                          border: OutlineInputBorder())),
                  const SizedBox(height: 12),
                  TextField(
                      controller: _details,
                      minLines: 2,
                      maxLines: 4,
                      decoration: const InputDecoration(
                          labelText: 'Deskripsi jasa',
                          border: OutlineInputBorder())),
                  const SizedBox(height: 12),
                  TextField(
                      controller: _price,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                          labelText: 'Harga jasa (Rp)',
                          border: OutlineInputBorder())),
                  const SizedBox(height: 12),
                  FilledButton(
                      onPressed: _saving ? null : _addService,
                      child: const Text('Tambahkan jasa')),
                  const Divider(height: 32),
                  Text('Jasa saya',
                      style: Theme.of(context).textTheme.titleLarge),
                  if (_services.isEmpty) const Text('Belum ada jasa.'),
                  for (final service in _services)
                    Card(
                        child: SwitchListTile(
                      title: Text(service['title'] as String),
                      subtitle: Text(
                          'Rp ${service['base_price_idr']} • ${service['is_active'] == true ? 'Aktif' : 'Disembunyikan'}'),
                      value: service['is_active'] as bool,
                      onChanged: _saving ? null : (_) => _toggle(service),
                    )),
                ],
              ])),
    );
  }
}

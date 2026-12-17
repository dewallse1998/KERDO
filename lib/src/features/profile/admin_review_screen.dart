import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminReviewScreen extends StatefulWidget {
  const AdminReviewScreen({super.key});
  @override
  State<AdminReviewScreen> createState() => _AdminReviewScreenState();
}

class _AdminReviewScreenState extends State<AdminReviewScreen> {
  List<Map<String, dynamic>> _applications = [];
  bool _loading = true;
  String? _error, _workingId;
  SupabaseClient get _db => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final isAdmin = await _db.rpc('kerdo_is_admin') as bool? ?? false;
      if (!isAdmin) throw const FormatException('Admin access required');
      final rows = await _db
          .from('kerdo_provider_applications')
          .select(
              'application_id,user_id,business_name,service_description,submitted_at')
          .eq('status', 'pending')
          .order('submitted_at');
      if (mounted)
        setState(() => _applications = List<Map<String, dynamic>>.from(rows));
    } catch (_) {
      if (mounted)
        setState(() => _error =
            'Data pengajuan tidak dapat dimuat atau akun tidak memiliki akses admin.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _review(Map<String, dynamic> application, bool approved) async {
    final id = application['application_id'] as String;
    setState(() {
      _workingId = id;
      _error = null;
    });
    try {
      await _db.rpc('kerdo_review_provider_application', params: {
        'p_application_id': id,
        'p_approved': approved,
        'p_decision_note': approved
            ? 'Approved by Kerdo administrator'
            : 'Please update the application details and resubmit',
      });
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(approved
              ? 'Penyedia berhasil diverifikasi.'
              : 'Pengajuan ditolak.'),
        ));
      }
    } catch (_) {
      if (mounted)
        setState(() =>
            _error = 'Keputusan gagal disimpan. Periksa hak akses admin.');
    } finally {
      if (mounted) setState(() => _workingId = null);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Verifikasi penyedia')),
        body: RefreshIndicator(
          onRefresh: _load,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            Text('Pengajuan menunggu',
                style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 8),
            const Text(
                'Hanya admin terotorisasi yang dapat menyetujui atau menolak akun penyedia.'),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(_error!,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (!_loading && _applications.isEmpty && _error == null)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text('Tidak ada pengajuan yang menunggu verifikasi.',
                    textAlign: TextAlign.center),
              ),
            for (final item in _applications)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item['business_name'] as String,
                            style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: 6),
                        Text(item['service_description'] as String),
                        const SizedBox(height: 8),
                        Text('User: ${item['user_id']}',
                            style: Theme.of(context).textTheme.bodySmall),
                        const SizedBox(height: 12),
                        Wrap(spacing: 8, children: [
                          OutlinedButton(
                            onPressed: _workingId == item['application_id']
                                ? null
                                : () => _review(item, false),
                            child: const Text('Tolak'),
                          ),
                          FilledButton(
                            onPressed: _workingId == item['application_id']
                                ? null
                                : () => _review(item, true),
                            child: const Text('Setujui penyedia'),
                          ),
                        ]),
                      ]),
                ),
              ),
          ]),
        ),
      );
}

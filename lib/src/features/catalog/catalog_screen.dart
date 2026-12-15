import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../bookings/booking_create_screen.dart';

class CatalogScreen extends StatefulWidget {
  const CatalogScreen({required this.initialQuery, super.key});
  final String initialQuery;
  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  final _search = TextEditingController();
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  String? _error;
  @override
  void initState() {
    super.initState();
    _search.text = widget.initialQuery;
    _load();
  }

  @override
  void didUpdateWidget(covariant CatalogScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialQuery != widget.initialQuery) {
      _search.text = widget.initialQuery;
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await Supabase.instance.client
          .from('kerdo_service_listings')
          .select(
              'service_id,title,description,base_price_idr,provider_user_id')
          .eq('is_active', true)
          .order('created_at', ascending: false);
      if (mounted)
        setState(() => _items = List<Map<String, dynamic>>.from(data));
    } catch (_) {
      if (mounted)
        setState(() => _error =
            'Katalog belum dapat dimuat. Periksa koneksi lalu coba lagi.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _search.text.trim().toLowerCase();
    final results = _items
        .where((item) =>
            '${item['title']} ${item['description']}'.toLowerCase().contains(q))
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Cari jasa')),
      body: RefreshIndicator(
          onRefresh: _load,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                    hintText: 'Cari layanan atau kebutuhan',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: IconButton(
                        onPressed: () {
                          _search.clear();
                          setState(() {});
                        },
                        icon: const Icon(Icons.clear)),
                    border: const OutlineInputBorder())),
            const SizedBox(height: 16),
            if (_loading)
              const Center(
                  child: Padding(
                      padding: EdgeInsets.all(24),
                      child: CircularProgressIndicator())),
            if (_error != null)
              Center(
                  child: Column(children: [
                Text(_error!),
                TextButton(onPressed: _load, child: const Text('Coba lagi'))
              ])),
            if (!_loading && _error == null && results.isEmpty)
              const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                      'Belum ada jasa yang cocok. Coba kata pencarian lain.',
                      textAlign: TextAlign.center)),
            for (final item in results)
              Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${item['title']}',
                                style: Theme.of(context).textTheme.titleMedium),
                            const SizedBox(height: 6),
                            Text('${item['description']}'),
                            const SizedBox(height: 10),
                            Text('Harga penyedia: Rp ${item['base_price_idr']}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800)),
                            const SizedBox(height: 10),
                            Align(
                                alignment: Alignment.centerRight,
                                child: FilledButton(
                                    onPressed: () => Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                            builder: (_) => BookingCreateScreen(
                                                service: item))),
                                    child: const Text('Pesan jasa'))),
                          ]))),
          ])),
    );
  }
}

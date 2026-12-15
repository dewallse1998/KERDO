import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

class BookingsScreen extends StatefulWidget {
  const BookingsScreen({super.key});
  @override
  State<BookingsScreen> createState() => _BookingsScreenState();
}
class _BookingsScreenState extends State<BookingsScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  String? _error, _payingId;
  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final uid = Supabase.instance.client.auth.currentUser!.id;
      final data = await Supabase.instance.client.from('kerdo_bookings')
        .select('booking_id,service_id,scheduled_at,service_address,status,service_price_idr,platform_fee_idr,customer_total_idr,payment_status,created_at')
        .or('customer_user_id.eq.$uid,provider_user_id.eq.$uid')
        .order('created_at', ascending: false);
      if (mounted) setState(() => _rows = List<Map<String, dynamic>>.from(data));
    } catch (_) { if (mounted) setState(() => _error = 'Pesanan belum dapat dimuat.'); }
    finally { if (mounted) setState(() => _loading = false); }
  }

  Future<void> _pay(Map<String, dynamic> row) async {
    final id = row['booking_id'] as String;
    setState(() { _payingId = id; _error = null; });
    try {
      final response = await Supabase.instance.client.functions.invoke(
        'midtrans-create-payment', body: {'booking_id': id});
      final data = Map<String, dynamic>.from(response.data as Map);
      final checkout = Uri.tryParse(data['checkout_url'] as String? ?? '');
      if (checkout == null || checkout.scheme != 'https' ||
          !{'app.midtrans.com', 'app.sandbox.midtrans.com'}.contains(checkout.host)) {
        throw const FormatException('Invalid checkout URL');
      }
      final opened = await launchUrl(checkout, mode: LaunchMode.externalApplication);
      if (!opened) throw Exception('Unable to open checkout');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Halaman pembayaran dibuka. Status akan diperbarui setelah konfirmasi gateway.')));
    } catch (_) {
      if (mounted) setState(() => _error = 'Pembayaran belum dapat dibuka. Coba lagi atau hubungi dukungan Kerdo.');
    } finally { if (mounted) setState(() => _payingId = null); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Pesanan')),
    body: RefreshIndicator(onRefresh: _load, child: ListView(padding: const EdgeInsets.all(16), children: [
      if (_loading) const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())),
      if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
      if (!_loading && _rows.isEmpty)
        const Padding(padding: EdgeInsets.all(24), child: Text('Belum ada pesanan. Pesananmu akan muncul di sini.', textAlign: TextAlign.center)),
      for (final row in _rows) Card(
        child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ListTile(contentPadding: EdgeInsets.zero,
            title: Text('Pesanan ${(row['booking_id'] as String).substring(0, 8)}'),
            subtitle: Text('Status: ${row['status']} • Pembayaran: ${row['payment_status']}\nTotal Rp ${row['customer_total_idr']}\n${row['service_address']}'),
            isThreeLine: true,
          ),
          if (row['status'] == 'accepted' && row['payment_status'] != 'paid' && row['payment_status'] != 'refunded')
            Align(alignment: Alignment.centerRight, child: FilledButton(
              onPressed: _payingId == row['booking_id'] ? null : () => _pay(row),
              child: _payingId == row['booking_id']
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Lanjutkan pembayaran'),
            )),
        ])),
      ),
    ])),
  );
}

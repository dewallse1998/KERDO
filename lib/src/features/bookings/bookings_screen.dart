import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class BookingsScreen extends StatefulWidget {
  const BookingsScreen({super.key});
  @override
  State<BookingsScreen> createState() => _BookingsScreenState();
}
class _BookingsScreenState extends State<BookingsScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  String? _error;
  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final uid = Supabase.instance.client.auth.currentUser!.id;
      final data = await Supabase.instance.client.from('kerdo_bookings')
        .select('booking_id,service_id,scheduled_at,service_address,status,service_price_idr,platform_fee_idr,customer_total_idr,created_at')
        .or('customer_user_id.eq.$uid,provider_user_id.eq.$uid')
        .order('created_at', ascending: false);
      if (mounted) setState(() => _rows = List<Map<String, dynamic>>.from(data));
    } catch (_) { if (mounted) setState(() => _error = 'Pesanan belum dapat dimuat.'); }
    finally { if (mounted) setState(() => _loading = false); }
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Pesanan')),
    body: RefreshIndicator(onRefresh: _load, child: ListView(padding: const EdgeInsets.all(16), children: [
      if (_loading) const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())),
      if (_error != null) Center(child: Column(children: [Text(_error!), TextButton(onPressed: _load, child: const Text('Coba lagi'))])),
      if (!_loading && _error == null && _rows.isEmpty)
        const Padding(padding: EdgeInsets.all(24), child: Text('Belum ada pesanan. Pesananmu akan muncul di sini.', textAlign: TextAlign.center)),
      for (final row in _rows) Card(child: ListTile(
        title: Text('Pesanan ${(row['booking_id'] as String).substring(0, 8)}'),
        subtitle: Text('${row['status']} • Total Rp ${row['customer_total_idr']}\n${row['service_address']}'),
        isThreeLine: true,
      )),
    ])),
  );
}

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
      final uid = Supabase.instance.client.auth.currentUser!.id;
      final data = await Supabase.instance.client
          .from('kerdo_bookings')
          .select(
              'booking_id,customer_user_id,provider_user_id,service_id,scheduled_at,service_address,status,service_price_idr,platform_fee_idr,customer_total_idr,payment_status,created_at')
          .or('customer_user_id.eq.$uid,provider_user_id.eq.$uid')
          .order('created_at', ascending: false);
      if (mounted)
        setState(() => _rows = List<Map<String, dynamic>>.from(data));
    } catch (_) {
      if (mounted) setState(() => _error = 'Pesanan belum dapat dimuat.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _transition(
      Map<String, dynamic> row, String next, String label) async {
    setState(() {
      _payingId = row['booking_id'] as String;
      _error = null;
    });
    try {
      await Supabase.instance.client.rpc('kerdo_transition_booking', params: {
        'p_booking_id': row['booking_id'],
        'p_next_status': next,
        'p_event_note': label,
      });
      await _load();
    } catch (_) {
      if (mounted)
        setState(() => _error = 'Status pesanan belum dapat diperbarui.');
    } finally {
      if (mounted) setState(() => _payingId = null);
    }
  }

  Future<void> _pay(Map<String, dynamic> row) async {
    final id = row['booking_id'] as String;
    setState(() {
      _payingId = id;
      _error = null;
    });
    try {
      final response = await Supabase.instance.client.functions
          .invoke('midtrans-create-payment', body: {'booking_id': id});
      final data = Map<String, dynamic>.from(response.data as Map);
      final checkout = Uri.tryParse(data['checkout_url'] as String? ?? '');
      if (checkout == null ||
          checkout.scheme != 'https' ||
          !{'app.midtrans.com', 'app.sandbox.midtrans.com'}
              .contains(checkout.host)) {
        throw const FormatException('Invalid checkout URL');
      }
      final opened =
          await launchUrl(checkout, mode: LaunchMode.externalApplication);
      if (!opened) throw Exception('Unable to open checkout');
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Halaman pembayaran dibuka. Status akan diperbarui setelah konfirmasi gateway.')));
    } catch (_) {
      if (mounted)
        setState(() => _error =
            'Pembayaran belum dapat dibuka. Coba lagi atau hubungi dukungan Kerdo.');
    } finally {
      if (mounted) setState(() => _payingId = null);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Pesanan')),
        body: RefreshIndicator(
            onRefresh: _load,
            child: ListView(padding: const EdgeInsets.all(16), children: [
              if (_loading)
                const Center(
                    child: Padding(
                        padding: EdgeInsets.all(24),
                        child: CircularProgressIndicator())),
              if (_error != null)
                Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(_error!,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error))),
              if (!_loading && _rows.isEmpty)
                const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                        'Belum ada pesanan. Pesananmu akan muncul di sini.',
                        textAlign: TextAlign.center)),
              for (final row in _rows)
                Card(
                  child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                  'Pesanan ${(row['booking_id'] as String).substring(0, 8)}'),
                              subtitle: Text(
                                  'Status: ${row['status']} • Pembayaran: ${row['payment_status']}\nTotal Rp ${row['customer_total_idr']}\n${row['service_address']}'),
                              isThreeLine: true,
                            ),
                            if (row['payment_status'] == 'refund_pending')
                              const Padding(
                                padding: EdgeInsets.only(bottom: 8),
                                child: Text(
                                  'Pengembalian dana sedang diperiksa. Pembayaran baru dan pencairan ditahan sampai rekonsiliasi selesai.',
                                ),
                              ),
                            if (row['provider_user_id'] ==
                                Supabase.instance.client.auth.currentUser?.id)
                              Wrap(spacing: 8, runSpacing: 8, children: [
                                if (row['status'] == 'requested') ...[
                                  OutlinedButton(
                                    onPressed: _payingId == row['booking_id']
                                        ? null
                                        : () => _transition(row, 'rejected',
                                            'Provider rejected booking'),
                                    child: const Text('Tolak'),
                                  ),
                                  FilledButton(
                                    onPressed: _payingId == row['booking_id']
                                        ? null
                                        : () => _transition(row, 'accepted',
                                            'Provider accepted booking'),
                                    child: const Text('Terima pesanan'),
                                  ),
                                ],
                                if (row['status'] == 'accepted' &&
                                    row['payment_status'] == 'paid')
                                  FilledButton(
                                    onPressed: _payingId == row['booking_id']
                                        ? null
                                        : () => _transition(row, 'in_progress',
                                            'Service started'),
                                    child: const Text('Mulai pekerjaan'),
                                  ),
                                if (row['status'] == 'accepted' &&
                                    row['payment_status'] != 'paid')
                                  const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 8),
                                    child:
                                        Text('Menunggu pembayaran pelanggan'),
                                  ),
                                if (row['status'] == 'in_progress')
                                  FilledButton(
                                    onPressed: _payingId == row['booking_id']
                                        ? null
                                        : () => _transition(row, 'completed',
                                            'Service completed'),
                                    child: const Text('Selesaikan pekerjaan'),
                                  ),
                              ]),
                            if (row['customer_user_id'] ==
                                    Supabase
                                        .instance.client.auth.currentUser?.id &&
                                row['status'] == 'accepted' &&
                                row['payment_status'] != 'paid' &&
                                row['payment_status'] != 'refund_pending' &&
                                row['payment_status'] != 'refunded')
                              Align(
                                  alignment: Alignment.centerRight,
                                  child: FilledButton(
                                    onPressed: _payingId == row['booking_id']
                                        ? null
                                        : () => _pay(row),
                                    child: _payingId == row['booking_id']
                                        ? const SizedBox(
                                            width: 18,
                                            height: 18,
                                            child: CircularProgressIndicator(
                                                strokeWidth: 2))
                                        : const Text('Lanjutkan pembayaran'),
                                  )),
                          ])),
                ),
            ])),
      );
}

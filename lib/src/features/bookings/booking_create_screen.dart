import 'dart:math';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class BookingCreateScreen extends StatefulWidget {
  const BookingCreateScreen({required this.service, super.key});
  final Map<String, dynamic> service;
  @override
  State<BookingCreateScreen> createState() => _BookingCreateScreenState();
}

class _BookingCreateScreenState extends State<BookingCreateScreen> {
  final _address = TextEditingController();
  final _notes = TextEditingController();
  String? _idempotencyKey;
  String? _payloadFingerprint;
  DateTime _schedule = DateTime.now().add(const Duration(days: 1));
  bool _busy = false;
  String? _error;

  String _newUuid() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  @override
  void dispose() {
    _address.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _chooseDate() async {
    final selected = await showDatePicker(
        context: context,
        initialDate: _schedule,
        firstDate: DateTime.now().add(const Duration(days: 1)),
        lastDate: DateTime.now().add(const Duration(days: 365)));
    if (selected != null)
      setState(() => _schedule = DateTime(selected.year, selected.month,
          selected.day, _schedule.hour, _schedule.minute));
  }

  Future<void> _create() async {
    if (_address.text.trim().length < 5) {
      setState(() => _error = 'Masukkan alamat layanan yang lengkap.');
      return;
    }
    final fingerprint = [
      widget.service['service_id'],
      _schedule.toUtc().toIso8601String(),
      _address.text.trim(),
      _notes.text.trim()
    ].join('|');
    if (_payloadFingerprint != fingerprint) {
      _payloadFingerprint = fingerprint;
      _idempotencyKey = _newUuid();
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await Supabase.instance.client.rpc('kerdo_create_booking', params: {
        'p_idempotency_key': _idempotencyKey,
        'p_service_id': widget.service['service_id'],
        'p_scheduled_at': _schedule.toUtc().toIso8601String(),
        'p_service_address': _address.text.trim(),
        'p_customer_notes':
            _notes.text.trim().isEmpty ? null : _notes.text.trim(),
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Permintaan booking berhasil dikirim.')));
      Navigator.of(context).pop();
    } catch (_) {
      if (mounted)
        setState(() => _error =
            'Booking belum berhasil dibuat. Periksa jadwal dan koneksi, lalu coba lagi.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final price = (widget.service['base_price_idr'] as num).toInt();
    final fee = (price * 1500 + 5000) ~/ 10000;
    return Scaffold(
      appBar: AppBar(title: const Text('Konfirmasi pesanan')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Text('${widget.service['title']}',
            style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        Text('Harga penyedia: Rp $price'),
        Text('Biaya layanan Kerdo (15%): Rp $fee'),
        Text('Total: Rp ${price + fee}',
            style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 20),
        OutlinedButton.icon(
            onPressed: _busy ? null : _chooseDate,
            icon: const Icon(Icons.calendar_month),
            label: Text('Jadwal: ${_schedule.toLocal()}')),
        const SizedBox(height: 12),
        TextField(
            controller: _address,
            maxLines: 3,
            decoration: const InputDecoration(
                labelText: 'Alamat layanan', border: OutlineInputBorder())),
        const SizedBox(height: 12),
        TextField(
            controller: _notes,
            maxLines: 3,
            decoration: const InputDecoration(
                labelText: 'Catatan (opsional)', border: OutlineInputBorder())),
        if (_error != null)
          Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_error!,
                  style:
                      TextStyle(color: Theme.of(context).colorScheme.error))),
        const SizedBox(height: 20),
        FilledButton(
            onPressed: _busy ? null : _create,
            child: _busy
                ? const CircularProgressIndicator()
                : const Text('Kirim permintaan booking')),
        const SizedBox(height: 8),
        const Text(
            'Total akhir dihitung dan disimpan oleh database Kerdo, bukan dipercaya dari aplikasi.',
            textAlign: TextAlign.center),
      ]),
    );
  }
}

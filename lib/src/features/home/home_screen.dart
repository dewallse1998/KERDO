import 'package:flutter/material.dart';
import '../../theme/kerdo_theme.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen(
      {required this.onBrowse, required this.onCategorySelected, super.key});
  final VoidCallback onBrowse;
  final ValueChanged<String> onCategorySelected;
  static const categories = <(String, IconData)>[
    ('Kebersihan', Icons.cleaning_services_outlined),
    ('Perbaikan', Icons.handyman_outlined),
    ('Pindahan', Icons.local_shipping_outlined),
    ('Lainnya', Icons.grid_view_rounded),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
            title: const Text('kerdo',
                style: TextStyle(fontSize: 25, fontWeight: FontWeight.w900))),
        body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            children: [
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                    color: KerdoColors.navy,
                    borderRadius: BorderRadius.circular(24)),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Butuh bantuan hari ini?',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 23,
                              fontWeight: FontWeight.w800)),
                      const SizedBox(height: 8),
                      const Text(
                          'Temukan penyedia jasa terpercaya di sekitarmu.',
                          style: TextStyle(color: Colors.white70)),
                      const SizedBox(height: 18),
                      SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: onBrowse,
                            style: FilledButton.styleFrom(
                                backgroundColor: KerdoColors.yellow,
                                foregroundColor: KerdoColors.navy,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 14)),
                            icon: const Icon(Icons.search_rounded),
                            label: const Text('Cari layanan',
                                style: TextStyle(fontWeight: FontWeight.w800)),
                          )),
                    ]),
              ),
              const SizedBox(height: 28),
              const Text('Kategori layanan',
                  style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: KerdoColors.navy)),
              const SizedBox(height: 14),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: categories.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 2.25),
                itemBuilder: (context, index) {
                  final item = categories[index];
                  return Card(
                      child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => onCategorySelected(item.$1),
                    child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Row(children: [
                          Icon(item.$2, color: KerdoColors.blue, size: 25),
                          const SizedBox(width: 10),
                          Expanded(
                              child: Text(item.$1,
                                  style: const TextStyle(
                                      color: KerdoColors.navy,
                                      fontWeight: FontWeight.w700))),
                        ])),
                  ));
                },
              ),
              const SizedBox(height: 26),
              const Text('Cara kerja Kerdo',
                  style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: KerdoColors.navy)),
              const SizedBox(height: 12),
              const _Step('1', 'Pilih layanan',
                  'Cari kebutuhan dan lihat penyedia jasa.'),
              const _Step('2', 'Bandingkan harga',
                  'Penyedia menentukan harga jasanya sendiri.'),
              const _Step('3', 'Pesan dengan mudah',
                  'Kirim permintaan dan pantau status pesanan.'),
            ]),
      );
}

class _Step extends StatelessWidget {
  const _Step(this.number, this.title, this.description);
  final String number, title, description;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CircleAvatar(
              radius: 16,
              backgroundColor: KerdoColors.yellow,
              foregroundColor: KerdoColors.navy,
              child: Text(number,
                  style: const TextStyle(fontWeight: FontWeight.w800))),
          const SizedBox(width: 12),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(title,
                    style: const TextStyle(
                        color: KerdoColors.navy, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(description),
              ])),
        ]),
      );
}

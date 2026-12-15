import 'package:flutter/material.dart';

class MessagesScreen extends StatelessWidget {
  const MessagesScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Pesan')),
        body: const Center(
            child: Padding(
          padding: EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.chat_bubble_outline_rounded, size: 48),
            SizedBox(height: 12),
            Text('Pesan akan tersedia setelah pesanan diterima penyedia.',
                textAlign: TextAlign.center),
          ]),
        )),
      );
}

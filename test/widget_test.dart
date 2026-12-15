import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kerdo/src/app.dart';

void main() {
  testWidgets('Kerdo home screen renders its main sections', (tester) async {
    await tester.pumpWidget(const KerdoApp());

    expect(find.text('kerdo'), findsOneWidget);
    expect(find.text('Butuh bantuan hari ini?'), findsOneWidget);
    expect(find.text('Kategori layanan'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Cara kerja Kerdo'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Cara kerja Kerdo'), findsOneWidget);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:kerdo/src/app.dart';

void main() {
  testWidgets('Kerdo home screen renders its main sections', (tester) async {
    await tester.pumpWidget(const KerdoApp());

    expect(find.text('kerdo'), findsOneWidget);
    expect(find.text('Butuh bantuan hari ini?'), findsOneWidget);
    expect(find.text('Kategori layanan'), findsOneWidget);
    expect(find.text('Cara kerja Kerdo'), findsOneWidget);
  });
}

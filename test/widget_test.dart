import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kerdo/src/features/home/home_screen.dart';

void main() {
  testWidgets('home search action opens catalog callback', (tester) async {
    var opened = false;
    await tester.pumpWidget(TestingApp(
        child: HomeScreen(
      onBrowse: () => opened = true,
      onCategorySelected: (_) {},
    )));
    await tester.tap(find.text('Cari layanan'));
    expect(opened, isTrue);
  });

  testWidgets('home category opens filtered catalog callback', (tester) async {
    String? selected;
    await tester.pumpWidget(TestingApp(
        child: HomeScreen(
      onBrowse: () {},
      onCategorySelected: (value) => selected = value,
    )));
    await tester.tap(find.text('Kebersihan'));
    expect(selected, 'Kebersihan');
  });

  testWidgets('home screen shows its main sections', (tester) async {
    await tester.pumpWidget(TestingApp(
        child: HomeScreen(
      onBrowse: () {},
      onCategorySelected: (_) {},
    )));
    expect(find.text('kerdo'), findsOneWidget);
    expect(find.text('Butuh bantuan hari ini?'), findsOneWidget);
    expect(find.text('Kategori layanan'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Cara kerja Kerdo'), 300,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('Cara kerja Kerdo'), findsOneWidget);
  });
}

class TestingApp extends StatelessWidget {
  const TestingApp({required this.child, super.key});
  final Widget child;
  @override
  Widget build(BuildContext context) => MaterialApp(home: child);
}

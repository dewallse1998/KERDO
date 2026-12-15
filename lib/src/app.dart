import 'package:flutter/material.dart';

import 'features/home/home_screen.dart';
import 'theme/kerdo_theme.dart';

class KerdoApp extends StatelessWidget {
  const KerdoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Kerdo',
      debugShowCheckedModeBanner: false,
      theme: KerdoTheme.light,
      home: const HomeScreen(),
    );
  }
}

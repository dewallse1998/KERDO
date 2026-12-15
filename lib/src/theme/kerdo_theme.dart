import 'package:flutter/material.dart';

abstract final class KerdoColors {
  static const navy = Color(0xFF101B3D);
  static const blue = Color(0xFF2457E6);
  static const yellow = Color(0xFFFFD447);
  static const background = Color(0xFFF6F8FC);
  static const muted = Color(0xFF68738A);
}

abstract final class KerdoTheme {
  static ThemeData get light {
    final scheme = ColorScheme.fromSeed(
      seedColor: KerdoColors.blue,
      brightness: Brightness.light,
      primary: KerdoColors.blue,
      secondary: KerdoColors.yellow,
      surface: Colors.white,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: KerdoColors.background,
      appBarTheme: const AppBarTheme(
        backgroundColor: KerdoColors.background,
        foregroundColor: KerdoColors.navy,
        elevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
      ),
      textTheme: const TextTheme(
        headlineMedium: TextStyle(
          color: KerdoColors.navy,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.8,
        ),
        titleLarge: TextStyle(
          color: KerdoColors.navy,
          fontWeight: FontWeight.w700,
        ),
        bodyMedium: TextStyle(
          color: KerdoColors.muted,
          height: 1.4,
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../domain/risk_engine.dart';

/// Palet dari desain Figma SIGAP (bata, terakota, krem).
class C {
  static const bata = Color(0xFF9E3B2B);
  static const bataTua = Color(0xFF6B2419);
  static const coklat = Color(0xFF4A1A12);
  static const terakota = Color(0xFFC2573D);
  static const pucat = Color(0xFFF3DDD5);
  static const krem = Color(0xFFFBF3EE);
  static const teks = Color(0xFF2B1A16);
  static const redup = Color(0xFF7A5F57);
  static const garis = Color(0xFFEFE3DE);
  static const hijau = Color(0xFF4E8F4A);
  static const kuning = Color(0xFFD9A21B);
  static const jingga = Color(0xFFD9671B);
  static const merah = Color(0xFFB3261E);
  static const merahTua = Color(0xFF8E1C14);
}

/// Warna level gunung (selalu disertai tulisan level).
Color levelColor(int level) =>
    const {1: C.hijau, 2: C.kuning, 3: C.jingga, 4: C.merah}[level] ?? C.redup;

/// (latar, teks, ikon) per keputusan.
(Color, Color, Color) decisionColors(Decision d) => switch (d) {
      Decision.aman => (const Color(0xFFDDEBD9), const Color(0xFF2F6A2C), C.hijau),
      Decision.bersiap => (const Color(0xFFFBEFCF), const Color(0xFF7A5608), C.kuning),
      Decision.pindahkan => (const Color(0xFFFBE3D4), const Color(0xFF9E4313), C.jingga),
      Decision.tinggalkan => (const Color(0xFFF6D0CC), C.merah, C.merah),
    };

ThemeData buildTheme() {
  const font = 'Lexend';
  final base = ThemeData(
    useMaterial3: true,
    fontFamily: font,
    colorScheme: ColorScheme.fromSeed(
      seedColor: C.bata,
      primary: C.bata,
      surface: C.krem,
      onSurface: C.teks,
    ),
    scaffoldBackgroundColor: C.krem,
  );
  // PRD: teks utama minimal 18 sp.
  final t = base.textTheme;
  return base.copyWith(
    textTheme: t.copyWith(
      headlineMedium: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: C.teks, height: 1.2),
      headlineSmall: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: C.teks),
      titleLarge: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: C.teks),
      titleMedium: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: C.teks),
      bodyLarge: const TextStyle(fontSize: 18, color: C.teks, height: 1.45),
      bodyMedium: const TextStyle(fontSize: 16, color: C.teks, height: 1.45),
      bodySmall: const TextStyle(fontSize: 14, color: C.redup, height: 1.4),
      labelLarge: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: C.krem,
      foregroundColor: C.teks,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      titleTextStyle: TextStyle(fontFamily: font, fontSize: 20, fontWeight: FontWeight.w600, color: C.teks),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: C.bata,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(58),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontFamily: font, fontSize: 18, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: C.bata,
        minimumSize: const Size.fromHeight(58),
        shape: const StadiumBorder(),
        side: const BorderSide(color: C.bata, width: 1.5),
        textStyle: const TextStyle(fontFamily: font, fontSize: 18, fontWeight: FontWeight.w600),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: C.terakota, width: 2)),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: C.coklat,
      behavior: SnackBarBehavior.floating,
      contentTextStyle: TextStyle(fontFamily: font, fontSize: 16, color: Colors.white),
    ),
  );
}

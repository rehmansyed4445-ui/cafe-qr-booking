import 'package:flutter/material.dart';

const cream = Color(0xFFFAF6F0);
const espresso = Color(0xFF4E342E);
const espressoSoft = Color(0xFF6D4C41);
const terracotta = Color(0xFFB05E1F); // 4.7:1 on white
const inkBlack = Color(0xFF2B2622);
const softGrey = Color(0xFF6E655D); // 4.9:1 on cream
const emojiTint = Color(0xFFF6EADD);
const successTint = Color(0xFFE8F5E9);
const hairline = Color(0x14000000);

const cafeName = 'Onelife Cafe';
const cafeTagline = 'Freshly brewed, served to your table.';

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: espresso).copyWith(
    primary: espresso,
    secondary: terracotta,
    surface: Colors.white,
    onSurface: inkBlack,
  );
  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    scaffoldBackgroundColor: cream,
    textTheme: const TextTheme(
      headlineSmall: TextStyle(
        fontWeight: FontWeight.w700,
        color: inkBlack,
        letterSpacing: -0.3,
      ),
      titleMedium: TextStyle(fontWeight: FontWeight.w700, color: inkBlack),
      bodyLarge: TextStyle(color: inkBlack),
      bodyMedium: TextStyle(color: inkBlack),
      bodySmall: TextStyle(color: softGrey),
      labelLarge: TextStyle(fontWeight: FontWeight.w600),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 1.5,
      shadowColor: Colors.black12,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      margin: EdgeInsets.zero,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: espresso,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: espresso,
        side: const BorderSide(color: espresso, width: 1.4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStateProperty.all(espressoSoft),
      thickness: WidgetStateProperty.all(6),
      radius: const Radius.circular(3),
      thumbVisibility: WidgetStateProperty.all(true),
    ),
  );
}

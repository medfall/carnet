import 'package:flutter/material.dart';

/// Couleurs reprises de la maquette V1.
const vert = Color(0xFF0E6B47);
const fond = Color(0xFFF6F4EF);
const encre = Color(0xFF1B1F1D);
const rouge = Color(0xFFB3261E);

ThemeData theme() {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(seedColor: vert, primary: vert, surface: fond),
    scaffoldBackgroundColor: fond,
  );
  return base.copyWith(
    appBarTheme: const AppBarTheme(backgroundColor: vert, foregroundColor: Colors.white),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
      filled: true,
      fillColor: Colors.white,
    ),
  );
}

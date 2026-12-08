import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Cores oficiais do Pet em Dia.
class Cores {
  static const verde = Color(0xFF0B3D2E); // saúde / confiança
  static const laranja = Color(0xFFFF7A00); // alegria / ação
  static const branco = Color(0xFFFFFFFF);
  static const cinza = Color(0xFFF2F2F2);
  static const vermelho = Color(0xFFE53935); // alerta
  static const amarelo = Color(0xFFFFC107); // aviso
  static const verdeOk = Color(0xFF2E7D32); // ok
}

ThemeData temaPetEmDia() {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: Cores.verde,
      primary: Cores.verde,
      secondary: Cores.laranja,
      error: Cores.vermelho,
      surface: Cores.branco,
    ),
    scaffoldBackgroundColor: Cores.cinza,
  );

  // Fonte arredondada e amiga, com letra grande (público 60+).
  final texto = GoogleFonts.nunitoTextTheme(base.textTheme).apply(
    bodyColor: const Color(0xFF1B1B1B),
    displayColor: Cores.verde,
  );

  return base.copyWith(
    textTheme: texto.copyWith(
      bodyMedium: texto.bodyMedium?.copyWith(fontSize: 17),
      bodyLarge: texto.bodyLarge?.copyWith(fontSize: 18),
      titleLarge: texto.titleLarge?.copyWith(fontWeight: FontWeight.w800),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Cores.verde,
      foregroundColor: Cores.branco,
      centerTitle: false,
      titleTextStyle: GoogleFonts.nunito(
          fontSize: 22, fontWeight: FontWeight.w800, color: Cores.branco),
    ),
    cardTheme: CardThemeData(
      color: Cores.branco,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Cores.branco,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0xFFDDDDDD)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0xFFDDDDDD)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Cores.laranja, width: 2),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Cores.branco,
      indicatorColor: const Color(0xFFFFE7D1),
      labelTextStyle: WidgetStatePropertyAll(
          GoogleFonts.nunito(fontSize: 12, fontWeight: FontWeight.w700)),
    ),
  );
}

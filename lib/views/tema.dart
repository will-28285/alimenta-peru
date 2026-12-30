import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Estilo único de la app: un solo tipo de letra (Atkinson Hyperlegible,
/// diseñada para lectura fácil), verde institucional y controles grandes,
/// pensados para personas adultas.
class TemaApp {
  static const verde = Color(0xFF1A4D2E);
  static const verdeAcento = Color(0xFF2E7D52);
  static const fondo = Color(0xFFF0F4F1);
  static const texto = Color(0xFF1C3326);
  static const rojo = Color(0xFFC62828);

  static TextStyle _t(double size, {FontWeight peso = FontWeight.normal}) =>
      GoogleFonts.atkinsonHyperlegible(fontSize: size, fontWeight: peso);

  static ThemeData get claro {
    final base = ThemeData(
      useMaterial3: true,
      colorSchemeSeed: verde,
      scaffoldBackgroundColor: fondo,
    );
    final radio = BorderRadius.circular(14);
    return base.copyWith(
      textTheme: GoogleFonts.atkinsonHyperlegibleTextTheme(base.textTheme),
      appBarTheme: AppBarTheme(
        centerTitle: true,
        elevation: 0,
        backgroundColor: verde,
        foregroundColor: Colors.white,
        titleTextStyle: _t(
          20,
          peso: FontWeight.bold,
        ).copyWith(color: Colors.white),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: verde,
          foregroundColor: Colors.white,
          minimumSize: const Size(64, 52),
          shape: RoundedRectangleBorder(borderRadius: radio),
          textStyle: _t(17, peso: FontWeight.bold),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: verde,
          minimumSize: const Size(64, 48),
          side: const BorderSide(color: verde, width: 1.5),
          shape: RoundedRectangleBorder(borderRadius: radio),
          textStyle: _t(16, peso: FontWeight.bold),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: verde,
          textStyle: _t(16, peso: FontWeight.w600),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: verde, width: 1.5),
        ),
        hintStyle: _t(16).copyWith(color: Colors.grey[600]),
        labelStyle: _t(16),
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        titleTextStyle: _t(21, peso: FontWeight.bold).copyWith(color: texto),
        contentTextStyle: _t(17).copyWith(color: texto),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: verde,
        contentTextStyle: _t(
          16,
          peso: FontWeight.w600,
        ).copyWith(color: Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: fondo,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: verde),
    );
  }
}

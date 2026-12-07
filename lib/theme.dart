import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

enum ReaderTheme { claro, sepia, escuro }

class Palette {
  final Color bg;
  final Color surface;
  final Color border;
  final Color text;
  final Color muted;
  final Color track;
  final Color accent;
  final Color onAccent;
  final bool dark;

  const Palette({
    required this.bg,
    required this.surface,
    required this.border,
    required this.text,
    required this.muted,
    required this.track,
    required this.accent,
    required this.onAccent,
    required this.dark,
  });

  static const claro = Palette(
    bg: Color(0xFFFAF9F5),
    surface: Color(0xFFFFFFFF),
    border: Color(0xFFE5E2D6),
    text: Color(0xFF141413),
    muted: Color(0xFF5E5D59),
    track: Color(0xFFEDEAE0),
    accent: Color(0xFFC6613F),
    onAccent: Color(0xFFFFFFFF),
    dark: false,
  );

  static const sepia = Palette(
    bg: Color(0xFFF3EAD7),
    surface: Color(0xFFFAF3E3),
    border: Color(0xFFE2D5B8),
    text: Color(0xFF3B2F1E),
    muted: Color(0xFF6E5C43),
    track: Color(0xFFE6D9BC),
    accent: Color(0xFFB4572F),
    onAccent: Color(0xFFFFFFFF),
    dark: false,
  );

  static const escuro = Palette(
    bg: Color(0xFF1F1E1C),
    surface: Color(0xFF2A2926),
    border: Color(0xFF3A3935),
    text: Color(0xFFE8E6DC),
    muted: Color(0xFFA3A097),
    track: Color(0xFF3A3935),
    accent: Color(0xFFD97757),
    onAccent: Color(0xFF1F1E1C),
    dark: true,
  );

  static Palette of(ReaderTheme t) => switch (t) {
        ReaderTheme.claro => claro,
        ReaderTheme.sepia => sepia,
        ReaderTheme.escuro => escuro,
      };
}

/// Cores das capas geradas quando o PDF não tem capa renderizável.
const coverColors = [
  Color(0xFF6B4E3D),
  Color(0xFF3F5B4B),
  Color(0xFF2C3A4F),
  Color(0xFF5A4A66),
  Color(0xFF7A5A3A),
  Color(0xFF4A5560),
];

TextStyle serif({double size = 16, FontWeight weight = FontWeight.w400, Color? color, double? height}) =>
    GoogleFonts.getFont('Source Serif 4', fontSize: size, fontWeight: weight, color: color, height: height);

TextStyle sans({double size = 14, FontWeight weight = FontWeight.w400, Color? color, double? height, double? letterSpacing}) =>
    GoogleFonts.getFont('Inter',
        fontSize: size, fontWeight: weight, color: color, height: height, letterSpacing: letterSpacing);

ThemeData buildTheme(Palette p) {
  final base = ThemeData(
    useMaterial3: true,
    brightness: p.dark ? Brightness.dark : Brightness.light,
    scaffoldBackgroundColor: p.bg,
    colorScheme: ColorScheme.fromSeed(
      seedColor: p.accent,
      brightness: p.dark ? Brightness.dark : Brightness.light,
      primary: p.accent,
      surface: p.bg,
    ),
    splashFactory: InkRipple.splashFactory,
    dividerColor: p.border,
  );
  return base.copyWith(
    textTheme: GoogleFonts.interTextTheme(base.textTheme).apply(bodyColor: p.text, displayColor: p.text),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: p.text,
      contentTextStyle: sans(color: p.bg),
      behavior: SnackBarBehavior.floating,
    ),
  );
}

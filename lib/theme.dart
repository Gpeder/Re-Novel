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

  // Creme (60%), chocolate (30%), framboesa (10%)
  static const claro = Palette(
    bg: Color(0xFFFFF4E6),
    surface: Color(0xFFFFFAF3),
    border: Color(0xFFEBD9C3),
    text: Color(0xFF4B2E2B),
    muted: Color(0xFF7D5F59),
    track: Color(0xFFF0E1CD),
    accent: Color(0xFFCB0F3C),
    onAccent: Color(0xFFFFFFFF),
    dark: false,
  );

  static const sepia = Palette(
    bg: Color(0xFFF1DFC6),
    surface: Color(0xFFF8EBD8),
    border: Color(0xFFDDC4A3),
    text: Color(0xFF4B2E2B),
    muted: Color(0xFF735650),
    track: Color(0xFFE4CDAD),
    accent: Color(0xFFB00D34),
    onAccent: Color(0xFFFFFFFF),
    dark: false,
  );

  static const escuro = Palette(
    bg: Color(0xFF0F0D0D),
    surface: Color(0xFF2A1B19),
    border: Color(0xFF3E2926),
    text: Color(0xFFF5E9DA),
    muted: Color(0xFFBDA79A),
    track: Color(0xFF3E2926),
    accent: Color(0xFFE8506F),
    onAccent: Color(0xFF0F0D0D),
    dark: true,
  );

  static Palette of(ReaderTheme t) => switch (t) {
        ReaderTheme.claro => claro,
        ReaderTheme.sepia => sepia,
        ReaderTheme.escuro => escuro,
      };
}

const coverColors = [
  Color(0xFF4B2E2B),
  Color(0xFF6B3A35),
  Color(0xFF8A2A3A),
  Color(0xFF5A3F2E),
  Color(0xFF3E2A2E),
  Color(0xFF734B3F),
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

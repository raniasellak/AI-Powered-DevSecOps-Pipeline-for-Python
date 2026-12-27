import 'package:flutter/material.dart';

// ─── Global theme notifier ────────────────────────────────────────────────────
final themeNotifier = ValueNotifier<ThemeMode>(ThemeMode.light);
void toggleTheme() {
  themeNotifier.value = themeNotifier.value == ThemeMode.light
      ? ThemeMode.dark
      : ThemeMode.light;
}
bool get isDark => themeNotifier.value == ThemeMode.dark;

class AppTheme {
  // ── Brand (same in both modes) ────────────────────────────────────────────
  static const Color primary      = Color(0xFF6C63FF);
  static const Color primaryDark  = Color(0xFF5248D9);
  static const Color primaryLight = Color(0xFFEEF0FF);
  static const Color secondary    = Color(0xFFFF6B35);
  static const Color secondaryLight = Color(0xFFFFF0EA);
  static const Color teal         = Color(0xFF03DAC6);
  static const Color success      = Color(0xFF10B981);
  static const Color warning      = Color(0xFFF59E0B);
  static const Color accent       = Color(0xFFEF4444);

  // ── Light palette ─────────────────────────────────────────────────────────
  static const Color bg        = Color(0xFFF8F8FC);
  static const Color bgWhite   = Color(0xFFFFFFFF);
  static const Color bgCard    = Color(0xFFF4F4F9);
  static const Color bgDark    = Color(0xFF0F0E17);
  static const Color text      = Color(0xFF111118);
  static const Color textMid   = Color(0xFF3D3D52);
  static const Color textMuted = Color(0xFF8585A0);
  static const Color border    = Color(0xFFE2E2EE);
  static const Color borderLight = Color(0xFFEDEDF5);

  // ── Dark palette ──────────────────────────────────────────────────────────
  static const Color dbg        = Color(0xFF0F0E17);
  static const Color dbgWhite   = Color(0xFF1A1927);
  static const Color dbgCard    = Color(0xFF13121F);
  static const Color dtext      = Color(0xFFF5F5F7);
  static const Color dtextMid   = Color(0xFFB0AFBC);
  static const Color dtextMuted = Color(0xFF6B6A78);
  static const Color dborder    = Color(0xFF2A2938);

  // ── Gradients ─────────────────────────────────────────────────────────────
  static const LinearGradient primaryGradient = LinearGradient(
    colors: [primary, Color(0xFF3B82F6)],
    begin: Alignment.topLeft, end: Alignment.bottomRight,
  );
  static const LinearGradient secondaryGradient = LinearGradient(
    colors: [secondary, Color(0xFFFF8C42)],
  );
  static const LinearGradient darkBgGradient = LinearGradient(
    colors: [dbg, Color(0xFF1A1927), Color(0xFF0D1B3E)],
    begin: Alignment.topLeft, end: Alignment.bottomRight,
  );

  // ── Context-aware helpers (use inside build methods) ─────────────────────
  static Color surface(BuildContext ctx) =>
      Theme.of(ctx).brightness == Brightness.dark ? dbgWhite : bgWhite;
  static Color cardBg(BuildContext ctx) =>
      Theme.of(ctx).brightness == Brightness.dark ? dbgCard : bgCard;
  static Color textColor(BuildContext ctx) =>
      Theme.of(ctx).brightness == Brightness.dark ? dtext : text;
  static Color textMutedColor(BuildContext ctx) =>
      Theme.of(ctx).brightness == Brightness.dark ? dtextMuted : textMuted;
  static Color borderColor(BuildContext ctx) =>
      Theme.of(ctx).brightness == Brightness.dark ? dborder : border;
  static Color scaffoldBg(BuildContext ctx) =>
      Theme.of(ctx).brightness == Brightness.dark ? dbg : bg;

  // ── Shadows ───────────────────────────────────────────────────────────────
  static List<BoxShadow> get shadowSm => [
    BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 8, offset: const Offset(0, 2)),
  ];
  static List<BoxShadow> get shadowMd => [
    BoxShadow(color: Colors.black.withValues(alpha: 0.10), blurRadius: 24, offset: const Offset(0, 6)),
  ];
  static List<BoxShadow> shadowDark = [
    BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 24, offset: const Offset(0, 8)),
  ];
  static List<BoxShadow> get shadowPrimary => [
    BoxShadow(color: primary.withValues(alpha: 0.30), blurRadius: 20, offset: const Offset(0, 6)),
  ];

  // ── Light theme ───────────────────────────────────────────────────────────
  static ThemeData get theme => ThemeData(
    brightness: Brightness.light,
    scaffoldBackgroundColor: bg,
    fontFamily: 'Inter',
    useMaterial3: true,
    colorScheme: const ColorScheme.light(
      primary: primary, secondary: secondary,
      surface: bgWhite, error: accent,
      onPrimary: Colors.white, onSurface: text,
    ),
    textTheme: _textTheme(text, textMid),
    appBarTheme: const AppBarTheme(
      backgroundColor: bgWhite, foregroundColor: text,
      elevation: 0, surfaceTintColor: Colors.transparent,
    ),
    dividerColor: border,
    cardColor: bgWhite,
    dialogTheme: const DialogThemeData(backgroundColor: bgWhite),
    inputDecorationTheme: _inputTheme(border, text, textMuted, bgWhite),
    segmentedButtonTheme: _segmentedTheme(border, text),
    outlinedButtonTheme: _outlinedTheme(border),
  );

  // ── Dark theme ────────────────────────────────────────────────────────────
  static ThemeData get darkTheme => ThemeData(
    brightness: Brightness.dark,
    scaffoldBackgroundColor: dbg,
    fontFamily: 'Inter',
    useMaterial3: true,
    colorScheme: const ColorScheme.dark(
      primary: primary, secondary: secondary,
      surface: dbgWhite, error: accent,
      onPrimary: Colors.white, onSurface: dtext,
    ),
    textTheme: _textTheme(dtext, dtextMid),
    appBarTheme: const AppBarTheme(
      backgroundColor: dbgWhite, foregroundColor: dtext,
      elevation: 0, surfaceTintColor: Colors.transparent,
    ),
    dividerColor: dborder,
    cardColor: dbgWhite,
    dialogTheme: const DialogThemeData(backgroundColor: dbgWhite),
    inputDecorationTheme: _inputTheme(dborder, dtext, dtextMuted, dbgCard),
    segmentedButtonTheme: _segmentedTheme(dborder, dtext),
    outlinedButtonTheme: _outlinedTheme(dborder),
  );

  static OutlinedButtonThemeData _outlinedTheme(Color bdr) =>
    OutlinedButtonThemeData(style: OutlinedButton.styleFrom(
      foregroundColor: primary,
      side: BorderSide(color: bdr, width: 1.5),
    ));

  static SegmentedButtonThemeData _segmentedTheme(Color bdr, Color txt) =>
    SegmentedButtonThemeData(style: SegmentedButton.styleFrom(
      foregroundColor: txt,
      selectedForegroundColor: Colors.white,
      selectedBackgroundColor: primary,
      side: BorderSide(color: bdr, width: 1.5),
    ));

  static TextTheme _textTheme(Color base, Color mid) => TextTheme(
    displayLarge:  TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w900, color: base),
    displayMedium: TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w800, color: base),
    headlineLarge: TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w800, color: base),
    headlineMedium:TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w700, color: base),
    titleLarge:    TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w700, color: base),
    titleMedium:   TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w600, color: base),
    bodyLarge:     TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w400, color: base),
    bodyMedium:    TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w400, color: mid),
    labelLarge:    TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w600, color: base),
  );

  static InputDecorationTheme _inputTheme(Color bdr, Color txt, Color hint, Color fill) =>
    InputDecorationTheme(
      filled: true, fillColor: fill,
      labelStyle: TextStyle(color: hint, fontSize: 13),
      hintStyle: TextStyle(color: hint, fontSize: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: bdr, width: 1.5),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: bdr, width: 1.5),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: primary, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: accent, width: 1.5),
      ),
    );
}

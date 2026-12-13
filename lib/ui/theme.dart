import 'package:flutter/material.dart';

abstract final class C {
  static const bg = Color(0xFFF4F7F6);
  static const surface = Colors.white;
  static const line = Color(0xFFDDE7E4);
  static const ink = Color(0xFF122F33);
  static const inkSoft = Color(0xFF526C70);
  static const inkFaint = Color(0xFF788F91);
  static const locked = Color(0xFFDCE6E4);

  static const primary = Color(0xFF006D68);
  static const streak = Color(0xFFD95720);
  static const xp = Color(0xFFB67405);
  static const good = Color(0xFF087F62);
  static const goodBg = Color(0xFFDEF6EC);
  static const bad = Color(0xFFDC2626);
  static const badBg = Color(0xFFFEE2E2);
}

Color skillColor(int rgb) => Color(0xFF000000 | rgb);

/// Darker shade for the 3-D "lip" under chunky buttons and nodes.
Color shade(Color c, [double amount = 0.18]) {
  final hsl = HSLColor.fromColor(c);
  return hsl.withLightness((hsl.lightness - amount).clamp(0.0, 1.0)).toColor();
}

Color tint(Color c, [double amount = 0.88]) => Color.lerp(c, Colors.white, amount)!;

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: C.primary,
      primary: C.primary,
      surface: C.surface,
    ),
    scaffoldBackgroundColor: C.bg,
  );
  final text = base.textTheme.apply(bodyColor: C.ink, displayColor: C.ink);
  return base.copyWith(
    textTheme: text.copyWith(
      headlineMedium: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800, fontSize: 31, letterSpacing: -1),
      headlineSmall: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.3),
      titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      bodyLarge: text.bodyLarge?.copyWith(height: 1.5, fontSize: 17),
      bodyMedium: text.bodyMedium?.copyWith(height: 1.45),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: C.bg,
      surfaceTintColor: Colors.transparent,
      foregroundColor: C.ink,
      elevation: 0,
      centerTitle: false,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: C.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: tint(C.primary, 0.85),
      height: 68,
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: s.contains(WidgetState.selected) ? C.primary : C.inkSoft,
          )),
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
            color: s.contains(WidgetState.selected) ? C.primary : C.inkSoft,
          )),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: C.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: C.surface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: C.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: C.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: C.primary, width: 2),
      ),
    ),
    dividerTheme: const DividerThemeData(color: C.line, space: 1),
  );
}

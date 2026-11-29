import 'package:flutter/material.dart';

/// SubHub's look: an indigo → violet brand on calm, slightly cool neutrals.
class AppTheme {
  static const brand = Color(0xFF6C5CE7);
  static const brandEnd = Color(0xFFA855F7);

  static const brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [brand, brandEnd],
  );

  static ThemeData light() => _build(
    Brightness.light,
    background: const Color(0xFFF3F4FA),
    surface: Colors.white,
    surfaceLow: const Color(0xFFF7F7FC),
    surfaceHigh: const Color(0xFFE9EAF5),
    outline: const Color(0xFFDCDDEB),
    onSurface: const Color(0xFF1B1C2A),
    muted: const Color(0xFF6B6E85),
  );

  static ThemeData dark() => _build(
    Brightness.dark,
    background: const Color(0xFF0E0F16),
    surface: const Color(0xFF181A24),
    surfaceLow: const Color(0xFF14151E),
    surfaceHigh: const Color(0xFF242736),
    outline: const Color(0xFF2C2F40),
    onSurface: const Color(0xFFE8E9F3),
    muted: const Color(0xFF9396AE),
  );

  static ThemeData _build(
    Brightness b, {
    required Color background,
    required Color surface,
    required Color surfaceLow,
    required Color surfaceHigh,
    required Color outline,
    required Color onSurface,
    required Color muted,
  }) {
    final scheme = ColorScheme.fromSeed(seedColor: brand, brightness: b)
        .copyWith(
          primary: b == Brightness.light ? brand : const Color(0xFF9D8FFF),
          onPrimary: Colors.white,
          surface: surface,
          onSurface: onSurface,
          onSurfaceVariant: muted,
          surfaceContainerLowest: background,
          surfaceContainerLow: surfaceLow,
          surfaceContainer: surfaceLow,
          surfaceContainerHigh: surfaceHigh,
          surfaceContainerHighest: surfaceHigh,
          outline: outline,
          outlineVariant: outline,
        );
    final radius = BorderRadius.circular(14);

    return ThemeData(
      useMaterial3: true,
      brightness: b,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      dividerTheme: DividerThemeData(color: outline, thickness: 1, space: 1),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: outline),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceLow,
        border: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: scheme.primary, width: 1.6),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surfaceLow,
        side: BorderSide(color: outline),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: scheme.primary,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: onSurface.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(8),
        ),
        textStyle: TextStyle(color: background, fontSize: 12),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
      badgeTheme: const BadgeThemeData(
        backgroundColor: Color(0xFFFF4D6D),
        textColor: Colors.white,
      ),
    );
  }
}

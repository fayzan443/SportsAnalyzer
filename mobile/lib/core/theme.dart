import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'ekkou_theme.dart';

class AppColors {
  static const primary = EkkoUColors.voltGreen;
  static const primaryDark = EkkoUColors.voltAccent;
  static const accent = EkkoUColors.dataBlue;
  static const success = EkkoUColors.voltGreen;
  static const warning = EkkoUColors.warmOrange;
  static const error = EkkoUColors.error;
  static const textPrimary = EkkoUColors.onSurface;
  static const textSecondary = EkkoUColors.onSurfaceVariant;
  static const surface = EkkoUColors.surface;
  static const surfaceElevated = EkkoUColors.surfaceContainer;
}

class AppTheme {
  static ThemeData get dark => ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: EkkoUColors.surface,
        colorScheme: const ColorScheme.dark(
          primary: EkkoUColors.voltGreen,
          onPrimary: EkkoUColors.onPrimary,
          secondary: EkkoUColors.dataBlue,
          onSecondary: Colors.white,
          tertiary: EkkoUColors.warmOrange,
          onTertiary: Colors.black,
          surface: EkkoUColors.surface,
          onSurface: EkkoUColors.onSurface,
          error: EkkoUColors.error,
          outline: EkkoUColors.outline,
        ),
        splashFactory: InkRipple.splashFactory,
        textTheme: GoogleFonts.interTextTheme(ThemeData.dark().textTheme).apply(
          bodyColor: EkkoUColors.onSurface,
          displayColor: EkkoUColors.onSurface,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.transparent,
          elevation: 0,
          foregroundColor: EkkoUColors.onSurface,
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: EkkoUColors.voltGreen,
            foregroundColor: EkkoUColors.onPrimary,
            minimumSize: const Size(double.infinity, 52),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            textStyle: GoogleFonts.jetBrainsMono(fontWeight: FontWeight.w500, fontSize: 14, letterSpacing: 1.4),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: EkkoUColors.onSurface,
            minimumSize: const Size(double.infinity, 52),
            side: const BorderSide(color: EkkoUColors.outline),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
        ),
        checkboxTheme: CheckboxThemeData(
          fillColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) return EkkoUColors.voltGreen;
            return EkkoUColors.surface;
          }),
          checkColor: WidgetStateProperty.all(EkkoUColors.onPrimary),
          side: const BorderSide(color: EkkoUColors.outlineVariant),
        ),
        chipTheme: ChipThemeData(
          backgroundColor: EkkoUColors.surfaceVariant,
          selectedColor: EkkoUColors.voltGreen.withValues(alpha: 0.2),
          labelStyle: GoogleFonts.jetBrainsMono(fontSize: 10, fontWeight: FontWeight.w700),
          side: BorderSide.none,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        ),
        dividerTheme: const DividerThemeData(color: EkkoUColors.outlineMuted, thickness: 1),
        progressIndicatorTheme: const ProgressIndicatorThemeData(color: EkkoUColors.voltGreen),
        sliderTheme: SliderThemeData(
          activeTrackColor: EkkoUColors.voltGreen,
          thumbColor: EkkoUColors.voltGreen,
          inactiveTrackColor: EkkoUColors.surfaceVariant,
        ),
        cardTheme: CardThemeData(
          color: EkkoUColors.surfaceContainer,
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );

  static ThemeData get light => dark;
}

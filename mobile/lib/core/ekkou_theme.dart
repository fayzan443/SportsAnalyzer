import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// EkkoU athletic design tokens — dark base with clear accent hierarchy.
class EkkoUColors {
  static const surface = Color(0xFF0E1214);
  static const surfaceContainer = Color(0xFF1A2024);
  static const surfaceContainerLow = Color(0xFF151A1D);
  static const surfaceContainerLowest = Color(0xFF0A0D0E);
  static const surfaceVariant = Color(0xFF2A3236);
  static const onSurface = Color(0xFFF2F4F5);
  static const onSurfaceVariant = Color(0xFFB8C0C4);
  static const voltGreen = Color(0xFFD2F000);
  static const voltAccent = Color(0xFFE8FF4D);
  static const onPrimary = Color(0xFF1C2400);
  static const outline = Color(0xFF8A9398);
  static const outlineVariant = Color(0xFF3D464B);
  static const outlineMuted = Color(0x4D8A9398);
  static const surfaceGlass = Color(0xE61A2024);
  static const dataBlue = Color(0xFF4B9BFF);
  static const warmOrange = Color(0xFFFF9F43);
  static const softTeal = Color(0xFF2DD4BF);
  static const violet = Color(0xFFA78BFA);
  static const rose = Color(0xFFFB7185);
  static const error = Color(0xFFFF8A80);

  /// Accent cycle for lists / sport tiles (readable on dark).
  static const accents = <Color>[
    voltGreen,
    dataBlue,
    warmOrange,
    softTeal,
    violet,
    rose,
  ];

  static Color accentAt(int index) => accents[index.abs() % accents.length];

  static Color score(num value) {
    if (value >= 80) return voltGreen;
    if (value >= 65) return dataBlue;
    if (value >= 45) return warmOrange;
    return error;
  }
}

class EkkoUText {
  static TextStyle displayLg(BuildContext context) => GoogleFonts.inter(
        fontSize: 36,
        fontWeight: FontWeight.w800,
        height: 1.1,
        letterSpacing: -0.02,
        color: EkkoUColors.onSurface,
      );

  static TextStyle headlineLg({Color? color}) => GoogleFonts.inter(
        fontSize: 32,
        fontWeight: FontWeight.w700,
        height: 1.2,
        color: color ?? Colors.white,
      );

  static TextStyle headlineMd({Color? color}) => GoogleFonts.inter(
        fontSize: 24,
        fontWeight: FontWeight.w700,
        height: 1.2,
        color: color ?? Colors.white,
      );

  static TextStyle bodyLg({Color? color}) => GoogleFonts.inter(
        fontSize: 18,
        fontWeight: FontWeight.w400,
        height: 1.5,
        color: color ?? EkkoUColors.onSurfaceVariant,
      );

  static TextStyle bodyMd({Color? color}) => GoogleFonts.inter(
        fontSize: 16,
        fontWeight: FontWeight.w400,
        height: 1.5,
        color: color ?? EkkoUColors.onSurface,
      );

  static TextStyle labelMd({Color? color}) => GoogleFonts.jetBrainsMono(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        letterSpacing: 1.4,
        color: color ?? EkkoUColors.onSurfaceVariant,
      );

  static TextStyle labelSm({Color? color}) => GoogleFonts.jetBrainsMono(
        fontSize: 10,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.5,
        color: color ?? EkkoUColors.onSurfaceVariant,
      );
}

import 'package:flutter/material.dart';

/// Palette Tawsila : bleu méditerranéen, rouge du drapeau, sable du Sud.
class AppColors {
  AppColors._();

  static const primary = Color(0xFF0E5A8A);
  static const primaryDark = Color(0xFF073B5C);
  static const primaryLight = Color(0xFFE3F0F9);
  static const accent = Color(0xFFE74C3C);
  static const accentLight = Color(0xFFFDECEA);
  static const sand = Color(0xFFF6EBDA);

  static const background = Color(0xFFF5F7FA);
  static const surface = Colors.white;
  static const border = Color(0xFFE3E8EF);

  static const text = Color(0xFF0F1B2D);
  static const textMuted = Color(0xFF66768C);

  static const success = Color(0xFF1E9E6A);
  static const successLight = Color(0xFFE3F6EE);
  static const warning = Color(0xFFE59A1A);
  static const warningLight = Color(0xFFFFF3DD);
  static const danger = Color(0xFFD64545);
  static const dangerLight = Color(0xFFFCE8E8);
  static const neutralLight = Color(0xFFEEF1F5);

  static const heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF0E5A8A), Color(0xFF073B5C)],
  );
}

import 'package:flutter/material.dart';
import 'app_colors.dart';

/// Elderly-First Typographic Scale extracted from Figma Artboards.
abstract final class AppTypography {
  static const String arabicFontFamily = 'Cairo';
  static const String numericFontFamily = 'PlusJakartaSans';

  static const TextStyle displayVitalXl = TextStyle(
    fontFamily: numericFontFamily,
    fontFamilyFallback: [arabicFontFamily],
    fontSize: 34,
    height: 1.15,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.5,
    color: AppColors.textPrimaryInk,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static const TextStyle headlineScreenLg = TextStyle(
    fontFamily: arabicFontFamily,
    fontSize: 27,
    height: 1.25,
    fontWeight: FontWeight.w700,
    color: AppColors.primaryNavyDeepest,
  );

  static const TextStyle titlePageMd = TextStyle(
    fontFamily: arabicFontFamily,
    fontSize: 21,
    height: 1.30,
    fontWeight: FontWeight.w700,
    color: AppColors.primaryNavyDeepest,
  );

  static const TextStyle titleSectionSm = TextStyle(
    fontFamily: arabicFontFamily,
    fontSize: 18.5,
    height: 1.35,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimaryInk,
  );

  static const TextStyle bodyEmphasizedLg = TextStyle(
    fontFamily: arabicFontFamily,
    fontSize: 16.5,
    height: 1.45,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimaryInk,
  );

  static const TextStyle bodyDefaultMd = TextStyle(
    fontFamily: arabicFontFamily,
    fontSize: 15,
    height: 1.55,
    fontWeight: FontWeight.w500,
    color: AppColors.textBodySecondary,
  );

  static const TextStyle labelBadgeSm = TextStyle(
    fontFamily: arabicFontFamily,
    fontSize: 12.5,
    height: 1.40,
    fontWeight: FontWeight.w600,
    color: AppColors.textBodySecondary,
  );

  static const TextStyle captionNavXs = TextStyle(
    fontFamily: arabicFontFamily,
    fontSize: 11,
    height: 1.30,
    fontWeight: FontWeight.w600,
    color: AppColors.textMutedCaption,
  );
}

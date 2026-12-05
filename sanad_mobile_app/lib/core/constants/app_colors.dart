import 'package:flutter/material.dart';

/// SANAD Design System Tokens extracted 100% from the 37 Figma artboards.
abstract final class AppColors {
  // 2.1 Primary & Brand Colors (Navy & Medical Blue)
  static const Color primaryBrandNavy = Color(0xFF00254E);
  static const Color primaryNavyDark = Color(0xFF001C39);
  static const Color primaryNavyDeepest = Color(0xFF001B3C);
  static const Color secondaryDeepNavy = Color(0xFF123B6D);
  static const Color interactiveMedicalBlue = Color(0xFF2060A3);
  static const Color deepMedicalBlue = Color(0xFF004883);
  static const Color softBlueContainer = Color(0xFFD4E3FF);
  static const Color lightBlueAccent = Color(0xFFA8C8FF);
  static const Color skyBlueHighlight = Color(0xFF80B6FE);
  static const Color disabledButtonSlate = Color(0xFF7C93AB);

  // 2.2 Secondary Warm Gold & Amber Accents (SANAD Care Identity)
  static const Color sanadWarmGold = Color(0xFFF0BF56);
  static const Color goldAccentMedium = Color(0xFFD4A63F);
  static const Color goldBorderMuted = Color(0xFFCB9E38);
  static const Color softAmberBadge = Color(0xFFFFDEA1);
  static const Color warmCreamSurface = Color(0xFFFFF4DC);
  static const Color onAmberDark = Color(0xFF5C4300);
  static const Color onAmberDeep = Color(0xFF322300);
  static const Color onAmberInk = Color(0xFF261900);

  // 2.3 Semantic Status & Emergency Colors (SOS, Clinical Alerts & Vitals)
  static const Color emergencyCrimson = Color(0xFFBA1A1A);
  static const Color emergencyRedBright = Color(0xFFDC2626);
  static const Color emergencyRedDark = Color(0xFF93000A);
  static const Color softRoseContainer = Color(0xFFFFDAD6);
  static const Color clinicalStableGreen = Color(0xFF10B981);
  static const Color clinicalMintAccent = Color(0xFF34D399);
  static const Color softGreenContainer = Color(0xFFD1FAE5);
  static const Color onGreenDark = Color(0xFF065F46);

  // 2.4 Neutral Surfaces, Text Hierarchy & Borders
  static const Color scaffoldBackground = Color(0xFFF7F9FB);
  static const Color cardSurfaceWhite = Color(0xFFFFFFFF);
  static const Color surfaceContainerLow = Color(0xFFF2F4F6);
  static const Color surfaceContainerMid = Color(0xFFECEEF0);
  static const Color surfaceContainerHigh = Color(0xFFE6E8EA);
  static const Color textPrimaryInk = Color(0xFF191C1E);
  static const Color textSlateDark = Color(0xFF0F172A);
  static const Color textBodySecondary = Color(0xFF43474F);
  static const Color textMutedCaption = Color(0xFF737780);
  static const Color textPlaceholder = Color(0xFF9CA3AF);
  static const Color borderOutline = Color(0xFFC3C6D0);
  static const Color dividerHairline = Color(0xFFE5E7EB);

  // Gradients
  static const LinearGradient heroNavyGradient = LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [primaryBrandNavy, primaryNavyDark],
  );

  static const LinearGradient supportNavyGradient = LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [secondaryDeepNavy, primaryBrandNavy],
  );
}

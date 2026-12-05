import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import '../constants/app_colors.dart';
import '../constants/app_dimensions.dart';
import '../constants/app_typography.dart';
import 'sanad_motion.dart';

abstract final class SanadTheme {
  static ThemeData buildLightTheme({bool highContrast = false}) {
    final primaryColor =
        highContrast ? AppColors.primaryNavyDeepest : AppColors.primaryBrandNavy;
    final surfaceBg =
        highContrast ? Colors.white : AppColors.scaffoldBackground;
    final inkColor = highContrast ? Colors.black : AppColors.textPrimaryInk;
    final outlineColor =
        highContrast ? Colors.black87 : AppColors.borderOutline;

    return ThemeData(
      useMaterial3: true,
      fontFamily: AppTypography.arabicFontFamily,
      scaffoldBackgroundColor: surfaceBg,
      colorScheme: ColorScheme.light(
        primary: primaryColor,
        onPrimary: Colors.white,
        secondary: AppColors.sanadWarmGold,
        onSecondary: AppColors.primaryNavyDeepest,
        tertiary: AppColors.interactiveMedicalBlue,
        error: AppColors.emergencyCrimson,
        onError: Colors.white,
        surface: AppColors.cardSurfaceWhite,
        onSurface: inkColor,
        outline: outlineColor,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: surfaceBg,
        foregroundColor: highContrast ? Colors.black : AppColors.primaryNavyDeepest,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: AppTypography.titlePageMd.copyWith(color: inkColor),
      ),
      cardTheme: CardThemeData(
        color: AppColors.cardSurfaceWhite,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppDimensions.radiusCard),
          side: BorderSide(
            color: highContrast ? Colors.black87 : AppColors.dividerHairline,
            width: highContrast ? 1.6 : 1.0,
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primaryColor,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppColors.disabledButtonSlate,
          disabledForegroundColor: Colors.white,
          minimumSize: const Size(64, AppDimensions.buttonHeightPrimary),
          elevation: 0,
          textStyle: AppTypography.bodyEmphasizedLg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppDimensions.radiusButton),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primaryColor,
          minimumSize: const Size(64, AppDimensions.buttonHeightSecondary),
          side: BorderSide(
            color: outlineColor,
            width: highContrast ? 2.0 : 1.4,
          ),
          textStyle: AppTypography.bodyEmphasizedLg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppDimensions.radiusButton),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: highContrast ? Colors.white : AppColors.surfaceContainerLow,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        hintStyle: AppTypography.bodyDefaultMd.copyWith(
          color: highContrast
              ? AppColors.textBodySecondary
              : AppColors.textPlaceholder,
        ),
        labelStyle: AppTypography.bodyDefaultMd.copyWith(
          color: highContrast ? Colors.black : AppColors.textBodySecondary,
          fontWeight: FontWeight.w600,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppDimensions.radiusInput),
          borderSide: BorderSide(
            color: outlineColor,
            width: highContrast ? 1.8 : 1.0,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppDimensions.radiusInput),
          borderSide: BorderSide(
            color: primaryColor,
            width: highContrast ? 2.4 : 2.0,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppDimensions.radiusInput),
          borderSide: const BorderSide(color: AppColors.emergencyCrimson, width: 1.4),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppDimensions.radiusInput),
          borderSide: const BorderSide(color: AppColors.emergencyCrimson, width: 2.0),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: highContrast ? Colors.black54 : AppColors.dividerHairline,
        thickness: highContrast ? 1.5 : 1,
        space: 1,
      ),
      splashFactory: InkRipple.splashFactory,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: SanadPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.windows: SanadPageTransitionsBuilder(),
        },
      ),
    );
  }
}

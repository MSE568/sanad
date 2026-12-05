import 'package:flutter/material.dart';

abstract final class AppDimensions {
  static const double designWidth = 406.0;
  static const double designHeight = 848.0;

  static const double pageHorizontalMargin = 20.0;
  static const double sectionVerticalSpacing = 22.0;
  static const double cardStackGap = 14.0;

  static const double radiusCard = 16.0;
  static const double radiusHero = 24.0;
  static const double radiusButton = 14.0;
  static const double radiusInput = 13.0;
  static const double radiusPill = 9999.0;

  static const double buttonHeightPrimary = 56.0;
  static const double buttonHeightSecondary = 52.0;
  static const double inputMinHeight = 52.0;
  static const double statusAccentBarWidth = 5.0;

  static const List<BoxShadow> cardAmbientShadow = [
    BoxShadow(
      color: Color(0x0D00254E),
      blurRadius: 16,
      offset: Offset(0, 4),
    ),
  ];

  static const List<BoxShadow> heroElevatedShadow = [
    BoxShadow(
      color: Color(0x1F00254E),
      blurRadius: 28,
      offset: Offset(0, 10),
    ),
  ];
}

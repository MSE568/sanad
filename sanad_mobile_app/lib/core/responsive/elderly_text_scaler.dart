import 'package:flutter/widgets.dart';

class ElderlyTextScaler {
  /// Aligned 100% with OpenAPI 3.1: NORMAL | LARGE | EXTRA_LARGE
  static TextScaler resolve(BuildContext context, String fontScalePreset) {
    final systemFactor = MediaQuery.textScalerOf(context).scale(1.0);
    final appBonus = switch (fontScalePreset) {
      'EXTRA_LARGE' => 1.25,
      'LARGE' || 'LARGE_COMFORTABLE' => 1.12,
      _ => 1.0,
    };
    if (systemFactor > 1.45) {
      return TextScaler.linear(systemFactor);
    }
    return TextScaler.linear((systemFactor * appBonus).clamp(1.0, 1.45));
  }
}

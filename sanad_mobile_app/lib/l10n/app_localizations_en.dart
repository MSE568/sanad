// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'SANAD — With You Every Step';

  @override
  String get brandName => 'SANAD';

  @override
  String get brandTagline => 'With You Every Step';

  @override
  String get sosLabel => 'Emergency SOS';

  @override
  String get loginTitle => 'Sign In';

  @override
  String get logoutLabel => 'Sign Out';

  @override
  String get medicationsTitle => 'My Daily Medications';

  @override
  String get healthRecordTitle => 'Health Record & Vitals';

  @override
  String get careCircleTitle => 'Care Circle';

  @override
  String get notificationsTitle => 'Notifications & Alerts';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get offlineModeBanner =>
      'Offline mode — data is stored encrypted locally and will sync automatically';

  @override
  String get confirmDoseAction => 'Dose Taken';

  @override
  String get snoozeDoseAction => 'Snooze 15m';

  @override
  String get noMedicationsEmpty =>
      'No medications added yet. Add manually or scan a prescription.';

  @override
  String get noVitalsEmpty =>
      'No vital readings recorded yet. Add manually or pair a BLE medical device.';

  @override
  String get voiceAssistantTitle => 'SANAD Smart Voice Assistant';
}

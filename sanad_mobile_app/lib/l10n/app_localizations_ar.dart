// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get appTitle => 'سَنَد — معك في كل خطوة';

  @override
  String get brandName => 'سَنَد';

  @override
  String get brandTagline => 'معك في كل خطوة';

  @override
  String get sosLabel => 'طوارئ SOS';

  @override
  String get loginTitle => 'تسجيل الدخول';

  @override
  String get logoutLabel => 'تسجيل الخروج';

  @override
  String get medicationsTitle => 'أدويتي اليومية';

  @override
  String get healthRecordTitle => 'السجل الصحي والمؤشرات';

  @override
  String get careCircleTitle => 'دائرة الرعاية';

  @override
  String get notificationsTitle => 'الإشعارات والتنبيهات';

  @override
  String get settingsTitle => 'الإعدادات';

  @override
  String get offlineModeBanner =>
      'أنت في الوضع غير المتصل — يتم حفظ بياناتك محلياً ومزامنتها تلقائياً عند عودة الإنترنت';

  @override
  String get confirmDoseAction => 'أخذت الجرعة الآن';

  @override
  String get snoozeDoseAction => 'تأجيل ١٥ دقيقة';

  @override
  String get noMedicationsEmpty =>
      'لا توجد أدوية مسجلة بعد. أضف دواءك الأول يدوياً أو بتصوير الروشتة.';

  @override
  String get noVitalsEmpty =>
      'لا توجد قراءات حيوية مسجلة بعد. سجّل قياساً يدوياً أو عبر جهاز البلوتوث.';

  @override
  String get voiceAssistantTitle => 'مساعد سَنَد الصوتي الذكي';
}

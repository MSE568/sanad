import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_dimensions.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../core/widgets/sanad_widgets.dart';
import '../../../auth_and_registration/presentation/bloc/auth_session_bloc.dart';

/// Screen 12 — About the Application, Legal & Law 151/2020 Erasure (`حول التطبيق` — Figma Node `2001:4614`).
class AboutApplicationScreen extends StatefulWidget {
  const AboutApplicationScreen({super.key});

  @override
  State<AboutApplicationScreen> createState() => _AboutApplicationScreenState();
}

class _AboutApplicationScreenState extends State<AboutApplicationScreen> {
  late final Future<PackageInfo> _packageInfoFuture = PackageInfo.fromPlatform();

  static const List<(String, String, IconData)> _features = [
    (
      'تذكير ذكي بمواعيد الأدوية',
      'منبهات صوتية واضحة وفحص تعارض المادة الفعالة محلياً.',
      Icons.medication_rounded,
    ),
    (
      'ربط مباشر بالمرافقين والأطباء',
      'مزامنة آمنة عبر رمز QR موقّع وصلاحيات دقيقة (ABAC).',
      Icons.qr_code_rounded,
    ),
    (
      'نظام استغاثة ونجدة فورية (SOS)',
      'ثلاثة مستويات تشمل الإسعاف (123) والطبيب والمرافق العائلي.',
      Icons.emergency_rounded,
    ),
    (
      'قراءة الروشتات الطبية ذكياً',
      'تحليل الروشتات ومراجعة الجرعات بشرياً قبل الاعتماد.',
      Icons.document_scanner_rounded,
    ),
    (
      'مساعد صوتي وسهولة وصول فائقة',
      'دعم اللهجة المصرية وتكبير الخط حتى 1.45x لراحة العين.',
      Icons.record_voice_over_rounded,
    ),
  ];

  static const List<(String, String)> _legalDocs = [
    (
      'سياسة الخصوصية وحماية البيانات',
      'يلتزم تطبيق سَنَد بقانون حماية البيانات الشخصية المصري رقم ١٥١ لسنة ٢٠٢٠:\n'
          '• يتم تشفير جميع بياناتك الصحية والأدوية محلياً عبر AES-256 (Hive CE + Android Keystore / iOS Secure Enclave).\n'
          '• لا يتم مشاركة موقعك الجغرافي (GPS) إلا أثناء تفعيل حالة الطوارئ SOS فقط.\n'
          '• لك الحق الكامل في إلغاء ربط أي طبيب أو مرافق أو مسح بياناتك الشخصية في أي وقت.',
    ),
    (
      'شروط وأحكام الاستخدام',
      '• تطبيق سَنَد مصمم لمساعدة كبار السن وعائلاتهم والأطباء المعتمدين في تنظيم الجرعات ومتابعة القياسات الحيوية.\n'
          '• تُراجع شهادات الأطباء والصيدليات قبل تفعيل حساباتهم المهنية.\n'
          '• يُمنع مشاركة رموز التوثيق (OTP) أو رموز الربط الخاصة بحسابك مع أطراف غير موثوقة.',
    ),
    (
      'إخلاء المسؤولية الطبية والاستشارات',
      '• المعلومات الدوائية وتنبيهات التداخلات (ATC / DDInter 2.0) ومؤشر الاستقرار السريري (CSS v2.5) أدوات مساعدة لا تغني عن التشخيص الطبي المباشر.\n'
          '• في الحالات الحرجة والطارئة، يرجى الاتصال فوراً بالإسعاف المصري (123) أو التوجه لأقرب مستشفى.',
    ),
  ];

  void _showLegalSheet(BuildContext context, String title, String body) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.cardSurfaceWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: AppTypography.titlePageMd),
              const SizedBox(height: 12),
              Text(
                body,
                style: AppTypography.bodyDefaultMd.copyWith(height: 1.65),
              ),
              const SizedBox(height: 18),
              SanadPrimaryButton(
                label: 'فهمت — إغلاق',
                onPressed: () => Navigator.of(sheetCtx).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _confirmLaw151Erasure(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        title: Text(
          'طلب مسح البيانات (قانون ١٥١/٢٠٢٠)',
          style: AppTypography.titleSectionSm.copyWith(
            color: AppColors.emergencyCrimson,
          ),
        ),
        content: Text(
          'سيتم مسح جميع بياناتك الشخصية المشفرة المخزنة على هذا الجهاز وتسجيل خروجك فوراً وفق حق المحو في قانون حماية البيانات المصري ١٥١ لسنة ٢٠٢٠. هل تريد المتابعة؟',
          style: AppTypography.bodyDefaultMd,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dlgCtx).pop(),
            child: const Text('تراجع'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.emergencyCrimson,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              Navigator.of(dlgCtx).pop();
              try {
                context
                    .read<AuthSessionBloc>()
                    .add(const AuthAccountPiiErasureRequested());
              } catch (_) {}
            },
            child: const Text('تأكيد المسح والخروج'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<AuthSessionBloc, AuthSessionState>(
      listenWhen: (p, c) =>
          p.status != c.status && c.status == AuthStatus.unauthenticated,
      listener: (context, _) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text(
                'تم مسح البيانات الشخصية المحلية والخادم وإنهاء الجلسة وفق قانون ١٥١/٢٠٢٠.',
              ),
              backgroundColor: AppColors.primaryBrandNavy,
            ),
          );
        context.go(RouteNames.login);
      },
      child: Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      body: SafeArea(
        child: Column(
          children: [
            const SanadSubScreenHeader(title: 'حول التطبيق'),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppDimensions.pageHorizontalMargin,
                  8,
                  AppDimensions.pageHorizontalMargin,
                  32,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        color: AppColors.cardSurfaceWhite,
                        borderRadius: BorderRadius.circular(
                          AppDimensions.radiusHero,
                        ),
                        border: Border.all(color: AppColors.dividerHairline),
                      ),
                      child: Column(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: Image.asset(
                              'assets/illustrations/m3/s17_home_11915.png',
                              width: 64,
                              height: 64,
                              errorBuilder: (context, error, stackTrace) =>
                                  const Icon(
                                Icons.favorite_rounded,
                                size: 54,
                                color: AppColors.primaryBrandNavy,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'سَنَد — SANAD HEALTHCARE',
                            textAlign: TextAlign.center,
                            style: AppTypography.titlePageMd,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'مساعدك الصحي الذكي لحياة أكثر أمانًا وراحة',
                            textAlign: TextAlign.center,
                            style: AppTypography.bodyDefaultMd,
                          ),
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.softBlueContainer,
                              borderRadius: BorderRadius.circular(
                                AppDimensions.radiusPill,
                              ),
                            ),
                            child: FutureBuilder<PackageInfo>(
                              future: _packageInfoFuture,
                              builder: (context, snap) {
                                final versionText = snap.hasData
                                    ? 'v${snap.data!.version} (${snap.data!.buildNumber})'
                                    : 'v2.5.0';
                                return Text(
                                  '• الإصدار $versionText',
                                  style: AppTypography.captionNavXs.copyWith(
                                    color: AppColors.deepMedicalBlue,
                                    fontWeight: FontWeight.w800,
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(
                      height: AppDimensions.sectionVerticalSpacing,
                    ),
                    Text(
                      'نبذة عن تطبيق سند',
                      style: AppTypography.titleSectionSm,
                    ),
                    const SizedBox(height: 10),
                    for (final feat in _features) ...[
                      SanadStatusCard(
                        rightAccentColor: AppColors.primaryBrandNavy,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              feat.$3,
                              color: AppColors.interactiveMedicalBlue,
                              size: 24,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    feat.$1,
                                    style: AppTypography.bodyEmphasizedLg,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    feat.$2,
                                    style: AppTypography.captionNavXs,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    const SizedBox(height: 12),
                    Text(
                      'الخصوصية والشروط القانونية',
                      style: AppTypography.titleSectionSm,
                    ),
                    const SizedBox(height: 10),
                    for (final doc in _legalDocs) ...[
                      Material(
                        color: AppColors.cardSurfaceWhite,
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () =>
                              _showLegalSheet(context, doc.$1, doc.$2),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppColors.dividerHairline,
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    doc.$1,
                                    style: AppTypography.bodyDefaultMd.copyWith(
                                      color: AppColors.textPrimaryInk,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                const Icon(Icons.chevron_right_rounded),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    const SizedBox(height: 12),
                    SanadPrimaryButton(
                      label: 'حذف الحساب ومسح البيانات (قانون ١٥١/٢٠٢٠)',
                      leadingIcon: Icons.delete_forever_rounded,
                      backgroundColor: AppColors.softRoseContainer,
                      foregroundColor: AppColors.emergencyRedDark,
                      onPressed: () => _confirmLaw151Erasure(context),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'تطبيق سنَد للرعاية الصحية الذكية © 2026',
                      textAlign: TextAlign.center,
                      style: AppTypography.captionNavXs,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}

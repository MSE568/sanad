import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_dimensions.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/constants/sanad_app_constants.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../core/services/location_gps_service.dart';
import '../../../../core/theme/sanad_motion.dart';
import '../../../../core/widgets/sanad_widgets.dart';
import '../bloc/profile_settings_bloc.dart';

/// Screen 11 — Help & Technical Support (`المساعدة والدعم` — Figma Node `2001:4452`).
class HelpSupportScreen extends StatefulWidget {
  const HelpSupportScreen({super.key});

  @override
  State<HelpSupportScreen> createState() => _HelpSupportScreenState();
}

class _HelpSupportScreenState extends State<HelpSupportScreen> {
  int? _expandedFaqIndex = 0;

  static const List<(String, String)> _faqs = [
    (
      'كيف أضيف دواءً جديداً أو أصوّر الروشتة؟',
      'من الشاشة الرئيسية اضغط على "تصوير الروشتة" والتقط صورة واضحة، أو افتح تبويب "الأدوية" واضغط "+ إضافة دواء".',
    ),
    (
      'كيف أربط حساب طبيبي أو ابني المرافق؟',
      'من الإعدادات اختر "إضافة شخص جديد" ثم امسح رمز QR الخاص بالطبيب أو المرافق بلمسة واحدة.',
    ),
    (
      'متى أستخدم زر الطوارئ SOS؟',
      'عند الشعور بأي عارض صحي طارئ اضغط زر SOS الأوسط واختر الإسعاف (123) أو طبيبك أو مرافقك العائلي.',
    ),
    (
      'هل يعمل تذكير الأدوية بدون إنترنت؟',
      'نعم، جميع مواعيد أدويتك وتنبيهاتك الصوتية وفحص التعارض الدوائي تعمل محلياً حتى عند انقطاع الإنترنت.',
    ),
    (
      'كيف أتواصل مع طبيبي المعالج؟',
      'اضغط أيقونة الرسائل في أعلى الشاشة لفتح محادثة مشفرة مباشرة مع طبيبك أو إرسال رد سريع بلمسة واحدة.',
    ),
  ];

  void _openSupportTicketDialog({
    required String title,
    required String hintText,
    required String categoryLabel,
    required String ticketType,
  }) {
    showDialog<void>(
      context: context,
      builder: (_) => _SupportTicketDialog(
        title: title,
        hintText: hintText,
        onSubmit: (details) {
          context.read<ProfileSettingsBloc>().add(
                SupportTicketSubmitted(
                  subjectAr: categoryLabel,
                  descriptionAr: details,
                  ticketType: ticketType,
                ),
              );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      body: SafeArea(
        child: Column(
          children: [
            const SanadSubScreenHeader(title: 'المساعدة والدعم'),
            Expanded(
              child: BlocListener<ProfileSettingsBloc, ProfileSettingsState>(
                listenWhen: (p, c) =>
                    p.feedbackNonce != c.feedbackNonce &&
                    c.lastFeedbackAr != null,
                listener: (context, state) {
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      SnackBar(
                        content: Text(state.lastFeedbackAr!),
                        backgroundColor: AppColors.primaryBrandNavy,
                      ),
                    );
                },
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
                    // Hero Support Card with direct 19800 Hotline dial
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        gradient: AppColors.heroNavyGradient,
                        borderRadius: BorderRadius.circular(
                          AppDimensions.radiusHero,
                        ),
                        boxShadow: AppDimensions.heroElevatedShadow,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          InkWell(
                            borderRadius: BorderRadius.circular(
                              AppDimensions.radiusPill,
                            ),
                            onTap: () async {
                              if (sl.isRegistered<
                                  LocationGpsAndEmergencyFallbackService>()) {
                                final dialed = await sl<
                                        LocationGpsAndEmergencyFallbackService>()
                                    .dialElderlySupport19800();
                                if (!dialed && context.mounted) {
                                  ScaffoldMessenger.of(context)
                                    ..hideCurrentSnackBar()
                                    ..showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'تعذر فتح تطبيق الاتصال لطلب 19800.',
                                        ),
                                        backgroundColor:
                                            AppColors.emergencyCrimson,
                                      ),
                                    );
                                }
                              }
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(
                                  AppDimensions.radiusPill,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.phone_in_talk_rounded,
                                    color: AppColors.sanadWarmGold,
                                    size: 16,
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      'دعم مدار الساعة • الخط الساخن ${SanadAppConstants.sanadSupportHotline}',
                                      style:
                                          AppTypography.captionNavXs.copyWith(
                                        color: AppColors.sanadWarmGold,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'فريق سَنَد في خدمتك',
                            style: AppTypography.headlineScreenLg.copyWith(
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              _HeroPill(label: 'رعاية مخصصة لكبار السن'),
                              _HeroPill(label: 'استجابة فورية'),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(
                      height: AppDimensions.sectionVerticalSpacing,
                    ),

                    Text(
                      'قنوات المساعدة المباشرة',
                      style: AppTypography.titleSectionSm,
                    ),
                    const SizedBox(height: 10),
                    _SupportChannelCard(
                      title: 'التواصل مع الدعم الفني',
                      subtitle: 'محادثة مباشرة مع ممثل خدمة كبار السن',
                      icon: Icons.support_agent_rounded,
                      iconBg: AppColors.softBlueContainer,
                      iconColor: AppColors.interactiveMedicalBlue,
                      onTap: () => context.push(RouteNames.chatRooms),
                    ),
                    const SizedBox(height: 10),
                    _SupportChannelCard(
                      title: 'الإبلاغ عن مشكلة تقنية',
                      subtitle: 'نموذج مبسط لإرسال ملاحظتك الفنية فوراً',
                      icon: Icons.report_problem_rounded,
                      iconBg: AppColors.softRoseContainer,
                      iconColor: AppColors.emergencyCrimson,
                      onTap: () => _openSupportTicketDialog(
                        title: 'الإبلاغ عن مشكلة تقنية',
                        hintText: 'صف المشكلة التقنية التي واجهتك باختصار...',
                        categoryLabel: 'بلاغ تقني',
                        ticketType: 'ISSUE_REPORT',
                      ),
                    ),
                    const SizedBox(height: 10),
                    _SupportChannelCard(
                      title: 'إرسال استفسار لفريق الرعاية',
                      subtitle: 'سؤال غير عاجل حول خدمات تطبيق سند',
                      icon: Icons.help_outline_rounded,
                      iconBg: AppColors.softAmberBadge,
                      iconColor: AppColors.onAmberDeep,
                      onTap: () => _openSupportTicketDialog(
                        title: 'إرسال استفسار لفريق الرعاية',
                        hintText: 'اكتب استفسارك وسيرد عليك فريق الدعم قريباً...',
                        categoryLabel: 'استفسار رعاية',
                        ticketType: 'INQUIRY',
                      ),
                    ),
                    const SizedBox(
                      height: AppDimensions.sectionVerticalSpacing,
                    ),

                    Text(
                      'الأسئلة الشائعة — إرشادات سهلة',
                      style: AppTypography.titleSectionSm,
                    ),
                    const SizedBox(height: 10),
                    for (int i = 0; i < _faqs.length; i++) ...[
                      Material(
                        color: AppColors.cardSurfaceWhite,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => setState(() {
                            _expandedFaqIndex =
                                _expandedFaqIndex == i ? null : i;
                          }),
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: AppColors.dividerHairline,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        _faqs[i].$1,
                                        style: AppTypography.bodyEmphasizedLg,
                                      ),
                                    ),
                                    AnimatedRotation(
                                      turns: _expandedFaqIndex == i ? 0.5 : 0.0,
                                      duration: SanadMotion.durationOf(
                                        context,
                                        SanadMotion.stateChange,
                                      ),
                                      curve: SanadMotion.standardCurve,
                                      child: const Icon(
                                        Icons.expand_more_rounded,
                                      ),
                                    ),
                                  ],
                                ),
                                SanadAnimatedExpandable(
                                  expanded: _expandedFaqIndex == i,
                                  child: Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: Text(
                                      _faqs[i].$2,
                                      style: AppTypography.bodyDefaultMd,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                  ],
                ),
              ),
            ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SupportTicketDialog extends StatefulWidget {
  final String title;
  final String hintText;
  final ValueChanged<String> onSubmit;

  const _SupportTicketDialog({
    required this.title,
    required this.hintText,
    required this.onSubmit,
  });

  @override
  State<_SupportTicketDialog> createState() => _SupportTicketDialogState();
}

class _SupportTicketDialogState extends State<_SupportTicketDialog> {
  final _ctrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title, style: AppTypography.titleSectionSm),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            controller: _ctrl,
            maxLines: 3,
            decoration: InputDecoration(
              hintText: widget.hintText,
              errorText: _error,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        ElevatedButton(
          onPressed: () {
            final text = _ctrl.text.trim();
            if (text.length < 5) {
              setState(() => _error = 'يرجى كتابة ٥ أحرف على الأقل.');
              return;
            }
            widget.onSubmit(text);
            Navigator.of(context).pop();
          },
          child: const Text('إرسال'),
        ),
      ],
    );
  }
}

class _HeroPill extends StatelessWidget {
  final String label;

  const _HeroPill({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
      ),
      child: Text(
        label,
        style: AppTypography.captionNavXs.copyWith(color: Colors.white),
      ),
    );
  }
}

class _SupportChannelCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final VoidCallback onTap;

  const _SupportChannelCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SanadStatusCard(
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: iconColor, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTypography.bodyEmphasizedLg),
                Text(subtitle, style: AppTypography.captionNavXs),
              ],
            ),
          ),
          const Icon(
            Icons.chevron_right_rounded,
            color: AppColors.textMutedCaption,
          ),
        ],
      ),
    );
  }
}

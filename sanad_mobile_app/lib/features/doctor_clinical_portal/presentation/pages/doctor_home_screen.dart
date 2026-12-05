import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_dimensions.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../core/theme/sanad_motion.dart';
import '../../../../core/widgets/sanad_widgets.dart';
import '../../../auth_and_registration/presentation/bloc/auth_session_bloc.dart';
import '../../../profile_settings_and_support/presentation/bloc/profile_settings_bloc.dart';
import '../bloc/doctor_portal_bloc.dart';
import '../widgets/sanad_doctor_bottom_nav_bar.dart';

String _toArabicDigits(int value) {
  const digits = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
  return value.toString().split('').map((c) {
    final idx = int.tryParse(c);
    return idx != null ? digits[idx] : c;
  }).join();
}

String _formatTodayArabicDate() {
  final now = DateTime.now();
  const weekdays = [
    'الاثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];
  const months = [
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];
  return '${weekdays[now.weekday - 1]}، ${_toArabicDigits(now.day)} ${months[now.month - 1]}';
}

/// Screen 37 — Doctor Portal Home Dashboard (`سَنَد الطبيب — مرحباً، د. أحمد` — Figma Node `2001:6110`).
class DoctorHomeScreen extends StatelessWidget {
  const DoctorHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      floatingActionButton: FloatingActionButton(
        heroTag: 'doc_home_chat_fab',
        backgroundColor: AppColors.primaryBrandNavy,
        foregroundColor: Colors.white,
        onPressed: () => context.push(RouteNames.chatRooms),
        child: const Icon(Icons.chat_rounded),
      ),
      bottomNavigationBar: const SanadDoctorBottomNavBar(currentIndex: 0),
      body: SafeArea(
        bottom: false,
        child: BlocConsumer<DoctorPortalBloc, DoctorPortalState>(
          listenWhen: (prev, curr) =>
              prev.feedbackNonce != curr.feedbackNonce &&
              curr.lastFeedbackAr != null,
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
          builder: (context, state) {
            final authState = context.watch<AuthSessionBloc>().state;
            final profState = context.watch<ProfileSettingsBloc>().state;
            final doctorName =
                (authState.userFullName?.trim().isNotEmpty ?? false)
                    ? authState.userFullName!.trim()
                    : (profState.fullNameAr.trim().isNotEmpty
                        ? profState.fullNameAr.trim()
                        : 'طبيب سَنَد');
            final now = DateTime.now();
            final todayDay = now.day.toString().padLeft(2, '0');
            final todayIso =
                '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
            final todayApts = state.appointments
                .where(
                  (a) =>
                      a.status != 'CANCELLED' &&
                      (a.dateIso.isNotEmpty
                          ? a.dateIso == todayIso
                          : a.dayNumber == todayDay),
                )
                .toList();

            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppDimensions.pageHorizontalMargin,
                16,
                AppDimensions.pageHorizontalMargin,
                32,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Welcome Card
                  SanadCalmEntrance(
                    child: Container(
                      padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      gradient: AppColors.heroNavyGradient,
                      borderRadius:
                          BorderRadius.circular(AppDimensions.radiusHero),
                      boxShadow: AppDimensions.heroElevatedShadow,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.softAmberBadge,
                                borderRadius: BorderRadius.circular(
                                  AppDimensions.radiusPill,
                                ),
                              ),
                              child: Text(
                                state.clinicNameAr.isNotEmpty
                                    ? state.clinicNameAr
                                    : 'بوابة الطبيب المعتمد',
                                style: AppTypography.captionNavXs.copyWith(
                                  color: AppColors.onAmberDeep,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            Text(
                              _formatTodayArabicDate(),
                              style: AppTypography.captionNavXs.copyWith(
                                color: AppColors.softBlueContainer,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'مرحباً، $doctorName ✓',
                          style: AppTypography.titlePageMd.copyWith(
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'إليك ملخص متابعة مرضاك اليوم في سَنَد الطبيب',
                          style: AppTypography.captionNavXs.copyWith(
                            color: AppColors.softBlueContainer,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ),
                  const SizedBox(height: 16),

                  // 3 Live KPI Metric Cards
                  SanadCalmEntrance(
                    delay: SanadMotion.staggerStep,
                    child: IntrinsicHeight(
                      child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: _DocKpiTile(
                            value: _toArabicDigits(state.patients.length),
                            label: 'مرضاي',
                            icon: Icons.groups_rounded,
                            color: AppColors.interactiveMedicalBlue,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _DocKpiTile(
                            value: _toArabicDigits(todayApts.length),
                            label: 'مواعيد اليوم',
                            icon: Icons.calendar_today_rounded,
                            color: AppColors.primaryBrandNavy,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _DocKpiTile(
                            value: _toArabicDigits(state.clinicalAlerts.length),
                            label: 'تنبيهات مهمة',
                            icon: Icons.monitor_heart_rounded,
                            color: AppColors.onAmberDark,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ),
                  const SizedBox(height: 14),

                  // Quick Navigation Switcher
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () =>
                              context.go(RouteNames.doctorPatients),
                          child: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('قائمة المرضى'),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () =>
                              context.go(RouteNames.doctorAppointments),
                          child: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('المواعيد'),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(
                    height: AppDimensions.sectionVerticalSpacing,
                  ),

                  // Live Clinical Alerts Feed
                  Text(
                    'تنبيهات المرضى — ${_toArabicDigits(state.clinicalAlerts.length)} تنبيهات سريرية',
                    style: AppTypography.titleSectionSm,
                  ),
                  const SizedBox(height: 10),
                  if (state.clinicalAlerts.isEmpty)
                    SanadStatusCard(
                      rightAccentColor: AppColors.clinicalStableGreen,
                      child: Text(
                        'لا توجد تنبيهات سريرية حرجة حالياً لجميع مرضاك المرتبطين.',
                        style: AppTypography.bodyDefaultMd,
                      ),
                    )
                  else
                    for (final alert in state.clinicalAlerts) ...[
                    SanadStatusCard(
                      rightAccentColor: alert.isHighPriority
                          ? AppColors.sanadWarmGold
                          : AppColors.interactiveMedicalBlue,
                      onTap: () =>
                          context.push('/doctor/patients/${alert.patientId}'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            alert.patientTitleAr,
                            style: AppTypography.bodyEmphasizedLg,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            alert.descriptionAr,
                            style: AppTypography.bodyDefaultMd,
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 12,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                'مراجعة السجل السريري >',
                                style: AppTypography.captionNavXs.copyWith(
                                  color: alert.isHighPriority
                                      ? AppColors.onAmberDark
                                      : AppColors.interactiveMedicalBlue,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              ActionChip(
                                label: Text(
                                  alert.reminderSent
                                      ? 'تم إرسال التذكير ✓'
                                      : 'إرسال تذكير للمريض',
                                  style: AppTypography.captionNavXs,
                                ),
                                onPressed: alert.reminderSent
                                    ? null
                                    : () => context
                                        .read<DoctorPortalBloc>()
                                        .add(
                                          DoctorAlertReminderSent(alert.id),
                                        ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  const SizedBox(height: 10),

                  // Today's Appointments Queue
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Text(
                        'مواعيد اليوم',
                        style: AppTypography.titleSectionSm,
                      ),
                      InkWell(
                        onTap: () => context.go(RouteNames.doctorAppointments),
                        child: Text(
                          'عرض الكل >',
                          style: AppTypography.labelBadgeSm.copyWith(
                            color: AppColors.interactiveMedicalBlue,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (todayApts.isEmpty)
                    SanadStatusCard(
                      rightAccentColor: AppColors.borderOutline,
                      child: Text(
                        'لا توجد مواعيد قادمة مجدولة حالياً.',
                        style: AppTypography.bodyDefaultMd,
                      ),
                    )
                  else
                    for (final apt in todayApts) ...[
                    SanadStatusCard(
                      rightAccentColor: AppColors.primaryBrandNavy,
                      onTap: () =>
                          context.push('/doctor/patients/${apt.patientId}'),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  apt.patientNameAr,
                                  style: AppTypography.bodyEmphasizedLg,
                                ),
                                Text(
                                  '${apt.timeAr} • ${apt.reasonAr}',
                                  style: AppTypography.captionNavXs,
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right_rounded),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _DocKpiTile extends StatelessWidget {
  final String value;
  final String label;
  final IconData icon;
  final Color color;

  const _DocKpiTile({
    required this.value,
    required this.label,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.cardSurfaceWhite,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.dividerHairline),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 6),
          Text(value, style: AppTypography.titlePageMd.copyWith(color: color)),
          Text(
            label,
            textAlign: TextAlign.center,
            style: AppTypography.captionNavXs,
          ),
        ],
      ),
    );
  }
}

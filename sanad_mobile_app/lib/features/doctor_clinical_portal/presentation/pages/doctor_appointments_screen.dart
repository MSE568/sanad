import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_dimensions.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/widgets/sanad_widgets.dart';
import '../bloc/doctor_portal_bloc.dart';
import '../widgets/sanad_doctor_bottom_nav_bar.dart';

/// Screen 36 — Doctor Portal: Appointments Calendar (`سَنَد الطبيب — المواعيد` — Figma Node `2001:6414`).
class DoctorAppointmentsScreen extends StatelessWidget {
  const DoctorAppointmentsScreen({super.key});

  static List<(String, String)> _buildCalendarDays() {
    const weekdays = [
      'الاثنين',
      'الثلاثاء',
      'الأربعاء',
      'الخميس',
      'الجمعة',
      'السبت',
      'الأحد',
    ];
    final today = DateTime.now();
    return [
      ('الكل', 'ALL'),
      for (int i = 0; i < 6; i++)
        (
          weekdays[today.add(Duration(days: i)).weekday - 1],
          today.add(Duration(days: i)).day.toString().padLeft(2, '0'),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      bottomNavigationBar: const SanadDoctorBottomNavBar(currentIndex: 2),
      body: SafeArea(
        bottom: false,
        child: BlocConsumer<DoctorPortalBloc, DoctorPortalState>(
          listenWhen: (p, c) =>
              p.feedbackNonce != c.feedbackNonce && c.lastFeedbackAr != null,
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
            final calendarDays = _buildCalendarDays();
            final now = DateTime.now();
            final todayDay = now.day.toString().padLeft(2, '0');
            final todayIso =
                '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
            final activeCalDay = state.selectedCalendarDay.isEmpty
                ? 'ALL'
                : state.selectedCalendarDay;
            final todayCount = state.appointments
                .where(
                  (a) =>
                      a.status != 'CANCELLED' &&
                      (a.dateIso.isNotEmpty
                          ? a.dateIso == todayIso
                          : a.dayNumber == todayDay),
                )
                .length;
            final upcomingCount = state.upcomingAppointmentsCount;
            final completedCount = state.completedAppointmentsCount;
            final cancelledCount = state.appointments
                .where((a) => a.status == 'CANCELLED')
                .length;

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
                  Text('المواعيد', style: AppTypography.headlineScreenLg),
                  const SizedBox(height: 12),

                  // 3 Live KPI Summary Cards
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: _AptSummaryBox(
                            count: '$todayCount',
                            label: 'اليوم',
                            color: AppColors.interactiveMedicalBlue,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _AptSummaryBox(
                            count: '$upcomingCount',
                            label: 'القادمة',
                            color: AppColors.onAmberDark,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _AptSummaryBox(
                            count: '$completedCount',
                            label: 'مكتملة',
                            color: AppColors.primaryBrandNavy,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Interactive Weekly Calendar Strip
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final day in calendarDays) ...[
                          InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => context
                                .read<DoctorPortalBloc>()
                                .add(DoctorCalendarDaySelected(day.$2)),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: activeCalDay == day.$2
                                    ? AppColors.secondaryDeepNavy
                                    : AppColors.cardSurfaceWhite,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: AppColors.dividerHairline,
                                ),
                              ),
                              child: Column(
                                children: [
                                  Text(
                                    day.$1,
                                    style: AppTypography.captionNavXs.copyWith(
                                      color: activeCalDay == day.$2
                                          ? Colors.white
                                          : AppColors.textMutedCaption,
                                    ),
                                  ),
                                  Text(
                                    day.$2 == 'ALL' ? '∞' : day.$2,
                                    style:
                                        AppTypography.bodyEmphasizedLg.copyWith(
                                      color: activeCalDay == day.$2
                                          ? AppColors.sanadWarmGold
                                          : AppColors.textPrimaryInk,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final f in [
                        ('ALL', 'الكل (${state.appointments.length})'),
                        ('UPCOMING', 'القادمة ($upcomingCount)'),
                        ('COMPLETED', 'مكتملة ($completedCount)'),
                        ('CANCELLED', 'ملغية ($cancelledCount)'),
                      ])
                        ChoiceChip(
                          label: Text(f.$2),
                          selected: state.appointmentFilter == f.$1,
                          selectedColor: AppColors.softBlueContainer,
                          onSelected: (_) => context
                              .read<DoctorPortalBloc>()
                              .add(DoctorAppointmentFilterChanged(f.$1)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    activeCalDay == 'ALL'
                        ? 'جميع المواعيد المجدولة'
                        : 'مواعيد يوم $activeCalDay',
                    style: AppTypography.titleSectionSm,
                  ),
                  const SizedBox(height: 10),
                  if (state.filteredAppointments.isEmpty)
                    SanadStatusCard(
                      rightAccentColor: AppColors.borderOutline,
                      child: Text(
                        'لا توجد مواعيد مطابقة لهذا اليوم أو الفلتر المختار.',
                        style: AppTypography.bodyDefaultMd,
                      ),
                    ),
                  for (final apt in state.filteredAppointments) ...[
                    SanadStatusCard(
                      rightAccentColor: apt.status == 'UPCOMING'
                          ? AppColors.sanadWarmGold
                          : (apt.status == 'COMPLETED'
                              ? AppColors.clinicalStableGreen
                              : AppColors.emergencyCrimson),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              Text(
                                '${apt.patientNameAr} (${apt.ageYears} سنة)',
                                style: AppTypography.bodyEmphasizedLg,
                              ),
                              Text(
                                apt.timeAr,
                                style: AppTypography.labelBadgeSm.copyWith(
                                  color: AppColors.primaryBrandNavy,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(apt.reasonAr, style: AppTypography.bodyDefaultMd),
                          const SizedBox(height: 6),
                          Text(
                            apt.badgeAr,
                            style: AppTypography.captionNavXs.copyWith(
                              color: apt.status == 'COMPLETED'
                                  ? AppColors.onGreenDark
                                  : (apt.status == 'CANCELLED'
                                      ? AppColors.emergencyCrimson
                                      : AppColors.onAmberDark),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              ElevatedButton(
                                onPressed: () => context
                                    .push('/doctor/patients/${apt.patientId}'),
                                child: const Text('ملف المريض'),
                              ),
                              if (apt.status == 'UPCOMING') ...[
                                OutlinedButton.icon(
                                  onPressed: () => context
                                      .read<DoctorPortalBloc>()
                                      .add(
                                        DoctorAppointmentStatusUpdated(
                                          appointmentId: apt.id,
                                          newStatus: 'COMPLETED',
                                        ),
                                      ),
                                  icon: const Icon(
                                    Icons.check_circle_outline_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('إتمام'),
                                ),
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.emergencyCrimson,
                                  ),
                                  onPressed: () {
                                    final bloc =
                                        context.read<DoctorPortalBloc>();
                                    showDialog<void>(
                                      context: context,
                                      builder: (dlgCtx) => AlertDialog(
                                        title: Text(
                                          'تأكيد إلغاء الموعد',
                                          style: AppTypography.titleSectionSm,
                                        ),
                                        content: Text(
                                          'هل تريد إلغاء موعد ${apt.patientNameAr} (${apt.timeAr})؟',
                                          style: AppTypography.bodyDefaultMd,
                                        ),
                                        actions: [
                                          TextButton(
                                            onPressed: () =>
                                                Navigator.of(dlgCtx).pop(),
                                            child: const Text('تراجع'),
                                          ),
                                          ElevatedButton(
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor:
                                                  AppColors.emergencyCrimson,
                                              foregroundColor: Colors.white,
                                            ),
                                            onPressed: () {
                                              bloc.add(
                                                DoctorAppointmentStatusUpdated(
                                                  appointmentId: apt.id,
                                                  newStatus: 'CANCELLED',
                                                ),
                                              );
                                              Navigator.of(dlgCtx).pop();
                                            },
                                            child: const Text('تأكيد الإلغاء'),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                  icon: const Icon(
                                    Icons.cancel_outlined,
                                    size: 18,
                                  ),
                                  label: const Text('إلغاء'),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.softBlueContainer,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      'اضغط على أي يوم في شريط الأسبوع لعرض مواعيده أو اختر "الكل".',
                      style: AppTypography.captionNavXs.copyWith(
                        color: AppColors.primaryBrandNavy,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _AptSummaryBox extends StatelessWidget {
  final String count;
  final String label;
  final Color color;

  const _AptSummaryBox({
    required this.count,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.cardSurfaceWhite,
        borderRadius: BorderRadius.circular(14),
        border: Border(top: BorderSide(color: color, width: 4)),
      ),
      child: Column(
        children: [
          Text(count, style: AppTypography.titlePageMd.copyWith(color: color)),
          Text(label, style: AppTypography.captionNavXs),
        ],
      ),
    );
  }
}

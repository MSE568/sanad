import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_dimensions.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../core/widgets/sanad_widgets.dart';
import '../../../care_circle_qr_and_chat/presentation/bloc/care_circle_qr_bloc.dart';
import '../bloc/profile_settings_bloc.dart';

class _AppointmentSlotOption {
  final String labelAr;
  final String scheduledStartUtcIso;

  const _AppointmentSlotOption(this.labelAr, this.scheduledStartUtcIso);
}

/// Screen 39 — Patient Appointment Booking (`حجز موعد للمريض` — `SANAD_15`).
class BookAppointmentScreen extends StatefulWidget {
  const BookAppointmentScreen({super.key});

  @override
  State<BookAppointmentScreen> createState() => _BookAppointmentScreenState();
}

class _BookAppointmentScreenState extends State<BookAppointmentScreen> {
  String _visitType = 'عيادة حضورية';
  int _selectedSlotIndex = 0;
  String? _selectedDoctorId;
  late final List<_AppointmentSlotOption> _slots = _buildUpcomingSlots();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        context
            .read<ProfileSettingsBloc>()
            .add(const ProfileSettingsHydrationRequested());
      } catch (_) {}
      try {
        context.read<CareCircleQrBloc>().add(const CareCircleHydrationRequested());
      } catch (_) {}
    });
  }

  static List<_AppointmentSlotOption> _buildUpcomingSlots() {
    const weekdays = [
      'الاثنين',
      'الثلاثاء',
      'الأربعاء',
      'الخميس',
      'الجمعة',
      'السبت',
      'الأحد',
    ];
    final specs = <(int dayOffset, int hour, int minute, String timeLabelAr)>[
      (1, 11, 0, '١١:٠٠ ص'),
      (2, 13, 30, '٠١:٣٠ م'),
      (3, 10, 0, '١٠:٠٠ ص'),
      (4, 17, 0, '٠٥:٠٠ م'),
    ];
    final now = DateTime.now();
    return [
      for (final s in specs)
        () {
          final target = DateTime(
            now.year,
            now.month,
            now.day + s.$1,
            s.$2,
            s.$3,
          );
          final wd = weekdays[target.weekday - 1];
          return _AppointmentSlotOption(
            '$wd ${target.day}/${target.month} • ${s.$4}',
            target.toUtc().toIso8601String(),
          );
        }(),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final profState = context.watch<ProfileSettingsBloc>().state;
    CareCircleQrState? qrState;
    try {
      qrState = context.watch<CareCircleQrBloc>().state;
    } catch (_) {}

    final connectedDoctors = (qrState?.directoryEntries ?? const [])
        .where((e) => e.roleCategory == 'DOCTOR' && e.isConnected)
        .map(
          (e) => VerifiedDoctorOption(
            id: (e.userId?.isNotEmpty ?? false) ? e.userId! : e.id,
            fullNameAr: e.nameAr,
            specialtyAr: e.roleBadgeAr,
            hospitalNameAr: e.subtitleAr,
          ),
        )
        .toList();

    final seenIds = <String>{for (final d in connectedDoctors) d.id};
    final allDoctors = <VerifiedDoctorOption>[
      ...connectedDoctors,
      for (final d in profState.doctorsDirectory)
        if (seenIds.add(d.id)) d,
    ];

    final activeDoctor = allDoctors
            .where((d) => d.id == _selectedDoctorId)
            .firstOrNull ??
        allDoctors.firstOrNull;

    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      body: SafeArea(
        child: Column(
          children: [
            const SanadSubScreenHeader(title: 'حجز موعد طبي'),
            Expanded(
              child: BlocListener<ProfileSettingsBloc, ProfileSettingsState>(
                listenWhen: (p, c) =>
                    p.feedbackNonce != c.feedbackNonce &&
                    c.lastFeedbackAr != null,
                listener: (context, state) {
                  final msg = state.lastFeedbackAr!;
                  final ok = msg.contains('تم تأكيد حجز');
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      SnackBar(
                        content: Text(msg),
                        backgroundColor: ok
                            ? AppColors.onGreenDark
                            : AppColors.emergencyCrimson,
                      ),
                    );
                  if (ok && context.canPop()) context.pop();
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
                    if (activeDoctor == null)
                      SanadStatusCard(
                        rightAccentColor: AppColors.sanadWarmGold,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'لا يوجد طبيب مرتبط أو متاح حالياً',
                              style: AppTypography.titleSectionSm,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'ابحث عن طبيبك المعتمد في دليل دائرة الرعاية أو امسح رمز QR لربط حسابه ثم احجز موعدك.',
                              style: AppTypography.bodyDefaultMd,
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              onPressed: () =>
                                  context.push(RouteNames.careCircleList),
                              icon: const Icon(Icons.person_add_alt_1_rounded),
                              label: const Text('تصفح دليل الأطباء المعتمدين'),
                            ),
                          ],
                        ),
                      )
                    else ...[
                      SanadStatusCard(
                        rightAccentColor: AppColors.interactiveMedicalBlue,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'الطبيب المختار للحجز',
                              style: AppTypography.captionNavXs,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              activeDoctor.fullNameAr,
                              style: AppTypography.titleSectionSm,
                            ),
                            Text(
                              [
                                if (activeDoctor.specialtyAr.isNotEmpty)
                                  activeDoctor.specialtyAr,
                                if (activeDoctor.hospitalNameAr.isNotEmpty)
                                  activeDoctor.hospitalNameAr,
                              ].join(' • '),
                              style: AppTypography.bodyDefaultMd,
                            ),
                            if (allDoctors.length > 1) ...[
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  for (final d in allDoctors)
                                    ChoiceChip(
                                      label: Text(d.fullNameAr),
                                      selected: d.id == activeDoctor.id,
                                      selectedColor:
                                          AppColors.softBlueContainer,
                                      onSelected: (_) => setState(
                                        () => _selectedDoctorId = d.id,
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    Text('اختر نوع الزيارة', style: AppTypography.titleSectionSm),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final mode in const [
                          'عيادة حضورية',
                          'استشارة صوتية/فيديو عن بُعد',
                        ])
                          ChoiceChip(
                            label: Text(mode),
                            selected: _visitType == mode,
                            selectedColor: AppColors.softBlueContainer,
                            onSelected: (_) =>
                                setState(() => _visitType = mode),
                          ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Text(
                      'المواعيد المتاحة هذا الأسبوع',
                      style: AppTypography.titleSectionSm,
                    ),
                    const SizedBox(height: 10),
                    for (int idx = 0; idx < _slots.length; idx++) ...[
                      SanadStatusCard(
                        rightAccentColor: _selectedSlotIndex == idx
                            ? AppColors.primaryBrandNavy
                            : AppColors.borderOutline,
                        onTap: () => setState(() => _selectedSlotIndex = idx),
                        child: Row(
                          children: [
                            Icon(
                              _selectedSlotIndex == idx
                                  ? Icons.radio_button_checked_rounded
                                  : Icons.radio_button_unchecked_rounded,
                              color: AppColors.primaryBrandNavy,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _slots[idx].labelAr,
                                style: AppTypography.bodyEmphasizedLg,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    const SizedBox(height: 14),
                    SanadPrimaryButton(
                      label: profState.isLoading
                          ? 'جاري تأكيد الحجز...'
                          : 'تأكيد حجز الموعد وإبلاغ المرافق',
                      isLoading: profState.isLoading,
                      leadingIcon: Icons.event_available_rounded,
                      onPressed: (activeDoctor == null || profState.isLoading)
                          ? null
                          : () {
                              final chosenSlot = _slots[_selectedSlotIndex];
                              context.read<ProfileSettingsBloc>().add(
                                    PatientAppointmentBooked(
                                      doctorId: activeDoctor.id,
                                      doctorNameAr: activeDoctor.fullNameAr,
                                      visitTypeAr: _visitType,
                                      slotLabelAr: chosenSlot.labelAr,
                                      scheduledStartUtcIso:
                                          chosenSlot.scheduledStartUtcIso,
                                    ),
                                  );
                            },
                    ),
                    BlocBuilder<ProfileSettingsBloc, ProfileSettingsState>(
                      builder: (context, profState) {
                        if (profState.bookedAppointments.isEmpty) {
                          return const SizedBox.shrink();
                        }
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const SizedBox(height: 20),
                            Text(
                              'مواعيدك المؤكدة (${profState.bookedAppointments.length})',
                              style: AppTypography.titleSectionSm,
                            ),
                            const SizedBox(height: 8),
                            for (final b in profState.bookedAppointments) ...[
                              SanadStatusCard(
                                rightAccentColor: AppColors.clinicalStableGreen,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${b.visitTypeAr} • ${b.slotLabelAr}',
                                      style: AppTypography.bodyEmphasizedLg,
                                    ),
                                    Text(
                                      b.doctorNameAr,
                                      style: AppTypography.captionNavXs,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 8),
                            ],
                          ],
                        );
                      },
                    ),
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

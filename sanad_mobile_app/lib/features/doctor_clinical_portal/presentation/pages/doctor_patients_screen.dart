import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_dimensions.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/widgets/sanad_widgets.dart';
import '../bloc/doctor_portal_bloc.dart';
import '../widgets/sanad_doctor_bottom_nav_bar.dart';

/// Screen 35 — Doctor Portal: My Patients Directory (`سَنَد الطبيب — مرضاي` — Figma Node `2001:6728`).
class DoctorPatientsScreen extends StatelessWidget {
  const DoctorPatientsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      bottomNavigationBar: const SanadDoctorBottomNavBar(currentIndex: 1),
      body: SafeArea(
        bottom: false,
        child: BlocBuilder<DoctorPortalBloc, DoctorPortalState>(
          builder: (context, state) {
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
                  Text(
                    state.clinicNameAr.isNotEmpty
                        ? 'سَنَد الطبيب — ${state.clinicNameAr}'
                        : 'سَنَد الطبيب — قائمة المرضى المرتبطين',
                    style: AppTypography.captionNavXs.copyWith(
                      color: AppColors.interactiveMedicalBlue,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      Text('مرضاي', style: AppTypography.headlineScreenLg),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.softBlueContainer,
                          borderRadius:
                              BorderRadius.circular(AppDimensions.radiusPill),
                        ),
                        child: Text(
                          '${state.patients.length} مرضى مرتبطين',
                          style: AppTypography.captionNavXs.copyWith(
                            color: AppColors.deepMedicalBlue,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    initialValue: state.patientSearchQuery,
                    onChanged: (q) => context
                        .read<DoctorPortalBloc>()
                        .add(DoctorPatientSearchChanged(q)),
                    decoration: const InputDecoration(
                      hintText: 'ابحث عن مريض بالاسم أو رقم التعريف (#SND)',
                      prefixIcon: Icon(Icons.search_rounded),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final f in const [
                        ('ALL', 'الكل'),
                        ('FOLLOW_UP', 'يحتاج متابعة'),
                        ('STABLE', 'مستقر'),
                      ])
                        ChoiceChip(
                          label: Text(f.$2),
                          selected: state.patientFilter == f.$1,
                          selectedColor: AppColors.softBlueContainer,
                          onSelected: (_) => context
                              .read<DoctorPortalBloc>()
                              .add(DoctorPatientFilterChanged(f.$1)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (state.filteredPatients.isEmpty)
                    SanadStatusCard(
                      rightAccentColor: AppColors.sanadWarmGold,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'لا يوجد مرضى مطابقين حالياً',
                            style: AppTypography.titleSectionSm,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'شارك رمز QR الخاص بعيادتك من صفحة الإعدادات لربط مرضاك ومتابعتهم فورياً.',
                            style: AppTypography.bodyDefaultMd,
                          ),
                        ],
                      ),
                    )
                  else
                    for (final patient in state.filteredPatients) ...[
                    SanadStatusCard(
                      rightAccentColor: patient.needsFollowUp
                          ? AppColors.sanadWarmGold
                          : AppColors.interactiveMedicalBlue,
                      onTap: () =>
                          context.push('/doctor/patients/${patient.id}'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              Text(
                                patient.nameAr,
                                style: AppTypography.titleSectionSm,
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: patient.needsFollowUp
                                      ? AppColors.softAmberBadge
                                      : AppColors.softBlueContainer,
                                  borderRadius: BorderRadius.circular(
                                    AppDimensions.radiusPill,
                                  ),
                                ),
                                child: Text(
                                  patient.needsFollowUp
                                      ? '• يحتاج متابعة'
                                      : '• مستقر',
                                  style: AppTypography.captionNavXs.copyWith(
                                    color: patient.needsFollowUp
                                        ? AppColors.onAmberDeep
                                        : AppColors.deepMedicalBlue,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${patient.ageYears} سنة • ${patient.genderAr} • ${patient.publicCode}',
                            style: AppTypography.bodyDefaultMd,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'آخر ضغط: ${patient.latestBpMmHg} ملم زئبق • ${patient.lastFollowUpAr}',
                            style: AppTypography.captionNavXs,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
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

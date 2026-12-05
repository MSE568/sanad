import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_dimensions.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../core/widgets/sanad_widgets.dart';
import '../bloc/care_circle_qr_bloc.dart';

/// Screen 26 — Add Care Circle Member Directory (`إضافة شخص` — Figma Node `2001:7238`).
class CareCircleDirectoryScreen extends StatelessWidget {
  const CareCircleDirectoryScreen({super.key});

  static const List<(String, String)> _categories = [
    ('ALL', 'الكل'),
    ('DOCTOR', 'الأطباء'),
    ('CAREGIVER', 'المرافقون'),
    ('PHARMACY', 'الصيدليات'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      body: SafeArea(
        child: Column(
          children: [
            const SanadSubScreenHeader(title: 'إضافة شخص'),
            Expanded(
              child: BlocConsumer<CareCircleQrBloc, CareCircleQrState>(
                listenWhen: (p, c) =>
                    p.feedbackNonce != c.feedbackNonce && c.feedbackAr != null,
                listener: (context, state) {
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      SnackBar(
                        content: Text(state.feedbackAr!),
                        backgroundColor: AppColors.primaryBrandNavy,
                      ),
                    );
                },
                builder: (context, state) {
                  return SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(
                      AppDimensions.pageHorizontalMargin,
                      8,
                      AppDimensions.pageHorizontalMargin,
                      32,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextFormField(
                          initialValue: state.searchQuery,
                          onChanged: (q) => context
                              .read<CareCircleQrBloc>()
                              .add(CareDirectorySearchUpdated(q)),
                          decoration: const InputDecoration(
                            hintText: 'ابحث بالاسم أو معرّف سند (DOC- / SND-)',
                            prefixIcon: Icon(Icons.search_rounded),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Material(
                          color: AppColors.softBlueContainer,
                          borderRadius: BorderRadius.circular(
                            AppDimensions.radiusCard,
                          ),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(
                              AppDimensions.radiusCard,
                            ),
                            onTap: () =>
                                context.push(RouteNames.careCircleQrScan),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Row(
                                children: [
                                  Container(
                                    width: 48,
                                    height: 48,
                                    decoration: BoxDecoration(
                                      color: AppColors.primaryBrandNavy,
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: const Icon(
                                      Icons.qr_code_scanner_rounded,
                                      color: AppColors.sanadWarmGold,
                                      size: 26,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'مسح رمز QR — سريع وسهل',
                                          style: AppTypography.bodyEmphasizedLg
                                              .copyWith(
                                            color: AppColors.primaryBrandNavy,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          'وجّه الكاميرا لرمز الطبيب أو الصيدلية للربط الفوري',
                                          style: AppTypography.captionNavXs
                                              .copyWith(
                                            color: AppColors.deepMedicalBlue,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Icon(
                                    Icons.chevron_right_rounded,
                                    color: AppColors.primaryBrandNavy,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final cat in _categories)
                              ChoiceChip(
                                label: Text(cat.$2),
                                selected: state.selectedCategory == cat.$1,
                                selectedColor: AppColors.softBlueContainer,
                                onSelected: (_) => context
                                    .read<CareCircleQrBloc>()
                                    .add(CareDirectoryFilterChanged(cat.$1)),
                              ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        if (state.filteredEntries.isEmpty)
                          SanadStatusCard(
                            rightAccentColor: AppColors.sanadWarmGold,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  'لا توجد نتائج مطابقة في الدليل',
                                  style: AppTypography.titleSectionSm,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'استخدم ماسح QR أعلاه أو أدخل معرّف سند للربط الفوري مع طبيبك أو مرافقك.',
                                  style: AppTypography.bodyDefaultMd,
                                ),
                              ],
                            ),
                          )
                        else
                          for (final entry in state.filteredEntries) ...[
                            _DirectoryMemberCard(entry: entry),
                            const SizedBox(height: 12),
                          ],
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DirectoryMemberCard extends StatelessWidget {
  final CareCircleDirectoryEntry entry;

  const _DirectoryMemberCard({required this.entry});

  @override
  Widget build(BuildContext context) {
    final isPharmacy = entry.roleCategory == 'PHARMACY';
    return SanadStatusCard(
      rightAccentColor: isPharmacy
          ? AppColors.interactiveMedicalBlue
          : AppColors.primaryBrandNavy,
      onTap: () => context.push('/care-circle/member/${entry.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.softBlueContainer,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
                ),
                child: Text(
                  entry.roleBadgeAr,
                  style: AppTypography.captionNavXs.copyWith(
                    color: AppColors.deepMedicalBlue,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                entry.publicCode,
                style: AppTypography.captionNavXs.copyWith(
                  fontFamily: AppTypography.numericFontFamily,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(entry.nameAr, style: AppTypography.titleSectionSm),
          const SizedBox(height: 3),
          Text(entry.subtitleAr, style: AppTypography.bodyDefaultMd),
          const SizedBox(height: 12),
          SanadPrimaryButton(
            label: entry.isConnected
                ? 'مرتبط بحسابك ✓'
                : (entry.isPending
                    ? 'تم إرسال الطلب • بانتظار القبول'
                    : (isPharmacy ? 'إرسال طلب ربط' : 'إرسال طلب اتصال')),
            backgroundColor: entry.isConnected
                ? AppColors.clinicalStableGreen
                : (isPharmacy
                    ? AppColors.interactiveMedicalBlue
                    : AppColors.primaryBrandNavy),
            onPressed: entry.isConnected || entry.isPending
                ? () => context.push('/care-circle/member/${entry.id}')
                : () => context
                    .read<CareCircleQrBloc>()
                    .add(CareConnectionRequested(entry.id)),
          ),
        ],
      ),
    );
  }
}

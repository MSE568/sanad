import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_dimensions.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/constants/sanad_app_constants.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/repositories/sanad_offline_first_repository.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../core/theme/sanad_motion.dart';
import '../../../auth_and_registration/presentation/bloc/auth_session_bloc.dart';
import '../../../care_circle_qr_and_chat/presentation/bloc/care_circle_qr_bloc.dart';
import '../bloc/emergency_sos_bloc.dart';

/// Shared Elderly-Accessible contact picker for choosing a specific Doctor or
/// Caregiver when multiple targets with phone numbers exist.
Future<CareCircleDirectoryEntry?> showSosContactPickerSheet(
  BuildContext context, {
  required String title,
  required List<CareCircleDirectoryEntry> contacts,
}) {
  return showModalBottomSheet<CareCircleDirectoryEntry>(
    context: context,
    backgroundColor: AppColors.cardSurfaceWhite,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              textAlign: TextAlign.center,
              style: AppTypography.titleSectionSm,
            ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 320),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: contacts.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (_, index) {
                  final entry = contacts[index];
                  return Material(
                    color: AppColors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(14),
                    child: ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      leading: CircleAvatar(
                        backgroundColor: entry.roleCategory == 'DOCTOR'
                            ? AppColors.softBlueContainer
                            : AppColors.softGreenContainer,
                        child: Icon(
                          entry.roleCategory == 'DOCTOR'
                              ? Icons.medical_services_rounded
                              : Icons.family_restroom_rounded,
                          color: AppColors.primaryBrandNavy,
                        ),
                      ),
                      title: Text(
                        entry.nameAr,
                        style: AppTypography.bodyEmphasizedLg,
                      ),
                      subtitle: Text(
                        entry.phone,
                        textDirection: TextDirection.ltr,
                        style: AppTypography.captionNavXs.copyWith(
                          color: AppColors.interactiveMedicalBlue,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      trailing: const Icon(
                        Icons.call_rounded,
                        color: AppColors.clinicalStableGreen,
                      ),
                      onTap: () => Navigator.of(sheetCtx).pop(entry),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Screen 06 — 3-Tier Emergency SOS Selector Hub (`قائمة مستويات الطوارئ الثلاثة` — Figma Node `2001:3711`).
class SosSelectorHubScreen extends StatelessWidget {
  const SosSelectorHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final fullName = context.select(
      (AuthSessionBloc b) => b.state.userFullName ?? '',
    );
    final firstName =
        fullName.trim().isNotEmpty ? fullName.trim().split(' ').first : '';
    CareCircleQrState? careState;
    try {
      careState = context.watch<CareCircleQrBloc>().state;
    } catch (_) {}
    final directory = careState?.directoryEntries ?? const <CareCircleDirectoryEntry>[];
    final linkedDoc = directory
        .where((e) => e.roleCategory == 'DOCTOR' && e.isConnected)
        .firstOrNull;
    final doctorChoices = directory
        .where((e) => e.roleCategory == 'DOCTOR' && e.phone.trim().isNotEmpty)
        .toList();
    final primaryDocTarget = (linkedDoc != null && linkedDoc.phone.trim().isNotEmpty)
        ? linkedDoc
        : doctorChoices.firstOrNull;

    final linkedCaregiver = directory
        .where((e) => e.roleCategory == 'CAREGIVER' && e.isConnected)
        .firstOrNull;
    final caregiverChoices = directory
        .where((e) => e.roleCategory == 'CAREGIVER' && e.phone.trim().isNotEmpty)
        .toList();
    final primaryCaregiverTarget =
        (linkedCaregiver != null && linkedCaregiver.phone.trim().isNotEmpty)
            ? linkedCaregiver
            : caregiverChoices.firstOrNull;
    final profile = sl.isRegistered<SanadOfflineFirstRepository>()
        ? sl<SanadOfflineFirstRepository>().loadCachedUserProfile()
        : null;
    final fallbackCaregiverPhone = profile?.emergencyContactPhone?.trim() ?? '';
    final resolvedCaregiverPhone =
        (primaryCaregiverTarget?.phone.trim().isNotEmpty ?? false)
            ? primaryCaregiverTarget!.phone.trim()
            : fallbackCaregiverPhone;
    final resolvedCaregiverName =
        primaryCaregiverTarget?.nameAr ?? profile?.emergencyContactName;
    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppDimensions.pageHorizontalMargin,
            20,
            AppDimensions.pageHorizontalMargin,
            28,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 68,
                  height: 68,
                  decoration: const BoxDecoration(
                    color: AppColors.softRoseContainer,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.emergency_rounded,
                    color: AppColors.emergencyCrimson,
                    size: 36,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'طوارئ سند — اختر مستوى المساعدة',
                textAlign: TextAlign.center,
                style: AppTypography.headlineScreenLg,
              ),
              const SizedBox(height: 6),
              Text(
                'نحن معك${firstName.isEmpty ? "" : " يا $firstName"}. اضغط على الخيار المناسب وسيتم إرسال موقعك وسجلك الطبي فوراً.',
                textAlign: TextAlign.center,
                style: AppTypography.bodyDefaultMd,
              ),
              const SizedBox(height: 24),

              // Level 1: Solid Crimson #DC2626 Ambulance 123
              SanadCalmEntrance(
                slideOffsetY: 8.0,
                child: Material(
                  color: AppColors.emergencyRedBright,
                  borderRadius: BorderRadius.circular(20),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () {
                      context
                          .read<EmergencySosBloc>()
                          .add(const SosLevelDispatched(1));
                      context.push(RouteNames.sosLevel1Ambulance);
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.local_hospital_rounded,
                                    color: Colors.white,
                                    size: 26,
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      'المستوى الأول — الإسعاف',
                                      style:
                                          AppTypography.titleSectionSm.copyWith(
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(
                                    AppDimensions.radiusPill,
                                  ),
                                ),
                                child: Text(
                                  '30 ث',
                                  style: AppTypography.labelBadgeSm.copyWith(
                                    color: AppColors.emergencyRedBright,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'الاتصال بالإسعاف (${SanadAppConstants.nationalAmbulanceNumber}) في حالة الطوارئ الطبية الحرجة مع مشاركة الإحداثيات.',
                            style: AppTypography.bodyDefaultMd.copyWith(
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Level 2: White Card with #C3C6D0 border — Urgent Doctor Call
              SanadCalmEntrance(
                delay: SanadMotion.staggerStep,
                slideOffsetY: 8.0,
                child: _WhiteSosTierCard(
                  title: 'المستوى الثاني — الطبيب',
                  subtitle: primaryDocTarget != null
                      ? 'اتصال مباشر بـ ${primaryDocTarget.nameAr}${primaryDocTarget.phone.isNotEmpty ? ' (${primaryDocTarget.phone})' : ''}'
                      : 'الاتصال الفوري بالطبيب المطلوب',
                  icon: Icons.medical_services_rounded,
                  iconBg: AppColors.softBlueContainer,
                  iconColor: AppColors.interactiveMedicalBlue,
                  secondaryActionLabel:
                      doctorChoices.length > 1 ? 'اختيار طبيب آخر' : null,
                  onSecondaryAction: doctorChoices.length > 1
                      ? () async {
                          final picked = await showSosContactPickerSheet(
                            context,
                            title: 'اختر الطبيب المطلوب للاتصال',
                            contacts: doctorChoices,
                          );
                          if (picked == null || !context.mounted) return;
                          context.read<EmergencySosBloc>().add(
                                SosLevelDispatched(
                                  2,
                                  targetPhoneNumber: picked.phone,
                                  targetNameAr: picked.nameAr,
                                ),
                              );
                          context.push(RouteNames.sosLevel2DoctorCall);
                        }
                      : null,
                    onTap: () async {
                      if (primaryDocTarget == null ||
                          primaryDocTarget.phone.trim().isEmpty) {
                        final goLink = await showDialog<bool>(
                          context: context,
                          builder: (dlgCtx) => AlertDialog(
                            title: const Text('لا يوجد رقم هاتف للطبيب'),
                            content: const Text(
                              'لم يتم ربط رقم هاتف للطبيب المعالج حتى الآن. يمكنك ربطه من دائرة الرعاية أو المتابعة للاتصال بالإسعاف/البدائل.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () =>
                                    Navigator.of(dlgCtx).pop(false),
                                child: const Text('إغلاق'),
                              ),
                              ElevatedButton(
                                onPressed: () =>
                                    Navigator.of(dlgCtx).pop(true),
                                child: const Text('ربط دائرة الرعاية'),
                              ),
                            ],
                          ),
                        );
                        if (goLink == true && context.mounted) {
                          context.push(RouteNames.careCircleList);
                        }
                        return;
                      }
                      if (linkedDoc == null && doctorChoices.length > 1) {
                      final picked = await showSosContactPickerSheet(
                        context,
                        title: 'اختر الطبيب المطلوب للاتصال',
                        contacts: doctorChoices,
                      );
                      if (picked == null || !context.mounted) return;
                      context.read<EmergencySosBloc>().add(
                            SosLevelDispatched(
                              2,
                              targetPhoneNumber: picked.phone,
                              targetNameAr: picked.nameAr,
                            ),
                          );
                      context.push(RouteNames.sosLevel2DoctorCall);
                      return;
                    }
                    context.read<EmergencySosBloc>().add(
                          SosLevelDispatched(
                            2,
                            targetPhoneNumber: primaryDocTarget.phone,
                            targetNameAr: primaryDocTarget.nameAr,
                          ),
                        );
                    context.push(RouteNames.sosLevel2DoctorCall);
                  },
                ),
              ),
              const SizedBox(height: 14),

              // Level 3: White Card with #C3C6D0 border — Family Caregiver Call
              SanadCalmEntrance(
                delay: SanadMotion.staggerStep * 2,
                slideOffsetY: 8.0,
                child: _WhiteSosTierCard(
                  title: 'المستوى الثالث — المرافق',
                  subtitle: resolvedCaregiverPhone.isNotEmpty
                      ? 'اتصال مباشر بـ ${resolvedCaregiverName ?? 'المرافق العائلي'} ($resolvedCaregiverPhone)'
                      : 'الاتصال بالمرافق العائلي المرتبط بدائرة رعايتك',
                  icon: Icons.family_restroom_rounded,
                  iconBg: AppColors.warmCreamSurface,
                  iconColor: AppColors.onAmberDark,
                  secondaryActionLabel: caregiverChoices.length > 1
                      ? 'اختيار فرد عائلة آخر'
                      : null,
                  onSecondaryAction: caregiverChoices.length > 1
                      ? () async {
                          final picked = await showSosContactPickerSheet(
                            context,
                            title: 'اختر فرد العائلة للاتصال',
                            contacts: caregiverChoices,
                          );
                          if (picked == null || !context.mounted) return;
                          context.read<EmergencySosBloc>().add(
                                SosLevelDispatched(
                                  3,
                                  targetPhoneNumber: picked.phone,
                                  targetNameAr: picked.nameAr,
                                ),
                              );
                          context.push(RouteNames.sosLevel3Family);
                        }
                      : null,
                  onTap: () async {
                    if (resolvedCaregiverPhone.isEmpty) {
                      final goLink = await showDialog<bool>(
                        context: context,
                        builder: (dlgCtx) => AlertDialog(
                          title: const Text('لا يوجد رقم هاتف للمرافق أو جهة الطوارئ'),
                          content: const Text(
                            'يرجى إضافة رقم هاتف جهة اتصال للطوارئ في ملفك الشخصي أو ربط مرافق في دائرة الرعاية للاتصال السريع.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () =>
                                  Navigator.of(dlgCtx).pop(false),
                              child: const Text('إغلاق'),
                            ),
                            ElevatedButton(
                              onPressed: () => Navigator.of(dlgCtx).pop(true),
                              child: const Text('إضافة جهة اتصال'),
                            ),
                          ],
                        ),
                      );
                      if (goLink == true && context.mounted) {
                        context.push(RouteNames.careCircleList);
                      }
                      return;
                    }
                    context.read<EmergencySosBloc>().add(
                          SosLevelDispatched(
                            3,
                            targetPhoneNumber: resolvedCaregiverPhone,
                            targetNameAr: resolvedCaregiverName,
                          ),
                        );
                    context.push(RouteNames.sosLevel3Family);
                  },
                ),
              ),
              const SizedBox(height: 24),

              // Cancel Pill (#F2F4F6)
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 54),
                child: OutlinedButton(
                  onPressed: () {
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      context.go(RouteNames.patientHome);
                    }
                  },
                  style: OutlinedButton.styleFrom(
                    backgroundColor: AppColors.surfaceContainerLow,
                    foregroundColor: AppColors.textPrimaryInk,
                    side: const BorderSide(color: AppColors.borderOutline),
                    shape: RoundedRectangleBorder(
                      borderRadius:
                          BorderRadius.circular(AppDimensions.radiusPill),
                    ),
                  ),
                  child: Text(
                    'إلغاء',
                    style: AppTypography.bodyEmphasizedLg,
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

class _WhiteSosTierCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final VoidCallback onTap;
  final String? secondaryActionLabel;
  final VoidCallback? onSecondaryAction;

  const _WhiteSosTierCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.onTap,
    this.secondaryActionLabel,
    this.onSecondaryAction,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.cardSurfaceWhite,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.borderOutline, width: 1.4),
            boxShadow: AppDimensions.cardAmbientShadow,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: iconColor, size: 26),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppTypography.titleSectionSm),
                    const SizedBox(height: 4),
                    Text(subtitle, style: AppTypography.bodyDefaultMd),
                    if (secondaryActionLabel != null &&
                        onSecondaryAction != null) ...[
                      const SizedBox(height: 6),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: const Size(0, 32),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: onSecondaryAction,
                        icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                        label: Text(secondaryActionLabel!),
                      ),
                    ],
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.textMutedCaption,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

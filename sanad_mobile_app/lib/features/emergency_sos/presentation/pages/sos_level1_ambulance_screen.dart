import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_dimensions.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/constants/sanad_app_constants.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../core/theme/sanad_motion.dart';
import '../../../care_circle_qr_and_chat/presentation/bloc/care_circle_qr_bloc.dart';
import '../bloc/emergency_sos_bloc.dart';

/// Screen 03 — Level 1 Emergency: Ambulance 123 Dispatch (`جارٍ الاتصال بالإسعاف...` — Figma Node `2001:3740`).
class SosLevel1AmbulanceScreen extends StatelessWidget {
  const SosLevel1AmbulanceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        context
            .read<EmergencySosBloc>()
            .add(const SosCallEnded(cancelFalseAlarm: true));
        if (context.canPop()) {
          context.pop();
        } else {
          context.go(RouteNames.patientHome);
        }
      },
      child: Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      body: SafeArea(
        child: BlocConsumer<EmergencySosBloc, EmergencySosState>(
          listenWhen: (prev, curr) =>
              prev.lastStatusMessageAr != curr.lastStatusMessageAr &&
              curr.lastStatusMessageAr != null,
          listener: (context, sosState) {
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  content: Text(sosState.lastStatusMessageAr!),
                  backgroundColor: AppColors.primaryBrandNavy,
                ),
              );
          },
          builder: (context, sosState) {
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppDimensions.pageHorizontalMargin,
                20,
                AppDimensions.pageHorizontalMargin,
                32,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Live Location Card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.cardSurfaceWhite,
                      borderRadius:
                          BorderRadius.circular(AppDimensions.radiusCard),
                      border: Border.all(color: AppColors.dividerHairline),
                      boxShadow: AppDimensions.cardAmbientShadow,
                    ),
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
                              'موقع الاستجابة المباشر',
                              style: AppTypography.bodyEmphasizedLg,
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.softBlueContainer,
                                borderRadius: BorderRadius.circular(
                                  AppDimensions.radiusPill,
                                ),
                              ),
                              child: Text(
                                '• مُشترك الآن',
                                style: AppTypography.captionNavXs.copyWith(
                                  color: AppColors.interactiveMedicalBlue,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.location_on_rounded,
                                color: AppColors.emergencyCrimson,
                                size: 22,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  sosState.confirmedAddressAr,
                                  style: AppTypography.bodyDefaultMd.copyWith(
                                    color: AppColors.textPrimaryInk,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 30),

                  // Concentric Emergency Beacon (#FFDAD6 + #BA1A1A)
                  Center(
                    child: SanadPulseRing(
                      active: true,
                      color: AppColors.emergencyRedBright,
                      size: 176,
                      maxScale: 1.24,
                      duration: SanadMotion.emergencyBeaconPulse,
                      child: Container(
                        width: 176,
                        height: 176,
                        decoration: BoxDecoration(
                          color: AppColors.softRoseContainer.withValues(
                            alpha: 0.45,
                          ),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Container(
                          width: 136,
                          height: 136,
                          decoration: const BoxDecoration(
                            color: AppColors.softRoseContainer,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: Container(
                            width: 96,
                            height: 96,
                            decoration: const BoxDecoration(
                              color: AppColors.emergencyCrimson,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.emergency_share_rounded,
                              color: Colors.white,
                              size: 46,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  Text(
                    'جارٍ الاتصال بالإسعاف (${SanadAppConstants.nationalAmbulanceNumber})...',
                    textAlign: TextAlign.center,
                    style: AppTypography.headlineScreenLg.copyWith(
                      color: AppColors.emergencyCrimson,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.softRoseContainer,
                        borderRadius:
                            BorderRadius.circular(AppDimensions.radiusPill),
                      ),
                      child: Text(
                        sosState.formattedCallDuration,
                        style: AppTypography.titlePageMd.copyWith(
                          fontFamily: AppTypography.numericFontFamily,
                          color: AppColors.emergencyRedDark,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => context.read<EmergencySosBloc>().add(
                              const SosDialDirectRequested(
                                SanadAppConstants.nationalAmbulanceNumber,
                              ),
                            ),
                        icon: const Icon(Icons.phone_in_talk_rounded, size: 18),
                        label: const Text('اتصال مباشر بـ 123'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => context
                            .read<EmergencySosBloc>()
                            .add(const SosFallbackSmsSent()),
                        icon: const Icon(Icons.sms_rounded, size: 18),
                        label: Text(
                          sosState.fallbackSmsDispatched
                              ? 'تم إرسال SMS ✓'
                              : 'إرسال SMS بالموقع',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Soft Blue Family Alert Banner (#D4E3FF)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.softBlueContainer,
                      borderRadius:
                          BorderRadius.circular(AppDimensions.radiusCard),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.shield_rounded,
                          color: AppColors.deepMedicalBlue,
                          size: 24,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Builder(
                            builder: (ctx) {
                              String? caregiverName;
                              try {
                                caregiverName = ctx
                                    .watch<CareCircleQrBloc>()
                                    .state
                                    .directoryEntries
                                    .where((e) =>
                                        e.roleCategory == 'CAREGIVER' &&
                                        e.isConnected)
                                    .firstOrNull
                                    ?.nameAr;
                              } catch (_) {}
                              return Text(
                                caregiverName != null
                                    ? 'يرجى البقاء في مكان آمن والهدوء، سيتم إرسال إشعار فوري لمرافقك العائلي ($caregiverName) أيضًا.'
                                    : 'يرجى البقاء في مكان آمن والهدوء، سيتم إرسال إشعار فوري لدائرة رعايتك أيضًا.',
                                style: AppTypography.bodyDefaultMd.copyWith(
                                  color: AppColors.primaryBrandNavy,
                                  fontWeight: FontWeight.w700,
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 28),

                  // White Pill Button with Red Text `إنهاء الاتصال`
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 56),
                    child: OutlinedButton.icon(
                      onPressed: () {
                        context
                            .read<EmergencySosBloc>()
                            .add(const SosCallEnded());
                        if (context.canPop()) {
                          context.pop();
                        } else {
                          context.go(RouteNames.patientHome);
                        }
                      },
                      style: OutlinedButton.styleFrom(
                        backgroundColor: AppColors.cardSurfaceWhite,
                        foregroundColor: AppColors.emergencyCrimson,
                        side: const BorderSide(
                          color: AppColors.emergencyCrimson,
                          width: 1.6,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius:
                              BorderRadius.circular(AppDimensions.radiusPill),
                        ),
                      ),
                      icon: const Icon(Icons.call_end_rounded),
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'إنهاء الاتصال',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 17,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () {
                      context
                          .read<EmergencySosBloc>()
                          .add(const SosCallEnded(cancelFalseAlarm: true));
                      if (context.canPop()) {
                        context.pop();
                      } else {
                        context.go(RouteNames.patientHome);
                      }
                    },
                    child: Text(
                      'إلغاء النداء (ضغط بالخطأ)',
                      style: AppTypography.labelBadgeSm.copyWith(
                        color: AppColors.textBodySecondary,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    ),
    );
  }
}

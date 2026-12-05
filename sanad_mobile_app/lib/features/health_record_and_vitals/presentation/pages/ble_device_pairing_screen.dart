import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_dimensions.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/theme/sanad_motion.dart';
import '../../../../core/widgets/sanad_widgets.dart';
import '../bloc/ble_medical_device_bloc.dart';
import '../bloc/health_vitals_bloc.dart';

/// Screen 46 — BLE Medical Device Pairing & RACP Sync (`إقران الأجهزة الطبية عبر البلوتوث` — `SANAD_15`).
class BleDevicePairingScreen extends StatelessWidget {
  const BleDevicePairingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiBlocListener(
      listeners: [
        BlocListener<BleMedicalDeviceBloc, BleMedicalDeviceState>(
          listenWhen: (prev, curr) => prev.syncEventNonce != curr.syncEventNonce,
          listener: (context, bleState) {
            context
                .read<HealthVitalsBloc>()
                .add(const HealthVitalsHydrationRequested());
          },
        ),
        BlocListener<BleMedicalDeviceBloc, BleMedicalDeviceState>(
          listenWhen: (prev, curr) =>
              prev.feedbackNonce != curr.feedbackNonce &&
              curr.syncFeedbackAr != null,
          listener: (context, bleState) {
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  content: Text(bleState.syncFeedbackAr!),
                  backgroundColor: AppColors.primaryBrandNavy,
                ),
              );
          },
        ),
      ],
      child: Scaffold(
        backgroundColor: AppColors.scaffoldBackground,
        body: SafeArea(
          child: Column(
            children: [
              const SanadSubScreenHeader(
                title: 'إقران الأجهزة الطبية (BLE)',
              ),
              Expanded(
                child: BlocBuilder<BleMedicalDeviceBloc, BleMedicalDeviceState>(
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
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    SanadPulseRing(
                                      active: state.isScanning,
                                      color: AppColors.sanadWarmGold,
                                      size: 52,
                                      maxScale: 1.34,
                                      duration: SanadMotion.radarPulse,
                                      child: Container(
                                        width: 52,
                                        height: 52,
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(
                                            alpha: 0.14,
                                          ),
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(
                                          Icons.bluetooth_searching_rounded,
                                          color: AppColors.sanadWarmGold,
                                          size: 28,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'رادار الأجهزة الطبية المعتمد',
                                            style: AppTypography.titleSectionSm
                                                .copyWith(color: Colors.white),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            'يدعم معيار IEEE-11073 SFLOAT للضغط والسكر والأكسجين تلقائياً.',
                                            style: AppTypography.captionNavXs
                                                .copyWith(
                                              color:
                                                  AppColors.softBlueContainer,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 16),
                                SanadPrimaryButton(
                                  label: state.isScanning
                                      ? 'جاري البحث عن الأجهزة...'
                                      : 'البحث عن أجهزة طبية قريبة',
                                  leadingIcon: Icons.radar_rounded,
                                  isLoading: state.isScanning,
                                  backgroundColor: AppColors.sanadWarmGold,
                                  foregroundColor: AppColors.onAmberInk,
                                  onPressed: () async {
                                    final statuses = await [
                                      Permission.bluetoothScan,
                                      Permission.bluetoothConnect,
                                      Permission.locationWhenInUse,
                                    ].request();
                                    final btDenied =
                                        (statuses[Permission.bluetoothScan]?.isDenied ?? false) ||
                                        (statuses[Permission.bluetoothScan]?.isPermanentlyDenied ?? false) ||
                                        (statuses[Permission.bluetoothConnect]?.isDenied ?? false);
                                    if (btDenied) {
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: const Text(
                                              'يرجى منح أذونات البلوتوث والموقع القريب للبحث عن الأجهزة الطبية.',
                                            ),
                                            action: SnackBarAction(
                                              label: 'الإعدادات',
                                              onPressed: openAppSettings,
                                            ),
                                          ),
                                        );
                                      }
                                      return;
                                    }
                                    if (context.mounted) {
                                      context
                                          .read<BleMedicalDeviceBloc>()
                                          .add(const BleScanStarted());
                                    }
                                  },
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(
                            height: AppDimensions.sectionVerticalSpacing,
                          ),
                          Text(
                            'الأجهزة الطبية المكتشفة (${state.devices.length})',
                            style: AppTypography.titleSectionSm,
                          ),
                          const SizedBox(height: 12),
                          if (state.devices.isEmpty)
                            SanadStatusCard(
                              rightAccentColor: AppColors.interactiveMedicalBlue,
                              child: Text(
                                state.isScanning
                                    ? 'جاري مسح الأجهزة الطبية المتوافقة (BLE GATT 0x1810 / 0x1808 / 0x1822)...'
                                    : 'لم يتم إقران أو اكتشاف أجهزة طبية بعد. شغّل جهاز الضغط أو السكر واضغط «البحث عن أجهزة طبية قريبة».',
                                style: AppTypography.bodyDefaultMd,
                              ),
                            ),
                          for (final device in state.devices) ...[
                            _BleDeviceCard(device: device),
                            const SizedBox(height: 12),
                          ],
                          const SizedBox(height: 10),
                          SanadStatusCard(
                            rightAccentColor: AppColors.interactiveMedicalBlue,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  'استرجاع القراءات غير المتصلة (RACP 0x2A52)',
                                  style: AppTypography.bodyEmphasizedLg,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'يسحب القراءات المسجلة داخل ذاكرة جهاز الضغط أو السكر أثناء ابتعاد الهاتف ثم يحدث سجلك الصحي فوراً.',
                                  style: AppTypography.bodyDefaultMd,
                                ),
                                const SizedBox(height: 14),
                                SanadPrimaryButton(
                                  label: 'سحب القراءات المخزنة وتحديث السجل',
                                  leadingIcon: Icons.sync_rounded,
                                  backgroundColor:
                                      AppColors.interactiveMedicalBlue,
                                  onPressed: () => context
                                      .read<BleMedicalDeviceBloc>()
                                      .add(
                                        const BleSimulateRacpSyncRequested(),
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ],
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
}

class _BleDeviceCard extends StatelessWidget {
  final CertifiedBleDeviceItem device;

  const _BleDeviceCard({required this.device});

  @override
  Widget build(BuildContext context) {
    return SanadStatusCard(
      rightAccentColor: device.isPaired
          ? AppColors.clinicalStableGreen
          : AppColors.borderOutline,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Text(device.modelEn, style: AppTypography.titleSectionSm),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: device.isPaired
                      ? AppColors.softGreenContainer
                      : AppColors.surfaceContainerMid,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
                ),
                child: Text(
                  device.isPaired ? 'متصل وجاهز' : 'متاح للاقتران',
                  style: AppTypography.captionNavXs.copyWith(
                    color: device.isPaired
                        ? AppColors.onGreenDark
                        : AppColors.textMutedCaption,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(device.nameAr, style: AppTypography.bodyDefaultMd),
          const SizedBox(height: 6),
          Text(
            'GATT: ${device.gattServiceUuid} • MAC: ${device.macAddress}',
            style: AppTypography.captionNavXs,
          ),
          const SizedBox(height: 12),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: OutlinedButton(
              onPressed: () => context
                  .read<BleMedicalDeviceBloc>()
                  .add(BleDevicePairToggled(device.id)),
              style: OutlinedButton.styleFrom(
                foregroundColor: device.isPaired
                    ? AppColors.emergencyCrimson
                    : AppColors.primaryBrandNavy,
                side: BorderSide(
                  color: device.isPaired
                      ? AppColors.emergencyCrimson
                      : AppColors.primaryBrandNavy,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(device.isPaired ? 'إلغاء الاقتران' : 'إقران الآن'),
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_dimensions.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../core/services/location_gps_service.dart';
import '../../../../core/widgets/sanad_widgets.dart';
import '../bloc/caregiver_portal_bloc.dart';

/// Screen 44 — Caregiver Live SOS Tracking Map (`خريطة تتبع الطوارئ الحية للمرافق` — `SANAD_15`).
class CaregiverSosLiveMapScreen extends StatefulWidget {
  final String incidentId;

  const CaregiverSosLiveMapScreen({
    super.key,
    this.incidentId = '',
  });

  @override
  State<CaregiverSosLiveMapScreen> createState() =>
      _CaregiverSosLiveMapScreenState();
}

class _CaregiverSosLiveMapScreenState extends State<CaregiverSosLiveMapScreen> {
  final MapController _mapController = MapController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.incidentId.isEmpty) {
        return;
      }
      context
          .read<CaregiverPortalBloc>()
          .add(CaregiverSosIncidentLoaded(widget.incidentId));
    });
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      body: SafeArea(
        child: BlocConsumer<CaregiverPortalBloc, CaregiverPortalState>(
          listenWhen: (p, c) =>
              p.activeSosLatitude != c.activeSosLatitude ||
              p.activeSosLongitude != c.activeSosLongitude ||
              p.activeSosResolved != c.activeSosResolved ||
              (p.feedbackNonce != c.feedbackNonce && c.feedbackAr != null),
          listener: (context, state) {
            final lat = state.activeSosLatitude;
            final lng = state.activeSosLongitude;
            if (lat != null && lng != null) {
              try {
                _mapController.move(LatLng(lat, lng), 15);
              } catch (_) {}
            }
            if (state.feedbackAr != null) {
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  SnackBar(
                    content: Text(state.feedbackAr!),
                    backgroundColor: state.activeSosResolved
                        ? AppColors.clinicalStableGreen
                        : AppColors.primaryBrandNavy,
                  ),
                );
            }
            if (state.activeSosResolved) {
              if (context.canPop()) {
                context.pop();
              } else {
                context.go(RouteNames.caregiverHome);
              }
            }
          },
          builder: (context, state) {
            final senior = state.activeSenior;
            final patientName = senior?.nameAr ?? 'المريض المرتبط';
            final patientPhone = senior?.phone ?? '';
            final lat = state.activeSosLatitude;
            final lng = state.activeSosLongitude;
            final hasCoords = lat != null && lng != null;
            final addressAr =
                (state.activeSosAddressAr?.trim().isNotEmpty ?? false)
                    ? state.activeSosAddressAr!.trim()
                    : (hasCoords
                        ? 'الإحداثيات الحية: ${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}'
                        : 'بانتظار استقبال إحداثيات GPS الحية من جهاز المريض');

            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppDimensions.pageHorizontalMargin,
                14,
                AppDimensions.pageHorizontalMargin,
                32,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Crimson Emergency Header
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.emergencyCrimson,
                      borderRadius:
                          BorderRadius.circular(AppDimensions.radiusCard),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.crisis_alert_rounded,
                          color: Colors.white,
                          size: 28,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'استغاثة طوارئ نشطة من: $patientName (متابعة حية مع إسعاف ١٢٣)',
                            style: AppTypography.bodyEmphasizedLg.copyWith(
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Live OpenStreetMap GPS Map
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppDimensions.radiusHero),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 220),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE8F1FA),
                        borderRadius:
                            BorderRadius.circular(AppDimensions.radiusHero),
                        border: Border.all(
                          color: AppColors.interactiveMedicalBlue,
                          width: 1.5,
                        ),
                      ),
                      child: hasCoords
                          ? SizedBox(
                              height: 260,
                              child: Stack(
                                children: [
                                  FlutterMap(
                                    mapController: _mapController,
                                    options: MapOptions(
                                      initialCenter: LatLng(lat, lng),
                                      initialZoom: 15,
                                    ),
                                  children: [
                                    TileLayer(
                                      urlTemplate:
                                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                      userAgentPackageName:
                                          'eg.gov.sanad.healthcare',
                                    ),
                                    MarkerLayer(
                                      markers: [
                                        Marker(
                                          point: LatLng(lat, lng),
                                          width: 52,
                                          height: 52,
                                          child: Container(
                                            decoration: BoxDecoration(
                                              color:
                                                  AppColors.softRoseContainer,
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color:
                                                    AppColors.emergencyCrimson,
                                                width: 2.5,
                                              ),
                                            ),
                                            child: const Icon(
                                              Icons.person_pin_circle_rounded,
                                              color: AppColors.emergencyCrimson,
                                              size: 34,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                Positioned(
                                  left: 12,
                                  right: 12,
                                  bottom: 12,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.94),
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Text(
                                      addressAr,
                                      textAlign: TextAlign.center,
                                      style:
                                          AppTypography.captionNavXs.copyWith(
                                        color: AppColors.primaryBrandNavy,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ),
                                ],
                              ),
                            )
                          : Padding(
                              padding: const EdgeInsets.all(20),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Container(
                                    width: 68,
                                    height: 68,
                                    decoration: BoxDecoration(
                                      color: AppColors.softRoseContainer,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: AppColors.emergencyCrimson,
                                        width: 2.5,
                                      ),
                                    ),
                                    child: const Icon(
                                      Icons.my_location_rounded,
                                      color: AppColors.emergencyCrimson,
                                      size: 36,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    addressAr,
                                    textAlign: TextAlign.center,
                                    style: AppTypography.titleSectionSm,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'بمجرد إرسال إحداثيات GPS عبر قناة sos:location_update ستظهر الخريطة الحية هنا فوراً.',
                                    textAlign: TextAlign.center,
                                    style: AppTypography.captionNavXs,
                                  ),
                                ],
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // 3 Full-Width Action Buttons
                  SanadPrimaryButton(
                    label: 'رد / اتصال صوتي فوري بالمريض (LiveKit / GSM)',
                    leadingIcon: Icons.phone_in_talk_rounded,
                    backgroundColor: AppColors.clinicalStableGreen,
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      if (patientPhone.isEmpty) {
                        messenger.showSnackBar(
                          const SnackBar(
                            content: Text('رقم هاتف المريض غير مسجل حالياً.'),
                          ),
                        );
                        return;
                      }
                      var dialed = false;
                      if (sl.isRegistered<
                          LocationGpsAndEmergencyFallbackService>()) {
                        dialed = await sl<LocationGpsAndEmergencyFallbackService>()
                            .dialPhoneNumber(patientPhone);
                      }
                      messenger.showSnackBar(
                        SnackBar(
                          content: Text(
                            dialed
                                ? 'جاري الاتصال بـ $patientName ($patientPhone)...'
                                : 'تعذر فتح تطبيق الاتصال لـ $patientPhone.',
                          ),
                          backgroundColor: dialed
                              ? AppColors.clinicalStableGreen
                              : AppColors.emergencyCrimson,
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  SanadPrimaryButton(
                    label: 'فتح الاتجاهات في خرائط جوجل للوصول إليه فوراً',
                    leadingIcon: Icons.map_rounded,
                    backgroundColor: AppColors.interactiveMedicalBlue,
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      if (!hasCoords) {
                        messenger.showSnackBar(
                          const SnackBar(
                            content: Text(
                              'لم تصل إحداثيات GPS الدقيقة لهذا البلاغ بعد.',
                            ),
                          ),
                        );
                        return;
                      }
                      var opened = false;
                      if (sl.isRegistered<
                          LocationGpsAndEmergencyFallbackService>()) {
                        opened = await sl<LocationGpsAndEmergencyFallbackService>()
                            .openGoogleMapsCoordinates(lat, lng);
                      }
                      messenger.showSnackBar(
                        SnackBar(
                          content: Text(
                            opened
                                ? 'جاري توجيه الملاحة إلى (${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)})...'
                                : 'تعذر فتح تطبيق الخرائط على هذا الجهاز.',
                          ),
                          backgroundColor: opened
                              ? AppColors.primaryBrandNavy
                              : AppColors.emergencyCrimson,
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  SanadPrimaryButton(
                    label: state.activeSosResolved
                        ? 'تم تأكيد الوصول وإنهاء الطوارئ ✓'
                        : 'تأكيد الوصول وإنهاء حالة الطوارئ',
                    leadingIcon: Icons.check_circle_outline_rounded,
                    onPressed: state.activeSosResolved
                        ? null
                        : () {
                            context.read<CaregiverPortalBloc>().add(
                                  CaregiverSosIncidentResolved(
                                    incidentId: widget.incidentId.isNotEmpty
                                        ? widget.incidentId
                                        : null,
                                  ),
                                );
                          },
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

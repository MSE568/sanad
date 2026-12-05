import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_dimensions.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/widgets/sanad_widgets.dart';
import '../bloc/care_circle_qr_bloc.dart';

/// Screen 30 — Smart QR Code Scanner (`مسح رمز QR` — Figma Node `2001:7427`).
class SmartQrScannerScreen extends StatefulWidget {
  const SmartQrScannerScreen({super.key});

  @override
  State<SmartQrScannerScreen> createState() => _SmartQrScannerScreenState();
}

class _SmartQrScannerScreenState extends State<SmartQrScannerScreen> {
  final MobileScannerController _scannerController = MobileScannerController(
    autoStart: true,
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  final _manualCodeController = TextEditingController();
  final _kinshipController = TextEditingController();
  bool _flashOn = false;
  bool _handledScan = false;
  String? _lastScannedRaw;

  @override
  void dispose() {
    _scannerController.dispose();
    _manualCodeController.dispose();
    _kinshipController.dispose();
    super.dispose();
  }

  void _handleQrPayload(String rawValue) {
    final trimmed = rawValue.trim();
    if (trimmed.isEmpty || _handledScan) return;
    setState(() {
      _handledScan = true;
      _lastScannedRaw = trimmed;
    });

    String? token;
    String? publicCode;
    final upper = trimmed.toUpperCase();
    final uri = Uri.tryParse(trimmed);
    if (upper.startsWith('SANAD-LOCAL-QR-')) {
      token = trimmed;
    } else if (uri != null && uri.scheme == 'sanad') {
      token = uri.queryParameters['token'] ?? uri.queryParameters['sig'];
      final queryCode = uri.queryParameters['code']?.trim();
      if (queryCode != null && queryCode.isNotEmpty) {
        publicCode = queryCode.toUpperCase();
      } else if (uri.pathSegments.isNotEmpty) {
        final lastSeg = uri.pathSegments.last.trim();
        if (lastSeg.isNotEmpty && lastSeg.toLowerCase() != 'join') {
          publicCode = lastSeg.toUpperCase();
        }
      }
      if ((token == null || token.isEmpty) && trimmed.contains('.')) {
        token = trimmed;
      }
    } else if (trimmed.split('.').length == 3) {
      token = trimmed;
    } else {
      publicCode = upper;
    }

    context.read<CareCircleQrBloc>().add(
          CareQrScannedOrCodeJoined(
            qrToken: token,
            publicSanadCode: publicCode,
            kinshipAr: _kinshipController.text.trim().isNotEmpty
                ? _kinshipController.text.trim()
                : null,
          ),
        );
  }

  void _submitManualCode() {
    final raw = _manualCodeController.text.trim();
    if (raw.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('يرجى إدخال معرّف سند أو لصق رمز التوقيع أولاً.'),
        ),
      );
      return;
    }
    _handledScan = false;
    _handleQrPayload(raw);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      body: SafeArea(
        child: Column(
          children: [
            const SanadSubScreenHeader(title: 'مسح رمز QR'),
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
                  if (state.feedbackAr!.contains('تم الربط') && context.canPop()) {
                    context.pop();
                  }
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
                        // Dark Navy Live Camera Viewport (#00254E)
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            gradient: AppColors.heroNavyGradient,
                            borderRadius: BorderRadius.circular(
                              AppDimensions.radiusHero,
                            ),
                            boxShadow: AppDimensions.heroElevatedShadow,
                          ),
                          child: Column(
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
                                      color:
                                          Colors.white.withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(
                                        AppDimensions.radiusPill,
                                      ),
                                    ),
                                    child: Text(
                                      state.isLoading
                                          ? '• جاري التحقق من التوقيع الرقمي...'
                                          : '• وجّه الكاميرا لرمز QR',
                                      style:
                                          AppTypography.captionNavXs.copyWith(
                                        color: AppColors.clinicalMintAccent,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  InkWell(
                                    borderRadius: BorderRadius.circular(20),
                                    onTap: () async {
                                      try {
                                        await _scannerController.toggleTorch();
                                        if (mounted) {
                                          setState(() => _flashOn = !_flashOn);
                                        }
                                      } catch (_) {}
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: _flashOn
                                            ? AppColors.sanadWarmGold
                                            : Colors.white.withValues(
                                                alpha: 0.14,
                                              ),
                                        borderRadius: BorderRadius.circular(
                                          AppDimensions.radiusPill,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.flashlight_on_rounded,
                                            size: 14,
                                            color: _flashOn
                                                ? AppColors.onAmberInk
                                                : Colors.white,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            _flashOn
                                                ? 'إيقاف الكشاف'
                                                : 'تشغيل الكشاف',
                                            style: AppTypography.captionNavXs
                                                .copyWith(
                                              color: _flashOn
                                                  ? AppColors.onAmberInk
                                                  : Colors.white,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(20),
                                child: Container(
                                  width: 240,
                                  height: 240,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: AppColors.sanadWarmGold,
                                      width: 3,
                                    ),
                                  ),
                                  child: MobileScanner(
                                    controller: _scannerController,
                                    onDetect: (capture) {
                                      for (final barcode in capture.barcodes) {
                                        final val = barcode.rawValue;
                                        if (val != null && val.isNotEmpty) {
                                          _handleQrPayload(val);
                                          break;
                                        }
                                      }
                                    },
                                    errorBuilder: (context, error) => Center(
                                      child: Padding(
                                        padding: const EdgeInsets.all(16),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(
                                              Icons.qr_code_2_rounded,
                                              color: Colors.white,
                                              size: 56,
                                            ),
                                            const SizedBox(height: 8),
                                            Text(
                                              'الكاميرا غير متاحة أو تحتاج لإذن — يمكنك إدخال معرّف سند يدوياً بالأسفل.',
                                              textAlign: TextAlign.center,
                                              style: AppTypography.captionNavXs
                                                  .copyWith(
                                                color: Colors.white,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              if (_lastScannedRaw != null) ...[
                                const SizedBox(height: 10),
                                TextButton.icon(
                                  onPressed: () => setState(() {
                                    _handledScan = false;
                                    _lastScannedRaw = null;
                                  }),
                                  icon: const Icon(
                                    Icons.refresh_rounded,
                                    color: AppColors.sanadWarmGold,
                                  ),
                                  label: Text(
                                    'إعادة المسح',
                                    style: AppTypography.captionNavXs.copyWith(
                                      color: AppColors.sanadWarmGold,
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 10),
                              Text(
                                'تحقق رقمي فوري بتوقيع RS256 صلاحية ٥ دقائق',
                                textAlign: TextAlign.center,
                                style: AppTypography.captionNavXs.copyWith(
                                  color: AppColors.softBlueContainer,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),

                        // Manual Code Join Card
                        SanadStatusCard(
                          rightAccentColor: AppColors.sanadWarmGold,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                'الربط اليدوي بمعرّف سند (بدون كاميرا)',
                                style: AppTypography.titleSectionSm,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'أدخل رمز الطبيب أو المريض الظاهر في ملفه (مثال: DOC-XXXXX أو SND-XXXXX).',
                                style: AppTypography.captionNavXs,
                              ),
                              const SizedBox(height: 12),
                              TextField(
                                controller: _manualCodeController,
                                textInputAction: TextInputAction.next,
                                decoration: const InputDecoration(
                                  labelText: 'معرّف سند أو رمز QR',
                                  hintText: 'SND-XXXXX / DOC-XXXXX',
                                  prefixIcon: Icon(Icons.tag_rounded),
                                ),
                              ),
                              const SizedBox(height: 10),
                              TextField(
                                controller: _kinshipController,
                                decoration: const InputDecoration(
                                  labelText: 'صلة القرابة / الصفة (اختياري)',
                                  hintText: 'الابن / الطبيب المعالج / الابنة',
                                  prefixIcon:
                                      Icon(Icons.family_restroom_rounded),
                                ),
                              ),
                              const SizedBox(height: 14),
                              SanadPrimaryButton(
                                label: state.isLoading
                                    ? 'جاري الربط والتحقق...'
                                    : 'ربط الحساب فوراً',
                                isLoading: state.isLoading,
                                leadingIcon: Icons.verified_user_rounded,
                                onPressed:
                                    state.isLoading ? null : _submitManualCode,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.cardSurfaceWhite,
                            borderRadius: BorderRadius.circular(
                              AppDimensions.radiusCard,
                            ),
                            border: Border.all(
                              color: AppColors.dividerHairline,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'تواجه صعوبة في القراءة؟',
                                style: AppTypography.bodyEmphasizedLg,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '• امسح عدسة الكاميرا برفق وأمسك الهاتف على بُعد ١٥–٢٠ سم.\n• تأكد من تفعيل إعدادات إذن الكاميرا بالهاتف أو استخدم الربط اليدوي أعلاه.',
                                style: AppTypography.captionNavXs.copyWith(
                                  height: 1.55,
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
    );
  }
}

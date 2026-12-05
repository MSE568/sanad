import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/repositories/sanad_offline_first_repository.dart';
import '../../../../core/services/location_gps_service.dart';
import '../../../../core/widgets/sanad_widgets.dart';
import '../bloc/auth_session_bloc.dart';

/// Screen 42 (Complementary Mobile Screen — `SANAD_15` `/doctor/pending-audit`):
/// Doctor Pending Syndicate Audit & Re-Upload Credential Screen.
/// SECURITY: Never exposes a client-side admin approval bypass button!
class DoctorPendingAuditScreen extends StatefulWidget {
  final VoidCallback onReturnToLogin;

  const DoctorPendingAuditScreen({
    super.key,
    required this.onReturnToLogin,
  });

  @override
  State<DoctorPendingAuditScreen> createState() =>
      _DoctorPendingAuditScreenState();
}

class _DoctorPendingAuditScreenState extends State<DoctorPendingAuditScreen> {
  String _lastCheckedLabel = 'قيد مراجعة اعتماد نقابة الأطباء والمؤهل العلمي';
  int _uploadRevision = 1;
  bool _isBusy = false;

  Future<void> _reuploadDocument() async {
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'],
      );
      if (result == null || result.files.isEmpty) return;
      final picked = result.files.first;
      if (picked.size > 10 * 1024 * 1024) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('حجم الملف يتجاوز 10 ميجابايت؛ يرجى اختيار ملف أصغر.'),
          ),
        );
        return;
      }
      final path = picked.path;
      if (path == null || path.isEmpty) return;

      setState(() => _isBusy = true);
      if (sl.isRegistered<SanadOfflineFirstRepository>()) {
        await sl<SanadOfflineFirstRepository>().uploadDoctorVerificationDocument(
          file: File(path),
        );
      }
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _uploadRevision += 1;
        _lastCheckedLabel =
            'تم حفظ الوثيقة المحدثة (${picked.name}) للتحقق بنجاح.';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم تحديث وثيقة النقابة بنجاح.'),
        ),
      );
    } catch (_) {
      if (mounted) {
        setState(() => _isBusy = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تعذر حفظ الوثيقة الآن؛ تأكد من أذونات الملفات.'),
          ),
        );
      }
    }
  }

  Future<void> _refreshAuditStatus() async {
    setState(() => _isBusy = true);
    try {
      if (sl.isRegistered<SanadOfflineFirstRepository>()) {
        final repo = sl<SanadOfflineFirstRepository>();
        if (SanadServiceLocator.kLocalStandaloneMode) {
          final authState = context.read<AuthSessionBloc>().state;
          final approved = await repo.verifyStandaloneDoctorAudit(
            userId: authState.userId,
          );
          if (!mounted) return;
          if (approved) {
            context
                .read<AuthSessionBloc>()
                .add(const AuthSessionRestoreRequested());
            setState(() {
              _isBusy = false;
              _lastCheckedLabel =
                  'تم التحقق من وثيقة المزاولة بنجاح! جاري نقلك لبوابة الطبيب...';
            });
            return;
          }
        } else if (SanadServiceLocator.currentJwtAccessToken != null) {
          final profile = await repo.fetchMyProfile();
          if (!mounted) return;
          if (profile != null && profile.verificationStatus == 'APPROVED') {
            context
                .read<AuthSessionBloc>()
                .add(const AuthSessionRestoreRequested());
            setState(() {
              _isBusy = false;
              _lastCheckedLabel =
                  'تم اعتماد حسابك من نقابة الأطباء! جاري نقلك لبوابة الطبيب...';
            });
            return;
          }
        }
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _isBusy = false;
      _lastCheckedLabel =
          'الطلب لا يزال قيد التحقق؛ تأكد من إرفاق صورة أو ملف الشهادة والترخيص.';
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'الحالة الحالية: قيد المراجعة. يرجى التأكد من إرفاق وثيقة مزاولة المهنة.',
        ),
      ),
    );
  }

  void _exitToLogin() {
    context.read<AuthSessionBloc>().add(const AuthLogoutRequested());
    widget.onReturnToLogin();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SanadSubScreenHeader(
                title: 'حالة اعتماد الطبيب',
                onBack: _exitToLogin,
              ),
              const SizedBox(height: 18),
              SanadStatusCard(
                rightAccentColor: AppColors.sanadWarmGold,
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Container(
                      width: 74,
                      height: 74,
                      decoration: const BoxDecoration(
                        color: AppColors.softAmberBadge,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.hourglass_top_rounded,
                        size: 36,
                        color: AppColors.onAmberDeep,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.softAmberBadge,
                        borderRadius: BorderRadius.circular(9999),
                      ),
                      child: Text(
                        'قيد مراجعة اعتماد نقابة الأطباء',
                        style: AppTypography.captionNavXs.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.onAmberDeep,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'طلبك قيد التحقق الطبي والأمني',
                      textAlign: TextAlign.center,
                      style: AppTypography.headlineScreenLg.copyWith(
                        fontSize: 23,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'يتم مطابقة صورة شهادة المؤهل العلمي وبيانات القيد المهني قبل تفعيل حسابك الطبي داخل التطبيق.',
                      textAlign: TextAlign.center,
                      style: AppTypography.bodyDefaultMd,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '$_lastCheckedLabel • نسخة الوثيقة #$_uploadRevision',
                      textAlign: TextAlign.center,
                      style: AppTypography.captionNavXs.copyWith(
                        color: AppColors.interactiveMedicalBlue,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              OutlinedButton.icon(
                onPressed: _isBusy ? null : _reuploadDocument,
                icon: const Icon(Icons.upload_file_rounded),
                label: const Text('إعادة رفع وثيقة أوضح (PDF / صورة)'),
              ),
              const SizedBox(height: 12),
              SanadPrimaryButton(
                label: 'التحقق ومتابعة فتح بوابة الطبيب',
                leadingIcon: Icons.refresh_rounded,
                isLoading: _isBusy,
                onPressed: _refreshAuditStatus,
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () {
                  if (sl.isRegistered<LocationGpsAndEmergencyFallbackService>()) {
                    sl<LocationGpsAndEmergencyFallbackService>()
                        .dialElderlySupport19800();
                  }
                },
                icon: const Icon(Icons.support_agent_rounded),
                label: const Text('التواصل مع دعم الأطباء (19800)'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: _exitToLogin,
                child: const Text('العودة لتسجيل الدخول'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

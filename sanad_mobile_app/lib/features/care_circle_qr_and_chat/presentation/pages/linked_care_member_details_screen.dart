import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_dimensions.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../core/services/location_gps_service.dart';
import '../../../../core/widgets/sanad_widgets.dart';
import '../bloc/care_circle_qr_bloc.dart';
import '../bloc/healthcare_chat_bloc.dart';

/// Screen 25 — Linked Care Person Details & ABAC Permissions (`تفاصيل الشخص المرتبط` — Figma Node `2001:4895`).
class LinkedCareMemberDetailsScreen extends StatefulWidget {
  final String memberId;

  const LinkedCareMemberDetailsScreen({
    super.key,
    this.memberId = '',
  });

  @override
  State<LinkedCareMemberDetailsScreen> createState() =>
      _LinkedCareMemberDetailsScreenState();
}

class _LinkedCareMemberDetailsScreenState
    extends State<LinkedCareMemberDetailsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.memberId.isEmpty) return;
      final qrBloc = context.read<CareCircleQrBloc>();
      final matched = qrBloc.state.directoryEntries
          .where((e) => e.id == widget.memberId)
          .firstOrNull;
      if (matched != null) {
        final roleView =
            matched.roleCategory == 'CAREGIVER' ? 'CAREGIVER' : 'DOCTOR';
        qrBloc.add(LinkedMemberRoleSwitched(roleView));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      body: SafeArea(
        child: Column(
          children: [
            const SanadSubScreenHeader(title: 'تفاصيل الشخص المرتبط'),
            Expanded(
              child: BlocConsumer<CareCircleQrBloc, CareCircleQrState>(
                listenWhen: (prev, curr) =>
                    prev.feedbackNonce != curr.feedbackNonce &&
                    curr.feedbackAr != null,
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
                  final explicitEntry = widget.memberId.isNotEmpty
                      ? state.directoryEntries
                          .where((e) => e.id == widget.memberId)
                          .firstOrNull
                      : null;
                  final isDocView = state.activeLinkedRoleView == 'DOCTOR';
                  final entry = explicitEntry ??
                      state.directoryEntries
                          .where((e) =>
                              e.roleCategory == state.activeLinkedRoleView &&
                              e.isConnected)
                          .firstOrNull ??
                      state.directoryEntries
                          .where(
                              (e) => e.roleCategory == state.activeLinkedRoleView)
                          .firstOrNull;

                  if (entry == null) {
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
                          IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(
                                  child: _RoleTabButton(
                                    label: 'الطبيب المعالج',
                                    selected: isDocView,
                                    onTap: () => context
                                        .read<CareCircleQrBloc>()
                                        .add(
                                          const LinkedMemberRoleSwitched(
                                            'DOCTOR',
                                          ),
                                        ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _RoleTabButton(
                                    label: 'المرافق العائلي',
                                    selected: !isDocView,
                                    onTap: () => context
                                        .read<CareCircleQrBloc>()
                                        .add(
                                          const LinkedMemberRoleSwitched(
                                            'CAREGIVER',
                                          ),
                                        ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          SanadStatusCard(
                            rightAccentColor: AppColors.sanadWarmGold,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  isDocView
                                      ? 'لا يوجد طبيب مرتبط في هذه الفئة بعد'
                                      : 'لا يوجد مرافق عائلي مرتبط في هذه الفئة بعد',
                                  style: AppTypography.titleSectionSm,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'يمكنك الربط الفوري عبر مسح رمز QR الخاص بالطبيب أو المرافق أو عبر دليل الرعاية.',
                                  style: AppTypography.bodyDefaultMd,
                                ),
                                const SizedBox(height: 14),
                                SanadPrimaryButton(
                                  label: 'إضافة عضو من الدليل أو QR',
                                  leadingIcon: Icons.qr_code_scanner_rounded,
                                  onPressed: () => context
                                      .push(RouteNames.careCircleList),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  }

                  final activeMemberId = entry.id;
                  final targetLinkId = entry.linkId ?? activeMemberId;
                  final targetUserId = (entry.userId?.isNotEmpty ?? false)
                      ? entry.userId!
                      : activeMemberId;
                  final isDoc = entry.roleCategory == 'DOCTOR';
                  final perms = state.permissionsFor(activeMemberId);
                  final displayName = entry.nameAr;
                  final codeLabel = entry.publicCode.isNotEmpty
                      ? entry.publicCode
                      : activeMemberId;
                  final phone =
                      entry.phone.isNotEmpty ? entry.phone : 'غير مسجل';
                  final chatRoomId = entry.chatRoomId;
                  final isConnected = entry.isConnected;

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
                        // Segmented Role Switcher
                        IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: _RoleTabButton(
                                  label: 'الطبيب المعالج',
                                  selected: isDoc,
                                  onTap: () => context
                                      .read<CareCircleQrBloc>()
                                      .add(
                                        const LinkedMemberRoleSwitched(
                                          'DOCTOR',
                                        ),
                                      ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _RoleTabButton(
                                  label: 'المرافق العائلي',
                                  selected: !isDoc,
                                  onTap: () => context
                                      .read<CareCircleQrBloc>()
                                      .add(
                                        const LinkedMemberRoleSwitched(
                                          'CAREGIVER',
                                        ),
                                      ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Profile Card
                        SanadStatusCard(
                          rightAccentColor: isConnected
                              ? AppColors.interactiveMedicalBlue
                              : AppColors.emergencyCrimson,
                          child: Column(
                            children: [
                              Container(
                                width: 76,
                                height: 76,
                                decoration: const BoxDecoration(
                                  color: AppColors.softBlueContainer,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  isDoc
                                      ? Icons.medical_services_rounded
                                      : Icons.family_restroom_rounded,
                                  color: AppColors.primaryBrandNavy,
                                  size: 38,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                displayName,
                                textAlign: TextAlign.center,
                                style: AppTypography.titlePageMd,
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                alignment: WrapAlignment.center,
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
                                      borderRadius: BorderRadius.circular(
                                        AppDimensions.radiusPill,
                                      ),
                                    ),
                                    child: Text(
                                      isDoc ? 'طبيب معتمد' : 'مرافق أساسي',
                                      style:
                                          AppTypography.captionNavXs.copyWith(
                                        color: AppColors.deepMedicalBlue,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    'معرّف: $codeLabel',
                                    style: AppTypography.captionNavXs,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                isConnected
                                    ? '• مرتبط بحسابك ونشط الآن'
                                    : '• تم إلغاء الربط (لا يملك صلاحية وصول)',
                                style: AppTypography.captionNavXs.copyWith(
                                  color: isConnected
                                      ? AppColors.onGreenDark
                                      : AppColors.emergencyCrimson,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 14),
                              Row(
                                children: [
                                  Expanded(
                                    child: ElevatedButton.icon(
                                      onPressed: () async {
                                        final messenger =
                                            ScaffoldMessenger.of(context);
                                        if (entry.phone.isNotEmpty &&
                                            sl.isRegistered<
                                                LocationGpsAndEmergencyFallbackService>()) {
                                          final dialed = await sl<
                                                  LocationGpsAndEmergencyFallbackService>()
                                              .dialPhoneNumber(entry.phone);
                                          if (!dialed) {
                                            messenger.showSnackBar(
                                              const SnackBar(
                                                content: Text(
                                                  'تعذر فتح تطبيق الاتصال على هذا الجهاز.',
                                                ),
                                                backgroundColor:
                                                    AppColors.emergencyCrimson,
                                              ),
                                            );
                                          }
                                          return;
                                        }
                                        messenger.showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'رقم الهاتف غير مسجل لهذا الحساب.',
                                            ),
                                          ),
                                        );
                                      },
                                      icon: const Icon(
                                        Icons.call_rounded,
                                        size: 18,
                                      ),
                                      label: const FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text('اتصال مباشر'),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: () async {
                                        if (chatRoomId.isNotEmpty) {
                                          context.push('/chat/rooms/$chatRoomId');
                                          return;
                                        }
                                        try {
                                          final chatBloc = context
                                              .read<HealthcareChatBloc>();
                                          bool matchesParticipant(
                                                  ChatRoomSummary r) =>
                                              r.participantId == targetUserId ||
                                              r.participantId == activeMemberId;
                                          final existing = chatBloc.state.rooms
                                              .where(matchesParticipant)
                                              .firstOrNull;
                                          if (existing != null) {
                                            context.push(
                                                '/chat/rooms/${existing.roomId}');
                                            return;
                                          }
                                          final prevNonce =
                                              chatBloc.state.feedbackNonce;
                                          chatBloc.add(
                                            ChatDirectRoomWithUserRequested(
                                              participantUserId: targetUserId,
                                              participantRole:
                                                  entry.roleCategory,
                                            ),
                                          );
                                          final nextState = await chatBloc
                                              .stream
                                              .firstWhere(
                                                (s) =>
                                                    s.rooms.any(
                                                        matchesParticipant) ||
                                                    s.feedbackNonce !=
                                                        prevNonce,
                                              )
                                              .timeout(
                                                const Duration(seconds: 5),
                                                onTimeout: () => chatBloc.state,
                                              );
                                          if (!context.mounted) return;
                                          final created = nextState.rooms
                                              .where(matchesParticipant)
                                              .firstOrNull;
                                          if (created != null) {
                                            context.push(
                                              '/chat/rooms/${created.roomId}',
                                            );
                                            return;
                                          }
                                        } catch (_) {}
                                        if (context.mounted) {
                                          context.push(RouteNames.chatRooms);
                                        }
                                      },
                                      icon: const Icon(
                                        Icons.chat_rounded,
                                        size: 18,
                                      ),
                                      label: const FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text('إرسال رسالة'),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),

                        // Contact & Per-Member ABAC Permissions
                        Container(
                          padding: const EdgeInsets.all(16),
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
                                'معلومات الاتصال والصفة',
                                style: AppTypography.titleSectionSm,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'الهاتف: $phone',
                                style: AppTypography.bodyDefaultMd,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                entry.subtitleAr,
                                style: AppTypography.captionNavXs,
                              ),
                              const Divider(height: 24),
                              Text(
                                'صلاحيات الوصول الممنوحة (ABAC)',
                                style: AppTypography.bodyEmphasizedLg,
                              ),
                              const SizedBox(height: 8),
                              _AbacSwitchRow(
                                label: 'استلام إشعارات مواعيد الأدوية',
                                value: perms.allowMedAlerts,
                                onChanged: (_) => context
                                    .read<CareCircleQrBloc>()
                                    .add(
                                      LinkedMemberPermissionToggled(
                                        'MED_ALERTS',
                                        memberId: targetLinkId,
                                      ),
                                    ),
                              ),
                              _AbacSwitchRow(
                                label: 'متابعة قياسات ضغط الدم والسكر اليومية',
                                value: perms.allowVitalsView,
                                onChanged: (_) => context
                                    .read<CareCircleQrBloc>()
                                    .add(
                                      LinkedMemberPermissionToggled(
                                        'VITALS_VIEW',
                                        memberId: targetLinkId,
                                      ),
                                    ),
                              ),
                              _AbacSwitchRow(
                                label: 'تلقي تنبيهات استغاثة الطوارئ SOS فوراً',
                                value: perms.allowSosAlerts,
                                onChanged: (_) => context
                                    .read<CareCircleQrBloc>()
                                    .add(
                                      LinkedMemberPermissionToggled(
                                        'SOS_ALERTS',
                                        memberId: targetLinkId,
                                      ),
                                    ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        SanadPrimaryButton(
                          label: isConnected
                              ? 'إلغاء ربط الحساب'
                              : 'إعادة إرسال طلب الربط',
                          leadingIcon: isConnected
                              ? Icons.link_off_rounded
                              : Icons.link_rounded,
                          backgroundColor: isConnected
                              ? AppColors.softRoseContainer
                              : AppColors.primaryBrandNavy,
                          foregroundColor: isConnected
                              ? AppColors.emergencyRedDark
                              : Colors.white,
                          onPressed: () {
                            if (isConnected) {
                              _confirmRevokeMember(
                                context,
                                targetLinkId,
                                displayName,
                              );
                            } else {
                              context
                                  .read<CareCircleQrBloc>()
                                  .add(CareConnectionRequested(activeMemberId));
                            }
                          },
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

  void _confirmRevokeMember(
    BuildContext context,
    String memberId,
    String displayName,
  ) {
    showDialog<void>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        title: Text(
          'تأكيد إلغاء ربط الحساب',
          style: AppTypography.titleSectionSm,
        ),
        content: Text(
          'هل أنت متأكد من إلغاء ربط ($displayName)؟ سيتم إيقاف وصوله لملفك الصحي وإشعاراتك فوراً.',
          style: AppTypography.bodyDefaultMd,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dlgCtx).pop(),
            child: const Text('تراجع'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.emergencyCrimson,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              context
                  .read<CareCircleQrBloc>()
                  .add(LinkedMemberRevoked(memberId));
              Navigator.of(dlgCtx).pop();
            },
            child: const Text('تأكيد إلغاء الربط'),
          ),
        ],
      ),
    );
  }
}

class _RoleTabButton extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _RoleTabButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.primaryBrandNavy
              : AppColors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: AppTypography.labelBadgeSm.copyWith(
            color: selected ? Colors.white : AppColors.textPrimaryInk,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _AbacSwitchRow extends StatelessWidget {
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _AbacSwitchRow({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label, style: AppTypography.bodyDefaultMd)),
          Switch(
            value: value,
            activeThumbColor: AppColors.primaryBrandNavy,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_dimensions.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../core/widgets/sanad_widgets.dart';
import '../bloc/healthcare_chat_bloc.dart';

/// Screen 29 — Healthcare Messages Inbox (`رسائل الرعاية الصحية` — Figma Node `2001:3245`).
class HealthcareMessagesInboxScreen extends StatelessWidget {
  const HealthcareMessagesInboxScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      floatingActionButton: FloatingActionButton(
        heroTag: 'inbox_sos_fab',
        tooltip: 'طوارئ SOS',
        backgroundColor: AppColors.emergencyRedBright,
        foregroundColor: Colors.white,
        onPressed: () => context.push(RouteNames.sosHub),
        child: const Icon(Icons.emergency_rounded),
      ),
      body: SafeArea(
        child: Column(
          children: [
            const SanadSubScreenHeader(title: 'رسائل الرعاية الصحية'),
            Expanded(
              child: BlocBuilder<HealthcareChatBloc, HealthcareChatState>(
                builder: (context, chatState) {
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
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            Text('التواصل', style: AppTypography.titleSectionSm),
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
                                'دائرة موثوقة',
                                style: AppTypography.captionNavXs.copyWith(
                                  color: AppColors.deepMedicalBlue,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        TextFormField(
                          initialValue: chatState.searchQuery,
                          onChanged: (q) => context
                              .read<HealthcareChatBloc>()
                              .add(ChatSearchFilterChanged(q)),
                          decoration: const InputDecoration(
                            hintText: 'ابحث في جهات الرعاية...',
                            prefixIcon: Icon(Icons.search_rounded),
                          ),
                        ),
                        const SizedBox(height: 16),
                        if (chatState.filteredRooms.isEmpty) ...[
                          SanadStatusCard(
                            rightAccentColor: AppColors.interactiveMedicalBlue,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  'لا توجد محادثات نشطة حالياً',
                                  style: AppTypography.titleSectionSm,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'تواصل مباشرة مع طبيبك المعالج أو مرافقك العائلي بعد الربط من دائرة الرعاية.',
                                  style: AppTypography.bodyDefaultMd,
                                ),
                                const SizedBox(height: 12),
                                SanadPrimaryButton(
                                  label: 'فتح دائرة الرعاية للبدء',
                                  leadingIcon: Icons.group_add_rounded,
                                  onPressed: () => context
                                      .push(RouteNames.careCircleList),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                        ] else ...[
                          for (final room in chatState.filteredRooms) ...[
                            _ChatRoomCard(room: room),
                            const SizedBox(height: 12),
                          ],
                        ],
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: () => context.push(RouteNames.helpSupport),
                          icon: const Icon(Icons.support_agent_rounded),
                          label: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('هل تحتاج لمساعدة في التواصل؟'),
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

class _ChatRoomCard extends StatelessWidget {
  final ChatRoomSummary room;

  const _ChatRoomCard({required this.room});

  @override
  Widget build(BuildContext context) {
    final Color barColor = switch (room.accentKind) {
      'DOCTOR' => AppColors.interactiveMedicalBlue,
      'CAREGIVER' => AppColors.sanadWarmGold,
      _ => AppColors.disabledButtonSlate,
    };

    return SanadStatusCard(
      rightAccentColor: barColor,
      onTap: () => context.push('/chat/rooms/${room.roomId}'),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: const BoxDecoration(
              color: AppColors.softBlueContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(
              room.accentKind == 'DOCTOR'
                  ? Icons.medical_services_rounded
                  : (room.accentKind == 'CAREGIVER'
                      ? Icons.family_restroom_rounded
                      : Icons.local_pharmacy_rounded),
              color: AppColors.primaryBrandNavy,
              size: 24,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    Text(
                      room.participantNameAr,
                      style: AppTypography.bodyEmphasizedLg,
                    ),
                    Text(room.timestampAr, style: AppTypography.captionNavXs),
                  ],
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    room.roleBadgeAr,
                    style: AppTypography.captionNavXs,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        room.lastMessageAr,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.bodyDefaultMd,
                      ),
                    ),
                    if (room.unreadCount > 0) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: const BoxDecoration(
                          color: AppColors.interactiveMedicalBlue,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          '${room.unreadCount}',
                          style: AppTypography.captionNavXs.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

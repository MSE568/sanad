import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_dimensions.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/services/tts_voice_service.dart';
import '../../../../core/widgets/sanad_widgets.dart';
import '../bloc/profile_settings_bloc.dart';

/// Screen 38 — Unified Notifications Center (`مركز الإشعارات الموحد` — `SANAD_15`).
class NotificationsCenterScreen extends StatelessWidget {
  const NotificationsCenterScreen({super.key});

  static const List<(String, String)> _filters = [
    ('ALL', 'الكل'),
    ('MEDS', 'الأدوية'),
    ('VITALS', 'القياسات والطبيب'),
    ('SOS', 'الطوارئ والعائلة'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      body: SafeArea(
        child: BlocBuilder<ProfileSettingsBloc, ProfileSettingsState>(
          builder: (context, state) {
            return Column(
              children: [
                SanadSubScreenHeader(
                  title: 'مركز الإشعارات',
                  trailingAction: IconButton(
                    tooltip: 'قراءة الإشعارات صوتياً',
                    onPressed: () async {
                      final items = state.filteredNotifications;
                      final summary = items.isEmpty
                          ? 'لا توجد إشعارات جديدة حالياً.'
                          : items
                              .take(3)
                              .map((n) => '${n.titleAr}. ${n.bodyAr}')
                              .join(' ');
                      if (sl.isRegistered<TtsVoiceService>()) {
                        try {
                          await sl<TtsVoiceService>().speakArabic(summary);
                        } catch (_) {}
                      }
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(
                          const SnackBar(
                            content: Text(
                              'جاري قراءة آخر الإشعارات بصوت سند الواضح...',
                            ),
                            backgroundColor: AppColors.primaryBrandNavy,
                          ),
                        );
                    },
                    icon: const Icon(
                      Icons.volume_up_rounded,
                      color: AppColors.interactiveMedicalBlue,
                    ),
                  ),
                ),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: () async {
                      final bloc = context.read<ProfileSettingsBloc>();
                      bloc.add(const ProfileSettingsHydrationRequested());
                      await bloc.stream
                          .firstWhere((s) => !s.isLoading)
                          .timeout(
                            const Duration(seconds: 4),
                            onTimeout: () => bloc.state,
                          );
                    },
                    child: SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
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
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final f in _filters)
                              ChoiceChip(
                                label: Text(f.$2),
                                selected: state.notificationFilter == f.$1,
                                selectedColor: AppColors.softBlueContainer,
                                onSelected: (_) => context
                                    .read<ProfileSettingsBloc>()
                                    .add(NotificationFilterChanged(f.$1)),
                              ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        if (state.filteredNotifications.isEmpty)
                          SanadStatusCard(
                            rightAccentColor: AppColors.interactiveMedicalBlue,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  'لا توجد إشعارات في هذا التصنيف حالياً',
                                  style: AppTypography.titleSectionSm,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'ستظهر هنا تنبيهات مواعيد الأدوية، القراءات الحيوية غير المعتادة، وبلاغات دائرة الرعاية فور حدوثها.',
                                  style: AppTypography.bodyDefaultMd,
                                ),
                              ],
                            ),
                          )
                        else
                          for (final item in state.filteredNotifications) ...[
                          SanadStatusCard(
                            onTap: () => context
                                .read<ProfileSettingsBloc>()
                                .add(NotificationMarkedRead(item.id)),
                            backgroundColor: item.isUnread
                                ? const Color(0xFFF4F8FF)
                                : AppColors.cardSurfaceWhite,
                            rightAccentColor: switch (item.category) {
                              'MEDS' => AppColors.sanadWarmGold,
                              'VITALS' => AppColors.interactiveMedicalBlue,
                              _ => AppColors.emergencyCrimson,
                            },
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  spacing: 8,
                                  runSpacing: 4,
                                  children: [
                                    Text(
                                      item.isUnread
                                          ? '• ${item.titleAr}'
                                          : item.titleAr,
                                      style: AppTypography.bodyEmphasizedLg,
                                    ),
                                    Text(
                                      item.timeAr,
                                      style: AppTypography.captionNavXs,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  item.bodyAr,
                                  style: AppTypography.bodyDefaultMd,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                      ],
                    ),
                  ),
                ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

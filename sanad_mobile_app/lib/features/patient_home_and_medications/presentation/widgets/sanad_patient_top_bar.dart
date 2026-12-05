import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_dimensions.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/routing/route_names.dart';
import '../../../profile_settings_and_support/presentation/bloc/profile_settings_bloc.dart';

/// Shared Top Brand Bar for Patient Main Tab Screens (Screens 17, 16, 15).
class SanadPatientTopBar extends StatelessWidget {
  final VoidCallback? onNotificationsTap;
  final VoidCallback? onProfileTap;

  const SanadPatientTopBar({
    super.key,
    this.onNotificationsTap,
    this.onProfileTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.pageHorizontalMargin,
        vertical: 10,
      ),
      decoration: const BoxDecoration(
        color: AppColors.cardSurfaceWhite,
        border: Border(bottom: BorderSide(color: AppColors.dividerHairline)),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: onProfileTap ?? () => context.push(RouteNames.patientProfile),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.asset(
                      'assets/illustrations/m3/s17_home_11915.png',
                      width: 36,
                      height: 36,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) => Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: AppColors.primaryBrandNavy,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.favorite_rounded,
                          color: AppColors.sanadWarmGold,
                          size: 20,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                'سند',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.bodyEmphasizedLg.copyWith(
                                  color: AppColors.primaryBrandNavy,
                                  height: 1.15,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'SANAD',
                              style: AppTypography.captionNavXs.copyWith(
                                fontFamily: AppTypography.numericFontFamily,
                                color: AppColors.interactiveMedicalBlue,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'المحادثات العائلية والطبية',
            onPressed: () => context.push(RouteNames.chatRooms),
            style: IconButton.styleFrom(
              backgroundColor: AppColors.surfaceContainerLow,
              minimumSize: const Size(42, 42),
            ),
            icon: const Icon(
              Icons.chat_bubble_outline_rounded,
              color: AppColors.primaryBrandNavy,
              size: 20,
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'الإشعارات والتنبيهات',
            onPressed:
                onNotificationsTap ?? () => context.push(RouteNames.notifications),
            style: IconButton.styleFrom(
              backgroundColor: AppColors.surfaceContainerLow,
              minimumSize: const Size(42, 42),
            ),
            icon: Builder(
              builder: (ctx) {
                var hasUnread = false;
                try {
                  hasUnread = ctx
                      .watch<ProfileSettingsBloc>()
                      .state
                      .notifications
                      .any((n) => n.isUnread);
                } catch (_) {}
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    const Icon(
                      Icons.notifications_none_rounded,
                      color: AppColors.primaryBrandNavy,
                      size: 22,
                    ),
                    if (hasUnread)
                      Positioned(
                        top: -1,
                        left: -1,
                        child: Container(
                          width: 9,
                          height: 9,
                          decoration: const BoxDecoration(
                            color: AppColors.emergencyCrimson,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Centralized navigation handler for Patient 5-Tab Bottom Bar.
void handlePatientBottomTabNavigation(BuildContext context, int index) {
  switch (index) {
    case 0:
      context.go(RouteNames.patientHome);
    case 1:
      context.go(RouteNames.patientMedications);
    case 3:
      context.go(RouteNames.patientHealthRecord);
    case 4:
      context.push(RouteNames.settingsMain);
  }
}

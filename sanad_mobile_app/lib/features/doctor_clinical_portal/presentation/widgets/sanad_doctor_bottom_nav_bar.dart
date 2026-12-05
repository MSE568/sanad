import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../core/theme/sanad_motion.dart';

/// Shared 4-Tab Bottom Navigation Bar for Doctor Clinical Portal (Screens 37, 35, 34, 36, 40).
class SanadDoctorBottomNavBar extends StatelessWidget {
  final int currentIndex; // 0: Home, 1: Patients, 2: Appointments, 3: Settings

  const SanadDoctorBottomNavBar({super.key, required this.currentIndex});

  void _navigate(BuildContext context, int index) {
    if (index == currentIndex) return;
    switch (index) {
      case 0:
        context.go(RouteNames.doctorHome);
      case 1:
        context.go(RouteNames.doctorPatients);
      case 2:
        context.go(RouteNames.doctorAppointments);
      case 3:
        context.go(RouteNames.doctorSettings);
    }
  }

  @override
  Widget build(BuildContext context) {
    const items = [
      ('الرئيسية', Icons.dashboard_rounded),
      ('المرضى', Icons.groups_rounded),
      ('المواعيد', Icons.event_note_rounded),
      ('الإعدادات', Icons.settings_rounded),
    ];

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.cardSurfaceWhite,
        border: Border(top: BorderSide(color: AppColors.dividerHairline)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            children: [
              for (int i = 0; i < items.length; i++)
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => _navigate(context, i),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AnimatedScale(
                            scale: i == currentIndex ? 1.06 : 1.0,
                            duration: SanadMotion.durationOf(
                              context,
                              SanadMotion.micro,
                            ),
                            curve: SanadMotion.standardCurve,
                            child: Icon(
                              items[i].$2,
                              size: 23,
                              color: i == currentIndex
                                  ? AppColors.primaryBrandNavy
                                  : AppColors.textMutedCaption,
                            ),
                          ),
                          const SizedBox(height: 3),
                          AnimatedDefaultTextStyle(
                            duration: SanadMotion.durationOf(
                              context,
                              SanadMotion.micro,
                            ),
                            curve: SanadMotion.standardCurve,
                            style: AppTypography.captionNavXs.copyWith(
                              color: i == currentIndex
                                  ? AppColors.primaryBrandNavy
                                  : AppColors.textMutedCaption,
                              fontWeight: i == currentIndex
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                            ),
                            child: Text(
                              items[i].$1,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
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

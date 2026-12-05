import 'package:flutter/material.dart';
import '../constants/app_colors.dart';
import '../constants/app_dimensions.dart';
import '../constants/app_typography.dart';
import '../theme/sanad_motion.dart';

/// SANAD Signature Card with optional RTL Leading Right-Edge Accent Bar (5px).
class SanadStatusCard extends StatelessWidget {
  final Widget child;
  final Color? rightAccentColor;
  final Color backgroundColor;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Border? border;

  const SanadStatusCard({
    super.key,
    required this.child,
    this.rightAccentColor,
    this.backgroundColor = AppColors.cardSurfaceWhite,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.border,
  });

  @override
  Widget build(BuildContext context) {
    final animDuration = SanadMotion.durationOf(
      context,
      SanadMotion.stateChange,
    );
    final content = AnimatedContainer(
      duration: animDuration,
      curve: SanadMotion.standardCurve,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(AppDimensions.radiusCard),
        border: border ?? Border.all(color: AppColors.dividerHairline),
        boxShadow: AppDimensions.cardAmbientShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (rightAccentColor != null)
              AnimatedContainer(
                duration: animDuration,
                curve: SanadMotion.standardCurve,
                width: AppDimensions.statusAccentBarWidth,
                color: rightAccentColor,
              ),
            Expanded(
              child: Padding(
                padding: padding,
                child: child,
              ),
            ),
          ],
        ),
      ),
    );

    if (onTap == null) return content;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppDimensions.radiusCard),
        onTap: onTap,
        child: content,
      ),
    );
  }
}

/// Primary Elderly-Accessible Navy CTA Button (56px min height, supports RTL trailing arrow).
class SanadPrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final IconData? leadingIcon;
  final bool showForwardArrow;
  final bool isLoading;
  final Color? backgroundColor;
  final Color? foregroundColor;

  const SanadPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.leadingIcon,
    this.showForwardArrow = false,
    this.isLoading = false,
    this.backgroundColor,
    this.foregroundColor,
  });

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(
        minWidth: double.infinity,
        minHeight: AppDimensions.buttonHeightPrimary,
      ),
      child: ElevatedButton(
        onPressed: isLoading ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: backgroundColor ?? AppColors.primaryBrandNavy,
          foregroundColor: foregroundColor ?? Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppDimensions.radiusButton),
          ),
        ),
        child: _buildButtonContent(context),
      ),
    );
  }

  Widget _buildButtonContent(BuildContext context) {
    final effectiveForeground = foregroundColor ?? Colors.white;
    final content = isLoading
        ? SizedBox(
            key: const ValueKey('btn_loading'),
            width: 24,
            height: 24,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: effectiveForeground,
            ),
          )
        : Row(
            key: ValueKey('btn_content_$label'),
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (leadingIcon != null) ...[
                Icon(leadingIcon, size: 22),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyEmphasizedLg.copyWith(
                    color: foregroundColor ?? Colors.white,
                  ),
                ),
              ),
              if (showForwardArrow) ...[
                const SizedBox(width: 10),
                const Icon(Icons.arrow_forward_rounded, size: 20),
              ],
            ],
          );

    final dur = SanadMotion.durationOf(context, SanadMotion.micro);
    if (dur == Duration.zero) {
      return content;
    }
    return AnimatedSwitcher(
      duration: dur,
      switchInCurve: SanadMotion.standardCurve,
      switchOutCurve: SanadMotion.exitCurve,
      child: content,
    );
  }
}

/// Top App Sub-Screen Header (RTL Right circular back button, centered title, optional left action).
class SanadSubScreenHeader extends StatelessWidget {
  final String title;
  final VoidCallback? onBack;
  final Widget? trailingAction;

  const SanadSubScreenHeader({
    super.key,
    required this.title,
    this.onBack,
    this.trailingAction,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.pageHorizontalMargin,
        vertical: 10,
      ),
      child: Row(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: onBack ?? () => Navigator.of(context).maybePop(),
            child: Container(
              width: 42,
              height: 42,
              decoration: const BoxDecoration(
                color: AppColors.surfaceContainerLow,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.arrow_back_rounded,
                color: AppColors.primaryBrandNavy,
                size: 22,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: AppTypography.titlePageMd,
            ),
          ),
          const SizedBox(width: 12),
          trailingAction ?? const SizedBox(width: 42, height: 42),
        ],
      ),
    );
  }
}

/// Patient 5-Tab Bottom Navigation Bar with Central Raised SOS Button (RTL: الرئيسية، الأدوية، SOS، السجل، الإعدادات).
class SanadPatientBottomNavBar extends StatelessWidget {
  final int currentIndex; // 0: Home, 1: Meds, 2: SOS, 3: Health Record, 4: Settings
  final ValueChanged<int> onTabSelected;
  final VoidCallback onSosPressed;

  const SanadPatientBottomNavBar({
    super.key,
    required this.currentIndex,
    required this.onTabSelected,
    required this.onSosPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.cardSurfaceWhite,
        border: Border(top: BorderSide(color: AppColors.dividerHairline)),
        boxShadow: [
          BoxShadow(
            color: Color(0x1200254E),
            blurRadius: 18,
            offset: Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _NavItem(
                label: 'الرئيسية',
                icon: Icons.home_rounded,
                selected: currentIndex == 0,
                onTap: () => onTabSelected(0),
              ),
              _NavItem(
                label: 'الأدوية',
                icon: Icons.medication_rounded,
                selected: currentIndex == 1,
                onTap: () => onTabSelected(1),
              ),
              GestureDetector(
                onTap: onSosPressed,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(
                        color: AppColors.primaryBrandNavy,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppColors.cardSurfaceWhite,
                          width: 3,
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x3300254E),
                            blurRadius: 14,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.emergency_rounded,
                            color: AppColors.sanadWarmGold,
                            size: 20,
                          ),
                          Text(
                            'SOS',
                            style: AppTypography.captionNavXs.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontFamily: AppTypography.numericFontFamily,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              _NavItem(
                label: 'السجل',
                icon: Icons.monitor_heart_rounded,
                selected: currentIndex == 3,
                onTap: () => onTabSelected(3),
              ),
              _NavItem(
                label: 'الإعدادات',
                icon: Icons.settings_rounded,
                selected: currentIndex == 4,
                onTap: () => onTabSelected(4),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _NavItem({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = selected
        ? AppColors.interactiveMedicalBlue
        : AppColors.textMutedCaption;
    final animDuration = SanadMotion.durationOf(context, SanadMotion.micro);
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedScale(
                scale: selected ? 1.06 : 1.0,
                duration: animDuration,
                curve: SanadMotion.standardCurve,
                child: Icon(icon, color: color, size: 24),
              ),
              const SizedBox(height: 3),
              AnimatedDefaultTextStyle(
                duration: animDuration,
                curve: SanadMotion.standardCurve,
                style: AppTypography.captionNavXs.copyWith(
                  color: color,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                ),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

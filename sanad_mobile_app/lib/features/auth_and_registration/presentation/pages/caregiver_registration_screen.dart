import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/theme/sanad_motion.dart';
import '../bloc/auth_session_bloc.dart';

/// Screen 01 (Figma Node `2001:1927` — `إنشاء حساب مرافق`):
/// Caregiver / Professional Nurse Account Registration Form.
class CaregiverRegistrationScreen extends StatefulWidget {
  final VoidCallback onBack;
  final VoidCallback onSignIn;
  final VoidCallback onProceedToOtp;

  const CaregiverRegistrationScreen({
    super.key,
    required this.onBack,
    required this.onSignIn,
    required this.onProceedToOtp,
  });

  @override
  State<CaregiverRegistrationScreen> createState() =>
      _CaregiverRegistrationScreenState();
}

class _CaregiverRegistrationScreenState
    extends State<CaregiverRegistrationScreen> {
  bool _isFamilyMember = true;
  int _selectedKinshipIdx = 0;
  bool _isMale = true;
  bool _obscurePwd = true;
  final _nameCtrl = TextEditingController();
  final _ageCtrl = TextEditingController();
  final _contactCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _pwdCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  static const _kinshipLabels = [
    'ابن أو ابنة',
    'زوج أو زوجة',
    'أخ أو أخت',
    'قريب آخر',
  ];

  @override
  void dispose() {
    _nameCtrl.dispose();
    _ageCtrl.dispose();
    _contactCtrl.dispose();
    _emailCtrl.dispose();
    _pwdCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<AuthSessionBloc, AuthSessionState>(
      listener: (context, state) {
        if (state.status == AuthStatus.otpVerificationPending) {
          widget.onProceedToOtp();
        } else if (state.status == AuthStatus.failure &&
            state.errorMessageAr != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(state.errorMessageAr!)),
          );
        }
      },
      builder: (context, authState) {
        final isSubmitting = authState.status == AuthStatus.submitting;
        return Scaffold(
        backgroundColor: AppColors.scaffoldBackground,
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Top Header Bar
                Row(
                  children: [
                    InkWell(
                      borderRadius: BorderRadius.circular(9999),
                      onTap: widget.onBack,
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: const BoxDecoration(
                          color: AppColors.cardSurfaceWhite,
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: SvgPicture.asset(
                            'assets/illustrations/m2/s01_cgreg_imgVariant37_8e7db.svg',
                            width: 22,
                            height: 26,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        'إنشاء حساب مرافق',
                        textAlign: TextAlign.center,
                        style: AppTypography.titlePageMd.copyWith(
                          color: AppColors.primaryBrandNavy,
                        ),
                      ),
                    ),
                    Container(
                      width: 38,
                      height: 38,
                      decoration: const BoxDecoration(
                        color: AppColors.primaryBrandNavy,
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: SvgPicture.asset(
                          'assets/illustrations/m2/s01_cgreg_imgVariant36_77d70.svg',
                          width: 18,
                          height: 18,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Hero Logo with Warm Heart Badge
                Center(
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 68,
                        height: 68,
                        padding: const EdgeInsets.all(10),
                        decoration: const BoxDecoration(
                          color: AppColors.softBlueContainer,
                          shape: BoxShape.circle,
                        ),
                        child: Container(
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Image.asset(
                            'assets/illustrations/m2/s01_cgreg_img_6d265.png',
                            fit: BoxFit.contain,
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: -2,
                        left: -2,
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: const BoxDecoration(
                            color: AppColors.softAmberBadge,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.favorite_border_rounded,
                            size: 14,
                            color: AppColors.onAmberDark,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'إنشاء حساب مرافق',
                  textAlign: TextAlign.center,
                  style: AppTypography.headlineScreenLg.copyWith(fontSize: 24),
                ),
                const SizedBox(height: 4),
                Text(
                  'اختار نوع المرافق عشان نجهّز لك التسجيل المناسب',
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyDefaultMd,
                ),
                const SizedBox(height: 18),

                // Section 1 Header
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 24,
                          height: 24,
                          alignment: Alignment.center,
                          decoration: const BoxDecoration(
                            color: AppColors.primaryBrandNavy,
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            '١',
                            style: AppTypography.captionNavXs.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'نوع صفة المرافق',
                            style: AppTypography.titleSectionSm.copyWith(
                              fontSize: 17,
                              color: AppColors.primaryBrandNavy,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      'اختيار فردي حصري',
                      style: AppTypography.captionNavXs.copyWith(
                        color: AppColors.interactiveMedicalBlue,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Exclusive Caregiver Type Cards
                _CaregiverTypeCard(
                  title: 'أحد أفراد الأسرة',
                  subtitle:
                      'لمتابعة صحة أحد أفراد أسرتك والاطمئنان عليه بكل سهولة ومحبة.',
                  svgAsset:
                      'assets/illustrations/m2/s01_cgreg_imgVariant16_965f2.svg',
                  selected: _isFamilyMember,
                  onTap: () => setState(() => _isFamilyMember = true),
                ),
                const SizedBox(height: 10),
                _CaregiverTypeCard(
                  title: 'ممرض أو مقدم رعاية',
                  subtitle:
                      'لتقديم الرعاية ومساعدة المرضى وكبار السن بشكل متخصص ومباشر.',
                  svgAsset:
                      'assets/illustrations/m2/s01_cgreg_imgVariant17_86952.svg',
                  selected: !_isFamilyMember,
                  onTap: () => setState(() => _isFamilyMember = false),
                ),
                const SizedBox(height: 20),

                // Section 2 Card: Personal Information
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.cardSurfaceWhite,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppColors.dividerHairline),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 24,
                            height: 24,
                            alignment: Alignment.center,
                            decoration: const BoxDecoration(
                              color: AppColors.primaryBrandNavy,
                              shape: BoxShape.circle,
                            ),
                            child: Text(
                              '٢',
                              style: AppTypography.captionNavXs.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'المعلومات الشخصية',
                              style: AppTypography.titleSectionSm.copyWith(
                                fontSize: 17,
                                color: AppColors.primaryBrandNavy,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      if (_isFamilyMember) ...[
                        Text(
                          'صلة القرابة بالمريض',
                          style: AppTypography.labelBadgeSm.copyWith(
                            fontWeight: FontWeight.w700,
                            color: AppColors.primaryBrandNavy,
                          ),
                        ),
                        const SizedBox(height: 8),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final itemWidth = (constraints.maxWidth - 8) / 2;
                            return Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: List.generate(_kinshipLabels.length, (idx) {
                                final active = _selectedKinshipIdx == idx;
                                return SizedBox(
                                  width: itemWidth,
                                  child: Material(
                                    color: active
                                        ? AppColors.primaryBrandNavy
                                        : AppColors.surfaceContainerLow,
                                    borderRadius: BorderRadius.circular(10),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(10),
                                      onTap: () => setState(
                                        () => _selectedKinshipIdx = idx,
                                      ),
                                      child: ConstrainedBox(
                                        constraints:
                                            const BoxConstraints(minHeight: 46),
                                        child: Center(
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 10,
                                            ),
                                            child: Text(
                                              _kinshipLabels[idx],
                                              textAlign: TextAlign.center,
                                              style: AppTypography.labelBadgeSm
                                                  .copyWith(
                                                fontWeight: FontWeight.w700,
                                                color: active
                                                    ? Colors.white
                                                    : AppColors.textPrimaryInk,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }),
                            );
                          },
                        ),
                        const SizedBox(height: 14),
                      ],
                      Text(
                        'الاسم بالكامل',
                        style: AppTypography.labelBadgeSm.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryBrandNavy,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _nameCtrl,
                        decoration: InputDecoration(
                          hintText: 'اكتب اسمك الثلاثي',
                          prefixIcon: Padding(
                            padding: const EdgeInsets.all(13),
                            child: SvgPicture.asset(
                              'assets/illustrations/m2/s01_cgreg_imgVariant18_821d1.svg',
                              width: 20,
                              height: 20,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'العمر',
                                  style: AppTypography.labelBadgeSm.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primaryBrandNavy,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                TextField(
                                  controller: _ageCtrl,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    hintText: 'مثال: 38',
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'الجنس',
                                  style: AppTypography.labelBadgeSm.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primaryBrandNavy,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                ConstrainedBox(
                                  constraints:
                                      const BoxConstraints(minHeight: 50),
                                  child: Container(
                                    padding: const EdgeInsets.all(4),
                                    decoration: BoxDecoration(
                                      color: AppColors.surfaceContainerLow,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: GestureDetector(
                                            onTap: () =>
                                                setState(() => _isMale = true),
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                vertical: 10,
                                              ),
                                              alignment: Alignment.center,
                                              decoration: BoxDecoration(
                                                color: _isMale
                                                    ? Colors.white
                                                    : Colors.transparent,
                                                borderRadius:
                                                    BorderRadius.circular(9),
                                              ),
                                              child: Text(
                                                'ذكر',
                                                style: AppTypography
                                                    .labelBadgeSm
                                                    .copyWith(
                                                  fontWeight: FontWeight.w700,
                                                  color:
                                                      AppColors.primaryBrandNavy,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        Expanded(
                                          child: GestureDetector(
                                            onTap: () =>
                                                setState(() => _isMale = false),
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                vertical: 10,
                                              ),
                                              alignment: Alignment.center,
                                              decoration: BoxDecoration(
                                                color: !_isMale
                                                    ? Colors.white
                                                    : Colors.transparent,
                                                borderRadius:
                                                    BorderRadius.circular(9),
                                              ),
                                              child: Text(
                                                'أنثى',
                                                style: AppTypography
                                                    .labelBadgeSm
                                                    .copyWith(
                                                  fontWeight: FontWeight.w700,
                                                  color: AppColors
                                                      .textBodySecondary,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'رقم الهاتف المحمول المصري (مطلوب للتحقق)',
                        style: AppTypography.labelBadgeSm.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryBrandNavy,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _contactCtrl,
                        keyboardType: TextInputType.phone,
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(
                          hintText: '+20 1X XXXX XXXX',
                          hintTextDirection: TextDirection.ltr,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'البريد الإلكتروني (اختياري)',
                        style: AppTypography.labelBadgeSm.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryBrandNavy,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(
                          hintText: 'caregiver@sanad.health',
                          hintTextDirection: TextDirection.ltr,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'كلمة المرور',
                        style: AppTypography.labelBadgeSm.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryBrandNavy,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _pwdCtrl,
                        obscureText: _obscurePwd,
                        decoration: InputDecoration(
                          hintText: '8 أحرف وأرقام على الأقل',
                          suffixIcon: IconButton(
                            onPressed: () =>
                                setState(() => _obscurePwd = !_obscurePwd),
                            icon: Icon(
                              _obscurePwd
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'تأكيد كلمة المرور',
                        style: AppTypography.labelBadgeSm.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryBrandNavy,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _confirmCtrl,
                        obscureText: _obscurePwd,
                        decoration: InputDecoration(
                          hintText: 'أعد إدخال كلمة المرور',
                          suffixIcon: IconButton(
                            onPressed: () =>
                                setState(() => _obscurePwd = !_obscurePwd),
                            icon: Icon(
                              _obscurePwd
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                // Primary Create Account CTA
                Material(
                  color: AppColors.secondaryDeepNavy,
                  borderRadius: BorderRadius.circular(9999),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(9999),
                    onTap: isSubmitting
                        ? null
                        : () {
                            final name = _nameCtrl.text.trim();
                            final contact = _contactCtrl.text.trim();
                            final phoneE164 =
                                AuthSessionBloc.normalizeEgyptPhoneE164(
                                    contact);
                            final age = int.tryParse(_ageCtrl.text.trim());
                            if (name.length < 3 ||
                                !RegExp(r'^\+201[0125]\d{8}$')
                                    .hasMatch(phoneE164) ||
                                age == null ||
                                age < 18 ||
                                age > 100) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'يرجى إدخال الاسم الثلاثي والعمر (18-100) ورقم هاتف مصري صحيح (+20 1X XXXX XXXX).',
                                  ),
                                ),
                              );
                              return;
                            }
                            final pwd = _pwdCtrl.text;
                            final hasLetter =
                                RegExp(r'[A-Za-z\u0600-\u06FF]').hasMatch(pwd);
                            final hasDigit = RegExp(r'\d').hasMatch(pwd);
                            if (pwd.length < 8 ||
                                !hasLetter ||
                                !hasDigit ||
                                pwd != _confirmCtrl.text) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'كلمة المرور يجب أن تحتوي على 8 أحرف وأرقام على الأقل وتتطابق مع حقل التأكيد.',
                                  ),
                                ),
                              );
                              return;
                            }
                            final optionalEmail = _emailCtrl.text.trim();
                            if (optionalEmail.isNotEmpty &&
                                !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                                    .hasMatch(optionalEmail)) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('صيغة البريد الإلكتروني غير صحيحة.'),
                                ),
                              );
                              return;
                            }
                            context.read<AuthSessionBloc>().add(
                                  AuthRegistrationSubmitted(
                                    role: SanadUserRole.caregiver,
                                    fullName: name,
                                    contactIdentifier: phoneE164,
                                    email: optionalEmail.isEmpty
                                        ? null
                                        : optionalEmail,
                                    password: pwd,
                                    confirmPassword: _confirmCtrl.text,
                                    ageYears: age,
                                    gender: _isMale ? 'MALE' : 'FEMALE',
                                    caregiverType: _isFamilyMember
                                        ? 'FAMILY_MEMBER'
                                        : 'NURSE_PROFESSIONAL',
                                    kinship: _isFamilyMember
                                        ? _kinshipLabels[_selectedKinshipIdx]
                                        : null,
                                  ),
                                );
                          },
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 56),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 14,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (isSubmitting) ...[
                              const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(width: 10),
                            ],
                            Flexible(
                              child: Text(
                                isSubmitting
                                    ? 'جارٍ إنشاء الحساب...'
                                    : 'إنشاء الحساب',
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.bodyEmphasizedLg.copyWith(
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            SvgPicture.asset(
                              'assets/illustrations/m2/s01_cgreg_imgVariant32_677e4.svg',
                              width: 20,
                              height: 20,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 6,
                  children: [
                    Text('لديك حساب بالفعل؟', style: AppTypography.bodyDefaultMd),
                    InkWell(
                      onTap: widget.onSignIn,
                      child: Text(
                        'تسجيل الدخول',
                        style: AppTypography.bodyDefaultMd.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.interactiveMedicalBlue,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        );
      },
    );
  }
}

class _CaregiverTypeCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final String svgAsset;
  final bool selected;
  final VoidCallback onTap;

  const _CaregiverTypeCard({
    required this.title,
    required this.subtitle,
    required this.svgAsset,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final dur = SanadMotion.durationOf(context, SanadMotion.micro);
    return Material(
      color: AppColors.cardSurfaceWhite,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: AnimatedContainer(
          duration: dur,
          curve: SanadMotion.standardCurve,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected
                  ? AppColors.primaryBrandNavy
                  : AppColors.dividerHairline,
              width: selected ? 1.8 : 1.0,
            ),
          ),
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              AnimatedContainer(
                duration: dur,
                curve: SanadMotion.standardCurve,
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: selected
                      ? AppColors.softBlueContainer
                      : AppColors.surfaceContainerLow,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: SvgPicture.asset(
                    svgAsset,
                    width: 24,
                    height: 24,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: AppTypography.titleSectionSm.copyWith(
                              fontSize: 16.5,
                              color: AppColors.primaryBrandNavy,
                            ),
                          ),
                        ),
                        AnimatedSwitcher(
                          duration: dur,
                          switchInCurve: SanadMotion.standardCurve,
                          switchOutCurve: SanadMotion.exitCurve,
                          child: selected
                              ? Container(
                                  key: const ValueKey('cg_type_checked'),
                                  width: 24,
                                  height: 24,
                                  decoration: const BoxDecoration(
                                    color: AppColors.softAmberBadge,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.check_rounded,
                                    size: 16,
                                    color: AppColors.onAmberDark,
                                  ),
                                )
                              : const SizedBox(
                                  key: ValueKey('cg_type_empty'),
                                  width: 24,
                                  height: 24,
                                ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: AppTypography.bodyDefaultMd.copyWith(
                        fontSize: 13.8,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

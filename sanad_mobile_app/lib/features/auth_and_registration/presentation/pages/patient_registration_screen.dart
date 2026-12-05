import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/theme/sanad_motion.dart';
import '../bloc/auth_session_bloc.dart';

/// Screen 18 (Figma Node `2001:2428` — `إنشاء حساب المريض`):
/// Elderly-Accessible Patient Registration Form (+20 Egypt).
class PatientRegistrationScreen extends StatefulWidget {
  final VoidCallback onBack;
  final VoidCallback onSignIn;
  final VoidCallback onProceedToOtp;

  const PatientRegistrationScreen({
    super.key,
    required this.onBack,
    required this.onSignIn,
    required this.onProceedToOtp,
  });

  @override
  State<PatientRegistrationScreen> createState() =>
      _PatientRegistrationScreenState();
}

class _PatientRegistrationScreenState extends State<PatientRegistrationScreen> {
  final _nameCtrl = TextEditingController();
  final _ageCtrl = TextEditingController();
  final _contactCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _isMale = true;
  bool _obscurePwd = true;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _ageCtrl.dispose();
    _contactCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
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
                // Top Bar
                Row(
                  children: [
                    InkWell(
                      borderRadius: BorderRadius.circular(9999),
                      onTap: widget.onBack,
                      child: Container(
                        width: 46,
                        height: 46,
                        decoration: const BoxDecoration(
                          color: AppColors.cardSurfaceWhite,
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: SvgPicture.asset(
                            'assets/illustrations/m2/s18_patreg_imgVariant37_8e7db.svg',
                            width: 24,
                            height: 28,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        'إنشاء حساب المريض',
                        textAlign: TextAlign.center,
                        style: AppTypography.titlePageMd.copyWith(
                          color: AppColors.primaryBrandNavy,
                        ),
                      ),
                    ),
                    const SizedBox(width: 46),
                  ],
                ),
                const SizedBox(height: 16),

                // Logo + Heading
                Center(
                  child: Container(
                    width: 60,
                    height: 60,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.cardSurfaceWhite,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x1200254E),
                          blurRadius: 12,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Image.asset(
                      'assets/illustrations/m2/s18_patreg_img_6d265.png',
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'إنشاء حساب المريض',
                  textAlign: TextAlign.center,
                  style: AppTypography.headlineScreenLg.copyWith(fontSize: 25),
                ),
                const SizedBox(height: 4),
                Text(
                  'سجّل بياناتك عشان سند يساعدك في متابعة صحتك.',
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyDefaultMd,
                ),
                const SizedBox(height: 20),

                // Full Name
                _FieldLabel('الاسم بالكامل'),
                const SizedBox(height: 6),
                TextField(
                  controller: _nameCtrl,
                  decoration: InputDecoration(
                    fillColor: AppColors.cardSurfaceWhite,
                    hintText: 'اكتب اسمك بالكامل',
                    prefixIcon: Padding(
                      padding: const EdgeInsets.all(13),
                      child: SvgPicture.asset(
                        'assets/illustrations/m2/s18_patreg_imgVariant70_73058.svg',
                        width: 22,
                        height: 22,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Age + Gender Row
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 4,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _FieldLabel('العمر'),
                          const SizedBox(height: 6),
                          TextField(
                            controller: _ageCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              fillColor: AppColors.cardSurfaceWhite,
                              hintText: '72',
                              suffixText: 'سنة',
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 6,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _FieldLabel('النوع'),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                child: _GenderChip(
                                  label: 'ذكر',
                                  selected: _isMale,
                                  onTap: () => setState(() => _isMale = true),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _GenderChip(
                                  label: 'أنثى',
                                  selected: !_isMale,
                                  onTap: () => setState(() => _isMale = false),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Required Egyptian Mobile Phone + Optional Email
                _FieldLabel('رقم الهاتف المحمول المصري (مطلوب للتحقق)'),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Container(
                      height: 52,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: AppColors.cardSurfaceWhite,
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(color: AppColors.borderOutline),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '+20',
                            textDirection: TextDirection.ltr,
                            style: AppTypography.bodyEmphasizedLg.copyWith(
                              fontFamily: AppTypography.numericFontFamily,
                            ),
                          ),
                          const SizedBox(width: 6),
                          const Text('🇪🇬', style: TextStyle(fontSize: 18)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _contactCtrl,
                        keyboardType: TextInputType.phone,
                        textDirection: TextDirection.ltr,
                        textAlign: TextAlign.left,
                        decoration: const InputDecoration(
                          fillColor: AppColors.cardSurfaceWhite,
                          hintText: '010 1234 5678',
                          hintTextDirection: TextDirection.ltr,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _FieldLabel('البريد الإلكتروني (اختياري)'),
                const SizedBox(height: 6),
                TextField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(
                    fillColor: AppColors.cardSurfaceWhite,
                    hintText: 'name@sanad.health',
                    hintTextDirection: TextDirection.ltr,
                  ),
                ),
                const SizedBox(height: 16),

                // Password & Confirm Password
                _FieldLabel('كلمة المرور'),
                const SizedBox(height: 6),
                TextField(
                  controller: _passwordCtrl,
                  obscureText: _obscurePwd,
                  decoration: InputDecoration(
                    fillColor: AppColors.cardSurfaceWhite,
                    hintText: 'أنشئ كلمة مرور',
                    prefixIcon: Padding(
                      padding: const EdgeInsets.all(13),
                      child: SvgPicture.asset(
                        'assets/illustrations/m2/s18_patreg_imgVariant74_2a43c.svg',
                        width: 22,
                        height: 22,
                      ),
                    ),
                    suffixIcon: IconButton(
                      onPressed: () =>
                          setState(() => _obscurePwd = !_obscurePwd),
                      icon: SvgPicture.asset(
                        'assets/illustrations/m2/s18_patreg_imgVariant76_a2959.svg',
                        width: 20,
                        height: 20,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                _FieldLabel('تأكيد كلمة المرور'),
                const SizedBox(height: 6),
                TextField(
                  controller: _confirmCtrl,
                  obscureText: _obscurePwd,
                  decoration: InputDecoration(
                    fillColor: AppColors.cardSurfaceWhite,
                    hintText: 'أعد كتابة كلمة المرور',
                    prefixIcon: Padding(
                      padding: const EdgeInsets.all(13),
                      child: SvgPicture.asset(
                        'assets/illustrations/m2/s18_patreg_imgVariant77_a104a.svg',
                        width: 22,
                        height: 22,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // Submit CTA
                Material(
                  color: AppColors.secondaryDeepNavy,
                  borderRadius: BorderRadius.circular(14),
                  elevation: 2,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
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
                                age > 120) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'يرجى إدخال الاسم الثلاثي والعمر (18-120) ورقم هاتف مصري صحيح (+20 1X XXXX XXXX).',
                                  ),
                                ),
                              );
                              return;
                            }
                            final pwd = _passwordCtrl.text;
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
                                    role: SanadUserRole.patient,
                                    fullName: name,
                                    contactIdentifier: phoneE164,
                                    email: optionalEmail.isEmpty
                                        ? null
                                        : optionalEmail,
                                    password: _passwordCtrl.text,
                                    confirmPassword: _confirmCtrl.text,
                                    ageYears: age,
                                    gender: _isMale ? 'MALE' : 'FEMALE',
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
                              'assets/illustrations/m2/s18_patreg_imgVariant78_fb3dc.svg',
                              width: 20,
                              height: 20,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 18),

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

class _FieldLabel extends StatelessWidget {
  final String text;
  const _FieldLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: AppTypography.bodyDefaultMd.copyWith(
        fontWeight: FontWeight.w700,
        color: AppColors.primaryBrandNavy,
      ),
    );
  }
}

class _GenderChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _GenderChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final dur = SanadMotion.durationOf(context, SanadMotion.micro);
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(13),
      child: InkWell(
        borderRadius: BorderRadius.circular(13),
        onTap: onTap,
        child: AnimatedContainer(
          duration: dur,
          curve: SanadMotion.standardCurve,
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.secondaryDeepNavy
                : AppColors.cardSurfaceWhite,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(
              color: selected
                  ? AppColors.secondaryDeepNavy
                  : AppColors.borderOutline,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedSwitcher(
                duration: dur,
                switchInCurve: SanadMotion.standardCurve,
                switchOutCurve: SanadMotion.exitCurve,
                child: selected
                    ? const Padding(
                        key: ValueKey('gender_checked'),
                        padding: EdgeInsetsDirectional.only(end: 4),
                        child: Icon(
                          Icons.check_circle_outline_rounded,
                          size: 18,
                          color: Colors.white,
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
              Flexible(
                child: AnimatedDefaultTextStyle(
                  duration: dur,
                  curve: SanadMotion.standardCurve,
                  style: AppTypography.bodyDefaultMd.copyWith(
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : AppColors.textPrimaryInk,
                  ),
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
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

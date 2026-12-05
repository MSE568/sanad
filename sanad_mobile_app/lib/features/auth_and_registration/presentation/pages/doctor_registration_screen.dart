import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_typography.dart';
import '../bloc/auth_session_bloc.dart';

/// Screen 33 (Figma Node `2001:2095` — `إنشاء حساب الطبيب`):
/// Doctor Professional Onboarding & Syndicate License Verification Form.
class DoctorRegistrationScreen extends StatefulWidget {
  final VoidCallback onBack;
  final VoidCallback onSignIn;
  final VoidCallback onSubmittedPendingAudit;

  const DoctorRegistrationScreen({
    super.key,
    required this.onBack,
    required this.onSignIn,
    required this.onSubmittedPendingAudit,
  });

  @override
  State<DoctorRegistrationScreen> createState() =>
      _DoctorRegistrationScreenState();
}

class _DoctorRegistrationScreenState extends State<DoctorRegistrationScreen> {
  final _nameCtrl = TextEditingController();
  final _ageCtrl = TextEditingController();
  final _univCtrl = TextEditingController();
  final _clinicCtrl = TextEditingController();
  final _licenseCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _pwdCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  String _selectedSpecialty = 'أمراض الباطنة والمسنين';
  bool _isMale = true;
  bool _obscurePwd = true;
  String? _uploadedDocName;
  String? _uploadedDocPath;

  Future<void> _pickVerificationCertificate() async {
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'],
      );
      if (result != null && result.files.isNotEmpty) {
        final picked = result.files.first;
        if (picked.path != null && picked.path!.isNotEmpty) {
          final sizeBytes = picked.size > 0
              ? picked.size
              : await File(picked.path!).length();
          if (sizeBytes > 10 * 1024 * 1024) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('حجم الملف يتجاوز الحد الأقصى (10 ميجابايت).'),
                ),
              );
            }
            return;
          }
          if (mounted) {
            setState(() {
              _uploadedDocName = picked.name;
              _uploadedDocPath = picked.path;
            });
          }
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تعذر فتح منتقي الملفات؛ تأكد من منح إذن الوصول للملفات.'),
          ),
        );
      }
    }
  }

  static const _specialties = [
    'أمراض الباطنة والمسنين',
    'أمراض القلب والأوعية الدموية',
    'طب الأسرة والرعاية الأولية',
    'الغدد الصماء والسكري',
  ];

  @override
  void dispose() {
    _nameCtrl.dispose();
    _ageCtrl.dispose();
    _univCtrl.dispose();
    _clinicCtrl.dispose();
    _licenseCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _pwdCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<AuthSessionBloc, AuthSessionState>(
      listener: (context, state) {
        if (state.status == AuthStatus.doctorPendingAudit) {
          widget.onSubmittedPendingAudit();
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
                        width: 44,
                        height: 44,
                        decoration: const BoxDecoration(
                          color: AppColors.cardSurfaceWhite,
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: SvgPicture.asset(
                            'assets/illustrations/m2/s33_docreg_imgVariant37_8e7db.svg',
                            width: 22,
                            height: 26,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        'إنشاء حساب الطبيب',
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
                          'assets/illustrations/m2/s33_docreg_imgVariant36_77d70.svg',
                          width: 18,
                          height: 18,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Medical Cadre Badge + Heading
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.softBlueContainer,
                      borderRadius: BorderRadius.circular(9999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SvgPicture.asset(
                          'assets/illustrations/m2/s33_docreg_imgVariant38_9333b.svg',
                          width: 15,
                          height: 18,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'الانضمام إلى الكادر الطبي',
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.captionNavXs.copyWith(
                              fontWeight: FontWeight.w700,
                              color: AppColors.primaryBrandNavy,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'إنشاء حساب الطبيب',
                  style: AppTypography.headlineScreenLg.copyWith(fontSize: 26),
                ),
                const SizedBox(height: 4),
                Text(
                  'سجّل بياناتك المهنية وارفع شهادتك للتحقق من هويتك المهنية لخدمة المرضى بكل ثقة.',
                  style: AppTypography.bodyDefaultMd,
                ),
                const SizedBox(height: 18),

                // Card 1: Personal Data
                _SectionCard(
                  title: 'البيانات الشخصية',
                  iconSvg:
                      'assets/illustrations/m2/s33_docreg_imgVariant39_88dd4.svg',
                  iconBg: AppColors.softBlueContainer,
                  children: [
                    _SubLabel('الاسم بالكامل'),
                    const SizedBox(height: 6),
                    TextField(controller: _nameCtrl),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _SubLabel('العمر'),
                              const SizedBox(height: 6),
                              TextField(
                                controller: _ageCtrl,
                                keyboardType: TextInputType.number,
                                decoration:
                                    const InputDecoration(suffixText: 'سنة'),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _SubLabel('النوع'),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Expanded(
                                    child: GestureDetector(
                                      onTap: () =>
                                          setState(() => _isMale = true),
                                      child: ConstrainedBox(
                                        constraints:
                                            const BoxConstraints(minHeight: 50),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 10,
                                          ),
                                          alignment: Alignment.center,
                                          decoration: BoxDecoration(
                                            color: _isMale
                                                ? AppColors.primaryBrandNavy
                                                : AppColors.surfaceContainerLow,
                                            borderRadius:
                                                BorderRadius.circular(10),
                                          ),
                                          child: Text(
                                            '♂ ذكر',
                                            style: AppTypography.labelBadgeSm
                                                .copyWith(
                                              fontWeight: FontWeight.w700,
                                              color: _isMale
                                                  ? Colors.white
                                                  : AppColors.textPrimaryInk,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: GestureDetector(
                                      onTap: () =>
                                          setState(() => _isMale = false),
                                      child: ConstrainedBox(
                                        constraints:
                                            const BoxConstraints(minHeight: 50),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 10,
                                          ),
                                          alignment: Alignment.center,
                                          decoration: BoxDecoration(
                                            color: !_isMale
                                                ? AppColors.primaryBrandNavy
                                                : AppColors.surfaceContainerLow,
                                            borderRadius:
                                                BorderRadius.circular(10),
                                          ),
                                          child: Text(
                                            '♀ أنثى',
                                            style: AppTypography.labelBadgeSm
                                                .copyWith(
                                              fontWeight: FontWeight.w700,
                                              color: !_isMale
                                                  ? Colors.white
                                                  : AppColors.textPrimaryInk,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Card 2: Professional Details
                _SectionCard(
                  title: 'المعلومات المهنية',
                  iconSvg:
                      'assets/illustrations/m2/s33_docreg_imgVariant44_ad6db.svg',
                  iconBg: AppColors.softBlueContainer,
                  children: [
                    _SubLabel('التخصص المهني'),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<String>(
                      initialValue: _selectedSpecialty,
                      isExpanded: true,
                      items: _specialties
                          .map(
                            (sp) => DropdownMenuItem(
                              value: sp,
                              child: Text(sp, style: AppTypography.bodyDefaultMd),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _selectedSpecialty = v);
                      },
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'يمكنك لاحقاً إضافة تخصصاتك الفرعية وتراخيص المزاولة',
                      style: AppTypography.captionNavXs,
                    ),
                    const SizedBox(height: 14),
                    _SubLabel('الجامعة / جهة التخرج'),
                    const SizedBox(height: 6),
                    TextField(controller: _univCtrl),
                    const SizedBox(height: 12),
                    _SubLabel('المستشفى أو العيادة (اختياري)'),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _clinicCtrl,
                      decoration: const InputDecoration(
                        hintText: 'مثال: مركز القصر العيني لطب المسنين',
                      ),
                    ),
                    const SizedBox(height: 12),
                    _SubLabel('رقم قيد / ترخيص نقابة الأطباء (اختياري)'),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _licenseCtrl,
                      textDirection: TextDirection.ltr,
                      decoration: const InputDecoration(
                        hintText: 'EMS-XXXXX',
                        hintTextDirection: TextDirection.ltr,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Card 3: Academic Qualification Proof (Mandatory)
                _SectionCard(
                  title: 'إثبات المؤهل العلمي',
                  iconSvg:
                      'assets/illustrations/m2/s33_docreg_imgVariant47_3e5c7.svg',
                  iconBg: AppColors.softAmberBadge,
                  trailingBadge: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.softBlueContainer,
                      borderRadius: BorderRadius.circular(9999),
                    ),
                    child: Text(
                      'إلزامي للتحقق',
                      style: AppTypography.captionNavXs.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryBrandNavy,
                      ),
                    ),
                  ),
                  children: [
                    Text(
                      'ارفع صورة واضحة أو ملف PDF لشهادة التخرج الجامعية أو تصريح مزاولة المهنة.',
                      style: AppTypography.bodyDefaultMd.copyWith(fontSize: 14),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _uploadedDocName ??
                                      'لم يتم اختيار ملف شهادة أو ترخيص بعد',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.labelBadgeSm.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: _uploadedDocName != null
                                        ? AppColors.textPrimaryInk
                                        : AppColors.textMutedCaption,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  _uploadedDocName != null
                                      ? 'الملف جاهز للإرسال مع طلب الاعتماد'
                                      : 'مطلوب قبل إرسال الطلب',
                                  style: AppTypography.captionNavXs.copyWith(
                                    color: AppColors.interactiveMedicalBlue,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: _pickVerificationCertificate,
                            icon: const Icon(
                              Icons.upload_file_rounded,
                              color: AppColors.interactiveMedicalBlue,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: _pickVerificationCertificate,
                      icon: const Icon(Icons.cloud_upload_outlined),
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('اختيار ملف الشهادة أو الترخيص (PDF/صورة)'),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'الصيغ المقبولة: PDF، JPG، PNG • الحد الأقصى: 10 ميجابايت',
                      textAlign: TextAlign.center,
                      style: AppTypography.captionNavXs,
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Card 4: Contact & Security
                _SectionCard(
                  title: 'بيانات الاتصال والأمان',
                  iconSvg:
                      'assets/illustrations/m2/s33_docreg_imgVariant53_e046a.svg',
                  iconBg: AppColors.surfaceContainerLow,
                  children: [
                    _SubLabel('رقم الهاتف المحمول (+20 🇪🇬) — مطلوب'),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _phoneCtrl,
                      keyboardType: TextInputType.phone,
                      textDirection: TextDirection.ltr,
                      decoration: const InputDecoration(
                        hintText: '+20 10 XXXX XXXX',
                        hintTextDirection: TextDirection.ltr,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _SubLabel('البريد الإلكتروني المهني (اختياري)'),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      textDirection: TextDirection.ltr,
                      decoration: const InputDecoration(
                        hintText: 'dr.name@sanad.health',
                        hintTextDirection: TextDirection.ltr,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _SubLabel('كلمة المرور'),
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
                    const SizedBox(height: 12),
                    _SubLabel('تأكيد كلمة المرور'),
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
                const SizedBox(height: 18),

                // Submit CTA
                Material(
                  color: AppColors.primaryBrandNavy,
                  borderRadius: BorderRadius.circular(9999),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(9999),
                    onTap: isSubmitting
                        ? null
                        : () {
                            final name = _nameCtrl.text.trim();
                            final univ = _univCtrl.text.trim();
                            final contact = _phoneCtrl.text.trim();
                            final phoneE164 =
                                AuthSessionBloc.normalizeEgyptPhoneE164(
                                    contact);
                            final age = int.tryParse(_ageCtrl.text.trim());
                            if (name.length < 3 ||
                                univ.length < 3 ||
                                !RegExp(r'^\+201[0125]\d{8}$')
                                    .hasMatch(phoneE164) ||
                                age == null ||
                                age < 24 ||
                                age > 95) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'يرجى استيفاء الاسم والجامعة والعمر (24+) ورقم هاتف مصري صحيح (+20 1X XXXX XXXX).',
                                  ),
                                ),
                              );
                              return;
                            }
                            if (_uploadedDocName == null ||
                                _uploadedDocName!.isEmpty ||
                                _uploadedDocPath == null ||
                                _uploadedDocPath!.isEmpty) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'يرجى إرفاق شهادة التخرج أو ترخيص نقابة الأطباء أولاً.',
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
                            final emailOpt = _emailCtrl.text.trim();
                            if (emailOpt.isNotEmpty &&
                                !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                                    .hasMatch(emailOpt)) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('صيغة البريد الإلكتروني غير صحيحة.'),
                                ),
                              );
                              return;
                            }
                            final clinicOpt = _clinicCtrl.text.trim();
                            final licenseOpt = _licenseCtrl.text.trim();
                            context.read<AuthSessionBloc>().add(
                                  AuthRegistrationSubmitted(
                                    role: SanadUserRole.doctor,
                                    fullName: name,
                                    contactIdentifier: phoneE164,
                                    email: emailOpt.isEmpty ? null : emailOpt,
                                    password: _pwdCtrl.text,
                                    confirmPassword: _confirmCtrl.text,
                                    ageYears: age,
                                    gender: _isMale ? 'MALE' : 'FEMALE',
                                    specialty: _selectedSpecialty,
                                    university: univ,
                                    hospitalName:
                                        clinicOpt.isEmpty ? null : clinicOpt,
                                    licenseNumber:
                                        licenseOpt.isEmpty ? null : licenseOpt,
                                    uploadedDocumentName: _uploadedDocName,
                                    certificateFilePath: _uploadedDocPath,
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
                                    ? 'جارٍ إرسال الطلب...'
                                    : 'إرسال طلب التسجيل',
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.bodyEmphasizedLg.copyWith(
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            SvgPicture.asset(
                              'assets/illustrations/m2/s33_docreg_imgVariant32_677e4.svg',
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

class _SectionCard extends StatelessWidget {
  final String title;
  final String iconSvg;
  final Color iconBg;
  final Widget? trailingBadge;
  final List<Widget> children;

  const _SectionCard({
    required this.title,
    required this.iconSvg,
    required this.iconBg,
    this.trailingBadge,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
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
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: iconBg,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: SvgPicture.asset(iconSvg, width: 18, height: 18),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: AppTypography.titleSectionSm.copyWith(
                    fontSize: 17,
                    color: AppColors.primaryBrandNavy,
                  ),
                ),
              ),
              if (trailingBadge != null) trailingBadge!,
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }
}

class _SubLabel extends StatelessWidget {
  final String text;
  const _SubLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: AppTypography.labelBadgeSm.copyWith(
        fontWeight: FontWeight.w700,
        color: AppColors.primaryBrandNavy,
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_dimensions.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/widgets/sanad_widgets.dart';
import '../../../auth_and_registration/presentation/bloc/auth_session_bloc.dart';
import '../bloc/profile_settings_bloc.dart';

/// Screen 10 — Edit Personal Profile (`تعديل الملف الشخصي` — Figma Node `2001:4317`).
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _emailController;
  late final TextEditingController _bloodTypeController;
  late final TextEditingController _addressController;
  late final TextEditingController _emergencyNameController;
  late final TextEditingController _emergencyPhoneController;
  late int _selectedAvatarColorIdx;

  static const List<(Color, String)> _avatarPalettes = [
    (AppColors.softBlueContainer, 'أزرق سَنَد'),
    (AppColors.warmCreamSurface, 'ذهبي دافئ'),
    (AppColors.softGreenContainer, 'أخضر هادئ'),
    (AppColors.softRoseContainer, 'وردي واضح'),
  ];

  @override
  void initState() {
    super.initState();
    final st = context.read<ProfileSettingsBloc>().state;
    _nameController = TextEditingController(text: st.fullNameAr);
    _phoneController = TextEditingController(text: st.phone);
    _emailController = TextEditingController(text: st.email);
    _bloodTypeController = TextEditingController(text: st.bloodType);
    _addressController = TextEditingController(text: st.addressAr);
    _emergencyNameController =
        TextEditingController(text: st.emergencyContactName);
    _emergencyPhoneController =
        TextEditingController(text: st.emergencyContactPhone);
    _selectedAvatarColorIdx =
        st.avatarColorIndex.clamp(0, _avatarPalettes.length - 1);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _bloodTypeController.dispose();
    _addressController.dispose();
    _emergencyNameController.dispose();
    _emergencyPhoneController.dispose();
    super.dispose();
  }

  void _openAvatarPicker() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.cardSurfaceWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('اختر لون الصورة الرمزية', style: AppTypography.titlePageMd),
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (int i = 0; i < _avatarPalettes.length; i++)
                    ChoiceChip(
                      avatar: CircleAvatar(
                        backgroundColor: _avatarPalettes[i].$1,
                        radius: 10,
                      ),
                      label: Text(_avatarPalettes[i].$2),
                      selected: _selectedAvatarColorIdx == i,
                      onSelected: (_) {
                        setState(() => _selectedAvatarColorIdx = i);
                        Navigator.of(sheetCtx).pop();
                      },
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  void _saveProfile() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    context.read<ProfileSettingsBloc>().add(
          ProfileInfoSaved(
            fullNameAr: _nameController.text.trim(),
            phone: _phoneController.text.trim(),
            email: _emailController.text.trim(),
            bloodType: _bloodTypeController.text.trim().toUpperCase(),
            addressAr: _addressController.text.trim(),
            emergencyContactName: _emergencyNameController.text.trim(),
            emergencyContactPhone: _emergencyPhoneController.text.trim(),
            avatarColorIndex: _selectedAvatarColorIdx,
          ),
        );
  }

  @override
  Widget build(BuildContext context) {
    final avatarBg = _avatarPalettes[_selectedAvatarColorIdx].$1;

    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      body: SafeArea(
        child: Column(
          children: [
            const SanadSubScreenHeader(title: 'تعديل الملف الشخصي'),
            Expanded(
              child: BlocConsumer<ProfileSettingsBloc, ProfileSettingsState>(
                listenWhen: (p, c) =>
                    p.feedbackNonce != c.feedbackNonce &&
                    c.lastFeedbackAr != null,
                listener: (context, st) {
                  final msg = st.lastFeedbackAr!;
                  final ok = msg.contains('تم حفظ');
                  if (ok) {
                    try {
                      context.read<AuthSessionBloc>().add(
                            AuthUserProfileSynced(
                              fullNameAr: st.fullNameAr,
                              phoneE164: st.phone.isNotEmpty ? st.phone : null,
                            ),
                          );
                    } catch (_) {}
                  }
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      SnackBar(
                        content: Text(msg),
                        backgroundColor: ok
                            ? AppColors.onGreenDark
                            : AppColors.emergencyCrimson,
                      ),
                    );
                  if (ok && context.canPop()) context.pop();
                },
                builder: (context, st) => Form(
                  key: _formKey,
                  child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    AppDimensions.pageHorizontalMargin,
                    8,
                    AppDimensions.pageHorizontalMargin,
                    32,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(18),
                          onTap: _openAvatarPicker,
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: Column(
                              children: [
                                Container(
                                  width: 84,
                                  height: 84,
                                  decoration: BoxDecoration(
                                    color: avatarBg,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: AppColors.primaryBrandNavy,
                                      width: 2,
                                    ),
                                  ),
                                  child: const Icon(
                                    Icons.camera_alt_rounded,
                                    color: AppColors.primaryBrandNavy,
                                    size: 34,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'تغيير الصورة الشخصية',
                                  style: AppTypography.labelBadgeSm.copyWith(
                                    color: AppColors.interactiveMedicalBlue,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppColors.cardSurfaceWhite,
                          borderRadius: BorderRadius.circular(
                            AppDimensions.radiusCard,
                          ),
                          border: Border.all(color: AppColors.dividerHairline),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'الاسم الكامل',
                              style: AppTypography.labelBadgeSm,
                            ),
                            const SizedBox(height: 6),
                            TextFormField(
                              controller: _nameController,
                              validator: (v) =>
                                  (v == null || v.trim().length < 3)
                                      ? 'يرجى إدخال الاسم الكامل بشكل صحيح'
                                      : null,
                            ),
                            const SizedBox(height: 14),
                            Text(
                              'رقم الهاتف الموثق (+20)',
                              style: AppTypography.labelBadgeSm,
                            ),
                            const SizedBox(height: 6),
                            TextFormField(
                              controller: _phoneController,
                              readOnly: true,
                              keyboardType: TextInputType.phone,
                              decoration: const InputDecoration(
                                helperText:
                                    'رقم الهاتف موثق عبر رمز التحقق ولا يتغير من هذا النموذج.',
                              ),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              'البريد الإلكتروني',
                              style: AppTypography.labelBadgeSm,
                            ),
                            const SizedBox(height: 6),
                            TextFormField(
                              controller: _emailController,
                              keyboardType: TextInputType.emailAddress,
                              validator: (v) {
                                final s = (v ?? '').trim();
                                if (s.isNotEmpty &&
                                    !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                                        .hasMatch(s)) {
                                  return 'صيغة البريد الإلكتروني غير صحيحة';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 14),
                            Text(
                              'فصيلة الدم (اختياري)',
                              style: AppTypography.labelBadgeSm,
                            ),
                            const SizedBox(height: 6),
                            TextFormField(
                              controller: _bloodTypeController,
                              decoration: const InputDecoration(
                                hintText: 'مثال: O+ أو A+',
                              ),
                              validator: (v) {
                                final s = (v ?? '').trim().toUpperCase();
                                if (s.isNotEmpty &&
                                    !RegExp(r'^(A|B|AB|O)[+-]$').hasMatch(s)) {
                                  return 'أدخل فصيلة دم صحيحة مثل O+ أو AB-';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 14),
                            Text(
                              'العنوان للطوارئ (اختياري)',
                              style: AppTypography.labelBadgeSm,
                            ),
                            const SizedBox(height: 6),
                            TextFormField(
                              controller: _addressController,
                              decoration: const InputDecoration(
                                hintText: 'الشارع / المنطقة / المحافظة',
                              ),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              'اسم جهة الاتصال للطوارئ (اختياري)',
                              style: AppTypography.labelBadgeSm,
                            ),
                            const SizedBox(height: 6),
                            TextFormField(
                              controller: _emergencyNameController,
                              decoration: const InputDecoration(
                                hintText: 'الاسم الكامل لقريب أو جار',
                              ),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              'هاتف جهة الاتصال للطوارئ (اختياري)',
                              style: AppTypography.labelBadgeSm,
                            ),
                            const SizedBox(height: 6),
                            TextFormField(
                              controller: _emergencyPhoneController,
                              keyboardType: TextInputType.phone,
                              decoration: const InputDecoration(
                                hintText: '+20 10...',
                              ),
                              validator: (v) {
                                final s = (v ?? '').trim();
                                if (s.isNotEmpty &&
                                    !RegExp(r'^[+0-9٠-٩\s-]{8,16}$')
                                        .hasMatch(s)) {
                                  return 'أدخل رقم هاتف طوارئ صحيح';
                                }
                                return null;
                              },
                            ),
                            if (st.birthDateAr.isNotEmpty ||
                                st.ageYears > 0) ...[
                              const SizedBox(height: 14),
                              Text(
                                [
                                  if (st.birthDateAr.isNotEmpty)
                                    'تاريخ الميلاد: ${st.birthDateAr}',
                                  if (st.ageYears > 0)
                                    '(العمر: ${st.ageYears} عاماً)',
                                ].join(' '),
                                style: AppTypography.captionNavXs,
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),
                      SanadPrimaryButton(
                        label: st.isLoading
                            ? 'جاري الحفظ والمزامنة...'
                            : 'حفظ التعديلات',
                        isLoading: st.isLoading,
                        leadingIcon: Icons.check_rounded,
                        onPressed: st.isLoading ? null : _saveProfile,
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton(
                        onPressed: () {
                          if (context.canPop()) context.pop();
                        },
                        child: const Text('إلغاء والعودة'),
                      ),
                    ],
                  ),
                ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

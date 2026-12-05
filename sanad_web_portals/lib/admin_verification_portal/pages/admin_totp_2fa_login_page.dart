import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/web_portal_session.dart';

enum PortalLoginTab { admin, pharmacy }

/// Authenticated Gate for BOTH Admin TOTP 2FA (`amr: ["pwd", "totp"]`) AND Certified Pharmacy Login.
/// Zero pre-filled credentials and zero unauthenticated bypasses.
class AdminTotp2faLoginPage extends StatefulWidget {
  final WebPortalSession session;
  final PortalLoginTab initialPortalTab;
  final VoidCallback onAuthenticatedAdmin;
  final VoidCallback onAuthenticatedPharmacy;

  const AdminTotp2faLoginPage({
    super.key,
    required this.session,
    this.initialPortalTab = PortalLoginTab.admin,
    required this.onAuthenticatedAdmin,
    required this.onAuthenticatedPharmacy,
  });

  @override
  State<AdminTotp2faLoginPage> createState() => _AdminTotp2faLoginPageState();
}

class _AdminTotp2faLoginPageState extends State<AdminTotp2faLoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _totpCtrl = TextEditingController();
  late PortalLoginTab _activeTab = widget.initialPortalTab;
  bool _obscurePassword = true;
  bool _submitting = false;
  String? _errorBanner;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _totpCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _errorBanner = null);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _submitting = true);
    String? err;
    if (_activeTab == PortalLoginTab.admin) {
      err = await widget.session.authenticateAdmin(
        email: _emailCtrl.text,
        password: _passwordCtrl.text,
        totpCode: _totpCtrl.text,
      );
    } else {
      err = await widget.session.authenticatePharmacy(
        email: _emailCtrl.text,
        password: _passwordCtrl.text,
      );
    }
    if (!mounted) return;
    setState(() => _submitting = false);

    if (err != null) {
      setState(() => _errorBanner = err);
      return;
    }

    if (_activeTab == PortalLoginTab.admin) {
      widget.onAuthenticatedAdmin();
    } else {
      widget.onAuthenticatedPharmacy();
    }
  }

  Future<void> _openTotpSetupDialog() async {
    final res = await widget.session.setupAdminTotpForAccount(
      email: _emailCtrl.text,
      password: _passwordCtrl.text,
    );
    if (!mounted) return;
    if (res.error != null || (res.secretBase32?.isEmpty ?? true)) {
      setState(() => _errorBanner = res.error ?? 'تعذر استخراج مفتاح TOTP.');
      return;
    }
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تفعيل المصادقة الثنائية (TOTP)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'أضف المفتاح التالي في تطبيق Authenticator ثم أدخل الرمز المكون من 6 أرقام لتسجيل الدخول:',
            ),
            const SizedBox(height: 12),
            SelectableText(
              res.secretBase32!,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 16,
                letterSpacing: 1.5,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: res.secretBase32!));
              Navigator.of(ctx).pop();
            },
            child: const Text('نسخ المفتاح وإغلاق'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = _activeTab == PortalLoginTab.admin;
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFFE5E7EB)),
              ),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(
                          isAdmin
                              ? Icons.admin_panel_settings_rounded
                              : Icons.local_pharmacy_rounded,
                          color: const Color(0xFF00254E),
                          size: 32,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            isAdmin
                                ? 'بوابة إدارة سَنَد الطبية (TOTP 2FA)'
                                : 'بوابة الصيدلية المعتمدة',
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF00254E),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    SegmentedButton<PortalLoginTab>(
                      segments: const [
                        ButtonSegment(
                          value: PortalLoginTab.admin,
                          icon: Icon(Icons.verified_user_rounded),
                          label: Text('الإدارة الطبية (2FA)'),
                        ),
                        ButtonSegment(
                          value: PortalLoginTab.pharmacy,
                          icon: Icon(Icons.local_pharmacy_rounded),
                          label: Text('الصيدلية المعتمدة'),
                        ),
                      ],
                      selected: {_activeTab},
                      onSelectionChanged: (sel) {
                        setState(() {
                          _activeTab = sel.first;
                          _errorBanner = null;
                          _totpCtrl.clear();
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    Text(
                      isAdmin
                          ? 'يتطلب الوصول إلى شاشة اعتماد الأطباء والصيدليات تحققاً ثنائياً متغيراً كل 30 ثانية (amr: ["pwd", "totp"]).'
                          : 'يرجى تسجيل الدخول بحساب الصيدلية المعتمد لإدارة طلبات إعادة صرف الأدوية (شاشة 47).',
                      style: const TextStyle(
                        color: Color(0xFF43474F),
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(height: 18),
                    if (_errorBanner != null) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFE5E5),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFBA1A1A)),
                        ),
                        child: Text(
                          _errorBanner!,
                          style: const TextStyle(
                            color: Color(0xFFBA1A1A),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
                    TextFormField(
                      key: const Key('portal_email_field'),
                      controller: _emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      decoration: InputDecoration(
                        labelText: isAdmin
                            ? 'البريد الوظيفي للمراجع الطبي'
                            : 'البريد الإلكتروني للصيدلية',
                        hintText: isAdmin
                            ? 'name@organization.eg'
                            : 'pharmacy@organization.eg',
                        border: const OutlineInputBorder(),
                      ),
                      validator: (v) {
                        final txt = (v ?? '').trim();
                        if (txt.isEmpty || !txt.contains('@')) {
                          return 'يرجى إدخال بريد إلكتروني صحيح';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      key: const Key('portal_password_field'),
                      controller: _passwordCtrl,
                      obscureText: _obscurePassword,
                      decoration: InputDecoration(
                        labelText: 'كلمة المرور',
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          onPressed: () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_rounded
                                : Icons.visibility_off_rounded,
                          ),
                        ),
                      ),
                      validator: (v) {
                        if ((v ?? '').length < 8) {
                          return 'كلمة المرور يجب أن لا تقل عن 8 أحرف';
                        }
                        return null;
                      },
                    ),
                    if (isAdmin) ...[
                      const SizedBox(height: 14),
                      TextFormField(
                        key: const Key('portal_totp_field'),
                        controller: _totpCtrl,
                        maxLength: 6,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: const InputDecoration(
                          labelText: 'رمز المصادقة الثنائية (TOTP — 6 أرقام)',
                          border: OutlineInputBorder(),
                          prefixIcon: Icon(Icons.security_rounded),
                        ),
                        validator: (v) {
                          final txt = (v ?? '').trim();
                          if (!RegExp(r'^\d{6}$').hasMatch(txt)) {
                            return 'يرجى إدخال رمز TOTP صحيح مكون من 6 أرقام';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 6),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TextButton.icon(
                          onPressed: _submitting ? null : _openTotpSetupDialog,
                          icon: const Icon(Icons.key_rounded, size: 18),
                          label: const Text('تفعيل مفتاح TOTP لأول مرة'),
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    ElevatedButton.icon(
                      key: const Key('portal_login_submit_btn'),
                      onPressed: _submitting ? null : _submit,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF00254E),
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(52),
                      ),
                      icon: _submitting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Icon(
                              isAdmin
                                  ? Icons.verified_user_rounded
                                  : Icons.login_rounded,
                            ),
                      label: Text(
                        isAdmin
                            ? 'تحقق ودخول لوحة اعتماد الأطباء والصيدليات'
                            : 'دخول بوابة الصيدلية المعتمدة',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

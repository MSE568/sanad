import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../core/web_portal_session.dart';

class _VerificationApplicant {
  final String id;
  final String applicantType; // DOCTOR | PHARMACY
  final String fullNameAr;
  final String subtitleAr;
  final String institutionAr;
  final String phoneE164;
  String licenseNumber;
  final String documentFileName;
  final String? previewUrl;
  String status; // PENDING_AUDIT | APPROVED | REJECTED
  String? rejectionReasonAr;

  _VerificationApplicant({
    required this.id,
    required this.applicantType,
    required this.fullNameAr,
    required this.subtitleAr,
    required this.institutionAr,
    required this.phoneE164,
    required this.licenseNumber,
    required this.documentFileName,
    this.previewUrl,
    this.status = 'PENDING_AUDIT',
  });

  factory _VerificationApplicant.fromJson(
    Map<String, dynamic> j,
    String applicantType,
  ) {
    final isPharmacy = applicantType == 'PHARMACY';
    final id = (j['doctor_id'] ?? j['pharmacy_id'] ?? j['id'] ?? '').toString();
    final lic = (j['syndicate_license_number'] ??
            j['eda_license_number'] ??
            '')
        .toString();
    final s3Key = (j['certificate_file_s3_key'] ?? '').toString();
    final docName = s3Key.isNotEmpty
        ? s3Key.split('/').last
        : (isPharmacy ? 'ترخيص وزارة الصحة ($lic)' : 'مستند التوثيق المهني');
    return _VerificationApplicant(
      id: id,
      applicantType: applicantType,
      fullNameAr: (j['full_name_ar'] ?? '').toString(),
      subtitleAr: isPharmacy
          ? (j['supports_home_delivery'] == true
              ? 'صيدلية تدعم التوصيل المنزلي'
              : 'صيدلية مجتمعية')
          : 'التخصص: ${(j['specialty_title'] ?? '').toString()}',
      institutionAr: isPharmacy
          ? 'العنوان: ${(j['district_address_ar'] ?? '').toString()}'
          : 'جهة التخرج: ${(j['university_graduation'] ?? '').toString()}',
      phoneE164: (j['phone_e164'] ?? '').toString(),
      licenseNumber: lic,
      documentFileName: docName,
      previewUrl: j['certificate_preview_url']?.toString(),
      status: (j['verification_status'] ?? 'PENDING_AUDIT').toString(),
    );
  }
}

/// Screen 41 — Live Web Admin Doctor & Pharmacy Verification Portal.
class AdminDoctorCertificatesReviewPage extends StatefulWidget {
  final WebPortalSession session;

  const AdminDoctorCertificatesReviewPage({
    super.key,
    required this.session,
  });

  @override
  State<AdminDoctorCertificatesReviewPage> createState() =>
      _AdminDoctorCertificatesReviewPageState();
}

class _AdminDoctorCertificatesReviewPageState
    extends State<AdminDoctorCertificatesReviewPage> {
  final List<_VerificationApplicant> _applicants = [];
  String _activeFilter = 'DOCTOR'; // DOCTOR | PHARMACY
  String _searchQuery = '';
  int _currentPage = 0;
  static const int _pageSize = 10;
  String _selectedId = '';
  bool _isLoading = true;
  String? _loadError;
  final TextEditingController _syndicateCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadPending();
  }

  Future<void> _loadPending() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final rows = await widget.session.fetchPendingVerifications(_activeFilter);
      final parsed = rows
          .map((j) => _VerificationApplicant.fromJson(j, _activeFilter))
          .where((a) => a.id.isNotEmpty)
          .toList();
      if (!mounted) return;
      setState(() {
        _applicants
          ..removeWhere((e) => e.applicantType == _activeFilter)
          ..addAll(parsed);
        final filtered = _filteredApplicants;
        if (filtered.isNotEmpty) {
          final current = filtered.where((e) => e.id == _selectedId).firstOrNull;
          final target = current ?? filtered.first;
          _selectedId = target.id;
          _syndicateCtrl.text = target.licenseNumber;
        } else {
          _selectedId = '';
          _syndicateCtrl.clear();
        }
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = 'تعذر تحميل قائمة الطلبات من الخادم: $e';
      });
    }
  }

  _VerificationApplicant? get _selected {
    final filtered = _filteredApplicants;
    if (filtered.isEmpty) return null;
    return filtered.where((a) => a.id == _selectedId).firstOrNull ??
        filtered.first;
  }

  List<_VerificationApplicant> get _filteredApplicants {
    final q = _searchQuery.trim().toLowerCase();
    return _applicants.where((a) {
      if (a.applicantType != _activeFilter) return false;
      if (q.isEmpty) return true;
      return a.fullNameAr.toLowerCase().contains(q) ||
          a.licenseNumber.toLowerCase().contains(q) ||
          a.phoneE164.toLowerCase().contains(q);
    }).toList();
  }

  @override
  void dispose() {
    _syndicateCtrl.dispose();
    super.dispose();
  }

  void _selectApplicant(_VerificationApplicant app) {
    setState(() {
      _selectedId = app.id;
      _syndicateCtrl.text = app.licenseNumber;
    });
  }

  Future<void> _approveSelected() async {
    final target = _selected;
    if (target == null) return;
    if (_syndicateCtrl.text.trim().length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('يرجى إدخال رقم القيد/الترخيص الصحيح أولاً.')),
      );
      return;
    }
    target.licenseNumber = _syndicateCtrl.text.trim();
    final ok = await widget.session.submitVerificationDecision(
      applicantId: target.id,
      applicantType: target.applicantType,
      decision: 'APPROVED',
      licenseNumber: target.licenseNumber,
    );
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.session.lastError ??
                'فشل إرسال قرار الاعتماد للخادم — تحقق من الاتصال.',
          ),
          backgroundColor: const Color(0xFFBA1A1A),
        ),
      );
      return;
    }
    setState(() {
      target.status = 'APPROVED';
      target.rejectionReasonAr = null;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('تم اعتماد وتفعيل حساب (${target.fullNameAr}) بنجاح.')),
    );
  }

  Future<void> _promptAndRejectSelected() async {
    final target = _selected;
    if (target == null) return;
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => const _RejectionReasonDialog(),
    );
    if (reason == null || !mounted) return;

    final updatedLicense = _syndicateCtrl.text.trim();
    if (updatedLicense.isNotEmpty) {
      target.licenseNumber = updatedLicense;
    }
    final ok = await widget.session.submitVerificationDecision(
      applicantId: target.id,
      applicantType: target.applicantType,
      decision: 'REJECTED',
      rejectionReasonAr: reason,
      licenseNumber: target.licenseNumber,
    );
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(widget.session.lastError ?? 'فشل إرسال قرار الرفض للخادم.'),
          backgroundColor: const Color(0xFFBA1A1A),
        ),
      );
      return;
    }
    setState(() {
      target.status = 'REJECTED';
      target.rejectionReasonAr = reason;
    });
  }

  void _openCertificatePreviewModal() {
    final target = _selected;
    if (target == null) return;
    final url = target.previewUrl;
    final isImage = url != null &&
        RegExp(r'\.(png|jpe?g|webp)(\?|$)', caseSensitive: false).hasMatch(url);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.picture_as_pdf_rounded, color: Color(0xFFBA1A1A)),
            const SizedBox(width: 8),
            Expanded(child: Text(target.documentFileName)),
          ],
        ),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: const Color(0xFFF7F9FB),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFC3C6D0)),
                ),
                child: Column(
                  children: [
                    if (isImage)
                      Image.network(
                        url,
                        height: 240,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => const Icon(
                          Icons.broken_image_rounded,
                          size: 56,
                        ),
                      )
                    else
                      const Icon(
                        Icons.verified_rounded,
                        size: 56,
                        color: Color(0xFF00254E),
                      ),
                    const SizedBox(height: 12),
                    Text(
                      target.fullNameAr,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    Text('رقم القيد/الترخيص: ${target.licenseNumber}'),
                    Text(target.institutionAr),
                    const SizedBox(height: 10),
                    if (url != null && url.isNotEmpty)
                      SelectableText(
                        url,
                        style: const TextStyle(fontSize: 11, color: Color(0xFF2060A3)),
                      )
                    else
                      const Chip(label: Text('لم يرفع المتقدم مرفق صورة بعد')),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('إغلاق المعاينة'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visibleList = _filteredApplicants;
    final active = _selected;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF00254E),
        foregroundColor: Colors.white,
        title: const Text('لوحة الإدارة الطبية — اعتماد الأطباء والصيدليات'),
        actions: [
          IconButton(
            tooltip: 'تحديث القائمة',
            onPressed: _loadPending,
            icon: const Icon(Icons.refresh_rounded),
          ),
          TextButton.icon(
            onPressed: () => context.go('/admin/sos-monitor'),
            icon: const Icon(Icons.emergency_rounded, color: Color(0xFFF0BF56)),
            label: const Text(
              'مراقب الطوارئ والدعم',
              style: TextStyle(color: Colors.white),
            ),
          ),
          TextButton.icon(
            key: const Key('admin_logout_btn'),
            onPressed: () {
              widget.session.logout();
              context.go('/admin/login');
            },
            icon: const Icon(Icons.logout_rounded, color: Color(0xFFF0BF56)),
            label: const Text(
              'تسجيل الخروج',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 900;

          return SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(
                      value: 'DOCTOR',
                      icon: Icon(Icons.medical_information_rounded),
                      label: Text('طلبات اعتماد الأطباء'),
                    ),
                    ButtonSegment(
                      value: 'PHARMACY',
                      icon: Icon(Icons.local_pharmacy_rounded),
                      label: Text('طلبات اعتماد الصيدليات'),
                    ),
                  ],
                  selected: {_activeFilter},
                  onSelectionChanged: (sel) {
                    setState(() {
                      _activeFilter = sel.first;
                      _currentPage = 0;
                    });
                    _loadPending();
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search_rounded),
                    hintText: 'ابحث بالاسم أو رقم القيد/الترخيص أو الهاتف...',
                    border: OutlineInputBorder(),
                    filled: true,
                    fillColor: Colors.white,
                  ),
                  onChanged: (v) => setState(() {
                    _searchQuery = v;
                    _currentPage = 0;
                  }),
                ),
                const SizedBox(height: 18),
                if (_isLoading)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.all(48),
                      child: CircularProgressIndicator(),
                    ),
                  )
                else if (_loadError != null)
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFE5E5),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(_loadError!),
                  )
                else if (active == null)
                  Container(
                    padding: const EdgeInsets.all(28),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: const Color(0xFFE5E7EB)),
                    ),
                    child: const Text(
                      'لا توجد طلبات معلقة للمراجعة في هذا التصنيف حالياً.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                  )
                else if (isWide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 280,
                        child: _buildQueuePane(visibleList, active),
                      ),
                      const SizedBox(width: 18),
                      Expanded(child: _buildDetailsPane(active)),
                      const SizedBox(width: 18),
                      Expanded(child: _buildPresignedCertificatePreviewPane(active)),
                    ],
                  )
                else
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildQueuePane(visibleList, active),
                      const SizedBox(height: 16),
                      _buildDetailsPane(active),
                      const SizedBox(height: 16),
                      _buildPresignedCertificatePreviewPane(active),
                    ],
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildQueuePane(
    List<_VerificationApplicant> items,
    _VerificationApplicant selected,
  ) {
    final totalPages = (items.length / _pageSize).ceil().clamp(1, 9999);
    final safePage = _currentPage.clamp(0, totalPages - 1);
    final start = safePage * _pageSize;
    final end = (start + _pageSize).clamp(0, items.length);
    final pageItems = items.sublist(start, end);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'قائمة الطلبات (${items.length})',
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              color: Color(0xFF00254E),
            ),
          ),
          const Divider(height: 18),
          for (final item in pageItems)
            Card(
              color: item.id == selected.id
                  ? const Color(0xFFEAF2FF)
                  : Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color: item.id == selected.id
                      ? const Color(0xFF00254E)
                      : const Color(0xFFE5E7EB),
                ),
              ),
              child: ListTile(
                title: Text(
                  item.fullNameAr,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text('${item.licenseNumber} • ${item.status}'),
                onTap: () => _selectApplicant(item),
              ),
            ),
          if (totalPages > 1) ...[
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TextButton(
                  onPressed: safePage > 0
                      ? () => setState(() => _currentPage = safePage - 1)
                      : null,
                  child: const Text('السابق'),
                ),
                Text('صفحة ${safePage + 1} / $totalPages'),
                TextButton(
                  onPressed: safePage + 1 < totalPages
                      ? () => setState(() => _currentPage = safePage + 1)
                      : null,
                  child: const Text('التالي'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDetailsPane(_VerificationApplicant active) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 8,
            runSpacing: 6,
            children: [
              const Text(
                'تفاصيل طلب التدقيق',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF00254E),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFD1FAE5),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  'جلسة محمية amr: pwd+totp',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF065F46),
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 24),
          Text(
            active.fullNameAr,
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(active.subtitleAr),
          Text(active.institutionAr),
          Text('الهاتف المصري الموثق: ${active.phoneE164}'),
          const SizedBox(height: 16),
          TextFormField(
            controller: _syndicateCtrl,
            decoration: const InputDecoration(
              labelText: 'رقم القيد/الترخيص الموثق من الوثيقة',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'الحالة الحالية للطلب: ${active.status}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          if (active.rejectionReasonAr != null) ...[
            const SizedBox(height: 6),
            Text(
              'سبب الرفض المسجل: ${active.rejectionReasonAr}',
              style: const TextStyle(
                color: Color(0xFFBA1A1A),
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 14),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            children: [
              ElevatedButton.icon(
                key: const Key('admin_approve_btn'),
                onPressed: _approveSelected,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                ),
                icon: const Icon(Icons.check_rounded),
                label: const Text('✓ اعتماد وتفعيل الحساب'),
              ),
              OutlinedButton.icon(
                key: const Key('admin_reject_btn'),
                onPressed: _promptAndRejectSelected,
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFBA1A1A),
                  side: const BorderSide(color: Color(0xFFBA1A1A)),
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                ),
                icon: const Icon(Icons.close_rounded),
                label: const Text('✕ رفض مع توضيح السبب'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPresignedCertificatePreviewPane(_VerificationApplicant active) {
    final url = active.previewUrl;
    final hasUrl = url != null && url.isNotEmpty;
    final isImage = hasUrl &&
        RegExp(r'\.(png|jpe?g|webp)(\?|$)', caseSensitive: false).hasMatch(url);
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: const Color(0xFFF2F4F6),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFC3C6D0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.picture_as_pdf_rounded, color: Color(0xFFBA1A1A)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${active.documentFileName} (S3 Presigned URL — صالح 5 دقائق)',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            constraints: const BoxConstraints(minHeight: 220),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (isImage)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.network(
                      url,
                      height: 150,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => const Icon(
                        Icons.broken_image_rounded,
                        size: 56,
                        color: Color(0xFFBA1A1A),
                      ),
                    ),
                  )
                else
                  const Icon(
                    Icons.verified_rounded,
                    size: 56,
                    color: Color(0xFF2060A3),
                  ),
                const SizedBox(height: 12),
                Text(
                  'وثيقة معتمدة — ${active.fullNameAr}\nرقم القيد: ${active.licenseNumber}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w700, height: 1.6),
                ),
                if (hasUrl) ...[
                  const SizedBox(height: 8),
                  SelectableText(
                    url,
                    maxLines: 2,
                    style: const TextStyle(fontSize: 11, color: Color(0xFF2060A3)),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _openCertificatePreviewModal,
                icon: const Icon(Icons.zoom_in_rounded),
                label: const Text('فتح ومعاينة الوثيقة بملء الشاشة'),
              ),
              if (hasUrl)
                TextButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: url));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('تم نسخ رابط الوثيقة المؤقت (Presigned URL).'),
                      ),
                    );
                  },
                  icon: const Icon(Icons.copy_rounded),
                  label: const Text('نسخ الرابط'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RejectionReasonDialog extends StatefulWidget {
  const _RejectionReasonDialog();

  @override
  State<_RejectionReasonDialog> createState() => _RejectionReasonDialogState();
}

class _RejectionReasonDialogState extends State<_RejectionReasonDialog> {
  final _reasonCtrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('توضيح سبب الرفض (مطلوب)'),
      content: TextField(
        key: const Key('admin_rejection_reason_field'),
        controller: _reasonCtrl,
        maxLines: 3,
        decoration: InputDecoration(
          hintText:
              'مثال: صورة كارنيه النقابة غير واضحة، يرجى إعادة الرفع بدقة أعلى.',
          errorText: _error,
          border: const OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        ElevatedButton(
          key: const Key('admin_confirm_reject_btn'),
          onPressed: () {
            final txt = _reasonCtrl.text.trim();
            if (txt.length < 5) {
              setState(() => _error = 'يرجى كتابة سبب واضح (5 أحرف على الأقل)');
              return;
            }
            Navigator.of(context).pop(txt);
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFBA1A1A),
            foregroundColor: Colors.white,
          ),
          child: const Text('تأكيد الرفض'),
        ),
      ],
    );
  }
}

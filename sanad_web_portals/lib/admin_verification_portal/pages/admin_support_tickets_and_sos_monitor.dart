import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../core/web_portal_session.dart';

class _AdminIncidentItem {
  final String id;
  final String type; // SOS | SUPPORT
  final String titleAr;
  final String subtitleAr;
  final double? latitude;
  final double? longitude;
  String status; // ACTIVE | DISPATCHED | OPEN | IN_PROGRESS | RESOLVED | CANCELLED

  _AdminIncidentItem({
    required this.id,
    required this.type,
    required this.titleAr,
    required this.subtitleAr,
    this.latitude,
    this.longitude,
    required this.status,
  });

  bool get isResolved => status == 'RESOLVED' || status == 'CANCELLED';
}

/// Admin SOS Escalation & Elderly Support Tickets Monitor (`sanad_web_portals`).
class AdminSupportTicketsAndSosMonitor extends StatefulWidget {
  final WebPortalSession session;

  const AdminSupportTicketsAndSosMonitor({
    super.key,
    required this.session,
  });

  @override
  State<AdminSupportTicketsAndSosMonitor> createState() =>
      _AdminSupportTicketsAndSosMonitorState();
}

class _AdminSupportTicketsAndSosMonitorState
    extends State<AdminSupportTicketsAndSosMonitor> {
  String _filter = 'ALL';
  bool _isLoading = true;
  String? _loadError;
  final List<_AdminIncidentItem> _items = [];

  @override
  void initState() {
    super.initState();
    _loadMonitorData();
  }

  Future<void> _loadMonitorData() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final results = await Future.wait([
        widget.session.fetchAdminSosIncidents(),
        widget.session.fetchAdminSupportTickets(),
      ]);
      final loaded = <_AdminIncidentItem>[];
      for (final inc in results[0]) {
        final incId = (inc['incident_id'] ?? '').toString();
        final pName = (inc['patient_name_ar'] ?? 'مريض').toString();
        final level = (inc['sos_level'] ?? 'LEVEL_1').toString();
        final addr = (inc['confirmed_address_ar'] ?? 'بانتظار الموقع').toString();
        final rawStatus = (inc['status'] ?? 'ACTIVE').toString().toUpperCase();
        final lat = (inc['latitude'] as num?)?.toDouble();
        final lng = (inc['longitude'] as num?)?.toDouble();
        final coordsText = (lat != null && lng != null)
            ? ' • (${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)})'
            : '';
        loaded.add(_AdminIncidentItem(
          id: incId,
          type: 'SOS',
          titleAr: 'بلاغ SOS ($level) — $pName',
          subtitleAr: 'الموقع: $addr$coordsText • رقم البلاغ: $incId',
          latitude: lat,
          longitude: lng,
          status: rawStatus,
        ));
      }
      for (final t in results[1]) {
        final tid = (t['id'] ?? '').toString();
        final subj = (t['subject_ar'] ?? '').toString();
        final desc = (t['description_ar'] ?? '').toString();
        final uname = (t['user_name_ar'] ?? '').toString();
        final rawStatus = (t['status'] ?? 'OPEN').toString().toUpperCase();
        loaded.add(_AdminIncidentItem(
          id: tid,
          type: 'SUPPORT',
          titleAr: 'تذكرة دعم — $subj',
          subtitleAr: 'المستخدم: $uname • $desc',
          status: rawStatus,
        ));
      }
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(loaded);
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = 'تعذر تحميل بلاغات الطوارئ وتذاكر الدعم: $e';
      });
    }
  }

  Future<void> _updateTicketStatus(
    _AdminIncidentItem item,
    String nextStatus,
  ) async {
    final ok = item.type == 'SOS'
        ? await widget.session.resolveAdminSosIncident(item.id)
        : await widget.session.updateSupportTicketStatus(
            ticketId: item.id,
            status: nextStatus,
          );
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.session.lastError ?? 'تعذر تحديث الحالة في الخادم.',
          ),
          backgroundColor: const Color(0xFFBA1A1A),
        ),
      );
      return;
    }
    setState(() => item.status = nextStatus);
  }

  @override
  Widget build(BuildContext context) {
    final visible = _filter == 'ALL'
        ? _items
        : _items.where((i) => i.type == _filter).toList();

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF00254E),
        foregroundColor: Colors.white,
        title: const Text('مراقب بلاغات SOS وتذاكر دعم كبار السن (19800)'),
        leading: IconButton(
          onPressed: () => context.go('/admin/verifications'),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        actions: [
          IconButton(
            tooltip: 'تحديث',
            onPressed: _loadMonitorData,
            icon: const Icon(Icons.refresh_rounded),
          ),
          TextButton.icon(
            onPressed: () {
              widget.session.logout();
              context.go('/admin/login');
            },
            icon: const Icon(Icons.logout_rounded, color: Color(0xFFF0BF56)),
            label: const Text('تسجيل الخروج', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'ALL', label: Text('الكل')),
              ButtonSegment(value: 'SOS', label: Text('بلاغات SOS')),
              ButtonSegment(value: 'SUPPORT', label: Text('تذاكر الدعم')),
            ],
            selected: {_filter},
            onSelectionChanged: (sel) => setState(() => _filter = sel.first),
          ),
          const SizedBox(height: 16),
          if (_isLoading)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(48),
                child: CircularProgressIndicator(),
              ),
            )
          else if (_loadError != null)
            Card(
              color: const Color(0xFFFFE5E5),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(_loadError!),
              ),
            )
          else if (visible.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'لا توجد بلاغات أو تذاكر دعم مسجلة حالياً.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          else
            for (final item in visible) ...[
              Card(
                child: ListTile(
                  leading: Icon(
                    item.type == 'SOS'
                        ? Icons.emergency_rounded
                        : Icons.support_agent_rounded,
                    color: item.type == 'SOS'
                        ? const Color(0xFFBA1A1A)
                        : const Color(0xFF2060A3),
                  ),
                  title: Text(item.titleAr),
                  subtitle: Text('${item.subtitleAr}\nالحالة: ${item.status}'),
                  isThreeLine: true,
                  trailing: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (item.type == 'SOS' &&
                          item.latitude != null &&
                          item.longitude != null)
                        IconButton(
                          tooltip: 'نسخ رابط الموقع على الخريطة',
                          onPressed: () {
                            final mapUrl =
                                'https://www.google.com/maps/search/?api=1&query=${item.latitude},${item.longitude}';
                            Clipboard.setData(ClipboardData(text: mapUrl));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('تم نسخ رابط موقع الاستغاثة (Google Maps).'),
                              ),
                            );
                          },
                          icon: const Icon(
                            Icons.location_on_rounded,
                            color: Color(0xFFBA1A1A),
                          ),
                        ),
                      if (item.type == 'SUPPORT' && item.status == 'OPEN')
                        OutlinedButton(
                          onPressed: () =>
                              _updateTicketStatus(item, 'IN_PROGRESS'),
                          child: const Text('قيد المتابعة'),
                        ),
                      if (!item.isResolved)
                        ElevatedButton(
                          onPressed: () => _updateTicketStatus(item, 'RESOLVED'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF10B981),
                            foregroundColor: Colors.white,
                          ),
                          child: const Text('إغلاق وحل'),
                        )
                      else
                        Chip(
                          label: Text(
                            item.status == 'CANCELLED' ? 'ملغي' : 'تم الحل',
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
        ],
      ),
    );
  }
}

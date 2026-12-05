import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/web_portal_session.dart';

class PharmacyRefillOrder {
  final String orderId;
  final String patientNameAr;
  final String medicationAr;
  final String pharmacyNameAr;
  final String deliveryAddressAr;
  final int requestedQuantityBoxes;
  int unitsPerBox;
  String status; // PENDING | PREPARING | READY_FOR_DELIVERY | OUT_FOR_DELIVERY | DELIVERED | CANCELLED
  String? pharmacistNoteAr;

  PharmacyRefillOrder({
    required this.orderId,
    required this.patientNameAr,
    required this.medicationAr,
    required this.pharmacyNameAr,
    required this.deliveryAddressAr,
    required this.requestedQuantityBoxes,
    this.unitsPerBox = 30,
    this.status = 'PENDING',
    this.pharmacistNoteAr,
  });

  factory PharmacyRefillOrder.fromJson(Map<String, dynamic> j) =>
      PharmacyRefillOrder(
        orderId: (j['id'] ?? '').toString(),
        patientNameAr: (j['patient_name_ar'] ?? '').toString(),
        medicationAr: (j['medication_name_ar'] ?? '').toString(),
        pharmacyNameAr: (j['pharmacy_name'] ?? '').toString(),
        deliveryAddressAr: (j['delivery_address_ar'] ?? '').toString(),
        requestedQuantityBoxes:
            (j['requested_quantity_boxes'] as num?)?.toInt() ?? 1,
        unitsPerBox: (j['units_per_box'] as num?)?.toInt() ?? 30,
        status: (j['status'] ?? 'PENDING').toString().toUpperCase(),
        pharmacistNoteAr: j['pharmacy_note_ar']?.toString(),
      );
}

/// Screen 47 — Live Certified Pharmacy Web Refill Fulfillment Portal.
class PharmacyRefillOrdersDashboardPage extends StatefulWidget {
  final WebPortalSession session;

  const PharmacyRefillOrdersDashboardPage({
    super.key,
    required this.session,
  });

  @override
  State<PharmacyRefillOrdersDashboardPage> createState() =>
      _PharmacyRefillOrdersDashboardPageState();
}

class _PharmacyRefillOrdersDashboardPageState
    extends State<PharmacyRefillOrdersDashboardPage> {
  String _statusFilter = 'ALL';
  String _searchQuery = '';
  bool _isLoading = true;
  String? _loadError;
  final List<PharmacyRefillOrder> _orders = [];

  @override
  void initState() {
    super.initState();
    _loadOrders();
  }

  Future<void> _loadOrders() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final rows = await widget.session.fetchPharmacyOrders();
      final parsed = rows
          .map(PharmacyRefillOrder.fromJson)
          .where((o) => o.orderId.isNotEmpty)
          .toList();
      if (!mounted) return;
      setState(() {
        _orders
          ..clear()
          ..addAll(parsed);
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = 'تعذر تحميل طلبات إعادة الصرف من الخادم: $e';
      });
    }
  }

  Future<void> _advanceOrderStatus(
    PharmacyRefillOrder order,
    String newStatus,
  ) async {
    final ok = await widget.session.updatePharmacyOrderStatus(
      orderId: order.orderId,
      status: newStatus,
      pharmacyNoteAr: order.pharmacistNoteAr,
      unitsPerBox: order.unitsPerBox,
    );
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.session.lastError ?? 'فشل تحديث حالة الطلب على الخادم.',
          ),
          backgroundColor: const Color(0xFFBA1A1A),
        ),
      );
      return;
    }
    setState(() => order.status = newStatus);
    final label = switch (newStatus) {
      'PREPARING' => 'جاري تجهيز العبوة',
      'READY_FOR_DELIVERY' => 'جاهز للشحن',
      'OUT_FOR_DELIVERY' => 'خرج مع المندوب للتوصيل',
      'DELIVERED' =>
        'تم تسليم الطلب ${order.orderId} وتحديث رصيد الدواء للمريض (+${order.requestedQuantityBoxes * order.unitsPerBox} وحدة)',
      'CANCELLED' => 'تم إلغاء الطلب ${order.orderId}',
      _ => newStatus,
    };
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(label)),
      );
  }

  Future<void> _editOrderNote(PharmacyRefillOrder order) async {
    final ctrl = TextEditingController(text: order.pharmacistNoteAr ?? '');
    final updated = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ملاحظة الصيدلي للمريض'),
        content: TextField(
          controller: ctrl,
          maxLines: 3,
          decoration: const InputDecoration(
            hintText: 'مثال: البديل المطابق متوفر، سيصل المندوب خلال ساعتين.',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: const Text('حفظ الملاحظة'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (updated == null || !mounted) return;
    setState(() => order.pharmacistNoteAr = updated);
    await _advanceOrderStatus(order, order.status);
  }

  @override
  Widget build(BuildContext context) {
    final visible = _orders.where((o) {
      final matchesStatus = _statusFilter == 'ALL' || o.status == _statusFilter;
      final q = _searchQuery.trim().toLowerCase();
      final matchesSearch = q.isEmpty ||
          o.orderId.toLowerCase().contains(q) ||
          o.patientNameAr.toLowerCase().contains(q) ||
          o.medicationAr.toLowerCase().contains(q);
      return matchesStatus && matchesSearch;
    }).toList();

    final pharmacyTitle = _orders.isNotEmpty && _orders.first.pharmacyNameAr.isNotEmpty
        ? 'بوابة ${_orders.first.pharmacyNameAr} — طلبات إعادة الصرف'
        : 'بوابة الصيدلية المعتمدة — طلبات إعادة الصرف';

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF00254E),
        foregroundColor: Colors.white,
        title: Text(pharmacyTitle),
        actions: [
          IconButton(
            tooltip: 'تحديث الطلبات',
            onPressed: _loadOrders,
            icon: const Icon(Icons.refresh_rounded),
          ),
          TextButton.icon(
            key: const Key('pharmacy_logout_btn'),
            onPressed: () {
              widget.session.logout();
              context.go('/admin/login?portal=pharmacy');
            },
            icon: const Icon(Icons.logout_rounded, color: Color(0xFFF0BF56)),
            label: const Text(
              'تسجيل الخروج',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search_rounded),
                    hintText: 'ابحث برقم الطلب أو اسم المريض أو اسم الدواء...',
                    border: OutlineInputBorder(),
                    filled: true,
                    fillColor: Colors.white,
                  ),
                  onChanged: (v) => setState(() => _searchQuery = v),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final f in const [
                ('ALL', 'الكل'),
                ('PENDING', 'قيد الانتظار'),
                ('PREPARING', 'جاري التجهيز'),
                ('READY_FOR_DELIVERY', 'جاهز للشحن'),
                ('OUT_FOR_DELIVERY', 'مع المندوب'),
                ('DELIVERED', 'تم التسليم'),
                ('CANCELLED', 'ملغي'),
              ])
                ChoiceChip(
                  label: Text(f.$2),
                  selected: _statusFilter == f.$1,
                  onSelected: (_) => setState(() => _statusFilter = f.$1),
                ),
            ],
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
                padding: EdgeInsets.all(28),
                child: Text(
                  'لا توجد طلبات إعادة صرف دوائي مسجلة حالياً.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
            )
          else
            for (final order in visible) ...[
              Container(
                padding: const EdgeInsets.all(20),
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
                        Text(
                          '${order.medicationAr} (${order.requestedQuantityBoxes} عبوة)',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF00254E),
                          ),
                        ),
                        Chip(
                          label: Text(order.status),
                          backgroundColor: order.status == 'DELIVERED'
                              ? const Color(0xFFD1FAE5)
                              : const Color(0xFFD4E3FF),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text('رقم الطلب: ${order.orderId}'),
                    Text('المريض: ${order.patientNameAr}'),
                    Text(
                      'عنوان التوصيل: ${order.deliveryAddressAr.isNotEmpty ? order.deliveryAddressAr : 'غير محدد'}',
                    ),
                    if (order.pharmacistNoteAr != null &&
                        order.pharmacistNoteAr!.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        'ملاحظة الصيدلي: ${order.pharmacistNoteAr}',
                        style: const TextStyle(
                          color: Color(0xFF2060A3),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    if (order.status != 'DELIVERED' &&
                        order.status != 'CANCELLED') ...[
                      Wrap(
                        spacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          const Text(
                            'عدد الوحدات بالعبوة:',
                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                          ),
                          for (final u in const [20, 30, 60])
                            ChoiceChip(
                              visualDensity: VisualDensity.compact,
                              label: Text('$u'),
                              selected: order.unitsPerBox == u,
                              onSelected: (_) =>
                                  setState(() => order.unitsPerBox = u),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                    ],
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        if (order.status == 'PENDING')
                          OutlinedButton.icon(
                            onPressed: () =>
                                _advanceOrderStatus(order, 'PREPARING'),
                            icon: const Icon(Icons.medication_rounded),
                            label: const Text('بدء التجهيز'),
                          ),
                        ElevatedButton.icon(
                          key: Key('prepare_${order.orderId}'),
                          onPressed:
                              order.status == 'PENDING' || order.status == 'PREPARING'
                                  ? () => _advanceOrderStatus(
                                        order,
                                        'READY_FOR_DELIVERY',
                                      )
                                  : null,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF2060A3),
                            foregroundColor: Colors.white,
                          ),
                          icon: const Icon(Icons.inventory_2_rounded),
                          label: const Text('تجهيز العبوة وإرسالها للشحن'),
                        ),
                        if (order.status == 'READY_FOR_DELIVERY')
                          OutlinedButton.icon(
                            onPressed: () =>
                                _advanceOrderStatus(order, 'OUT_FOR_DELIVERY'),
                            icon: const Icon(Icons.delivery_dining_rounded),
                            label: const Text('خرج للتوصيل'),
                          ),
                        ElevatedButton.icon(
                          key: Key('deliver_${order.orderId}'),
                          onPressed: order.status == 'READY_FOR_DELIVERY' ||
                                  order.status == 'OUT_FOR_DELIVERY'
                              ? () => _advanceOrderStatus(order, 'DELIVERED')
                              : null,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF10B981),
                            foregroundColor: Colors.white,
                          ),
                          icon: const Icon(Icons.local_shipping_rounded),
                          label: const Text('تأكيد التسليم وتحديث مخزون المريض'),
                        ),
                        TextButton.icon(
                          onPressed: () => _editOrderNote(order),
                          icon: const Icon(Icons.note_add_rounded),
                          label: const Text('ملاحظة الصيدلي'),
                        ),
                        if (order.status != 'DELIVERED' &&
                            order.status != 'CANCELLED')
                          TextButton.icon(
                            onPressed: () =>
                                _advanceOrderStatus(order, 'CANCELLED'),
                            style: TextButton.styleFrom(
                              foregroundColor: const Color(0xFFBA1A1A),
                            ),
                            icon: const Icon(Icons.cancel_outlined),
                            label: const Text('إلغاء الطلب'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],
        ],
      ),
    );
  }
}

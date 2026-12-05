import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:dio/dio.dart';
import 'package:equatable/equatable.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/repositories/sanad_offline_first_repository.dart';
import '../../../../core/services/ble_gatt_medical_service.dart';
import '../../../../core/storage/hive/adapters/sanad_hive_models.dart';
import '../../domain/parsers/ieee_11073_parser.dart';

class CertifiedBleDeviceItem extends Equatable {
  final String id;
  final String nameAr;
  final String modelEn;
  final String gattServiceUuid;
  final String macAddress;
  final bool isPaired;

  const CertifiedBleDeviceItem({
    required this.id,
    required this.nameAr,
    required this.modelEn,
    required this.gattServiceUuid,
    required this.macAddress,
    this.isPaired = false,
  });

  CertifiedBleDeviceItem copyWith({bool? isPaired, String? gattServiceUuid}) =>
      CertifiedBleDeviceItem(
        id: id,
        nameAr: nameAr,
        modelEn: modelEn,
        gattServiceUuid: gattServiceUuid ?? this.gattServiceUuid,
        macAddress: macAddress,
        isPaired: isPaired ?? this.isPaired,
      );

  @override
  List<Object?> get props => [
        id,
        nameAr,
        modelEn,
        gattServiceUuid,
        macAddress,
        isPaired,
      ];
}

sealed class BleMedicalDeviceEvent extends Equatable {
  const BleMedicalDeviceEvent();
  @override
  List<Object?> get props => [];
}

class BleHydrationRequested extends BleMedicalDeviceEvent {
  const BleHydrationRequested();
}

class BleResetRequested extends BleMedicalDeviceEvent {
  const BleResetRequested();
}

class BleScanStarted extends BleMedicalDeviceEvent {
  const BleScanStarted();
}

class BleDevicePairToggled extends BleMedicalDeviceEvent {
  final String deviceId;
  const BleDevicePairToggled(this.deviceId);
  @override
  List<Object?> get props => [deviceId];
}

class BleSimulateRacpSyncRequested extends BleMedicalDeviceEvent {
  const BleSimulateRacpSyncRequested();
}

class _BleScanResultsUpdated extends BleMedicalDeviceEvent {
  final List<BleScannedMedicalDevice> discovered;
  const _BleScanResultsUpdated(this.discovered);
  @override
  List<Object?> get props => [discovered];
}

class _BleLiveMeasurementArrived extends BleMedicalDeviceEvent {
  final BleVitalMeasurementEvent measurement;
  const _BleLiveMeasurementArrived(this.measurement);
  @override
  List<Object?> get props => [measurement];
}

class BleMedicalDeviceState extends Equatable {
  final bool isScanning;
  final List<CertifiedBleDeviceItem> devices;
  final BleBloodPressureReading? lastDecodedBpReading;
  final BleVitalMeasurementEvent? lastMeasurement;
  final String? syncFeedbackAr;
  final int syncEventNonce;
  final int feedbackNonce;

  const BleMedicalDeviceState({
    this.isScanning = false,
    this.devices = const [],
    this.lastDecodedBpReading,
    this.lastMeasurement,
    this.syncFeedbackAr,
    this.syncEventNonce = 0,
    this.feedbackNonce = 0,
  });

  BleMedicalDeviceState copyWith({
    bool? isScanning,
    List<CertifiedBleDeviceItem>? devices,
    BleBloodPressureReading? lastDecodedBpReading,
    BleVitalMeasurementEvent? lastMeasurement,
    String? syncFeedbackAr,
    int? syncEventNonce,
    int? feedbackNonce,
  }) {
    return BleMedicalDeviceState(
      isScanning: isScanning ?? this.isScanning,
      devices: devices ?? this.devices,
      lastDecodedBpReading: lastDecodedBpReading ?? this.lastDecodedBpReading,
      lastMeasurement: lastMeasurement ?? this.lastMeasurement,
      syncFeedbackAr: syncFeedbackAr,
      syncEventNonce: syncEventNonce ?? this.syncEventNonce,
      feedbackNonce: feedbackNonce ?? this.feedbackNonce,
    );
  }

  @override
  List<Object?> get props => [
        isScanning,
        devices,
        lastDecodedBpReading,
        lastMeasurement,
        syncFeedbackAr,
        syncEventNonce,
        feedbackNonce,
      ];
}

/// [Bloc 11] BleMedicalDeviceBloc — Real hardware Bluetooth LE scanning, GATT connection & live IEEE-11073 streaming.
class BleMedicalDeviceBloc
    extends Bloc<BleMedicalDeviceEvent, BleMedicalDeviceState> {
  final Map<String, BleScannedMedicalDevice> _discoveredById = {};
  StreamSubscription<List<BleScannedMedicalDevice>>? _scanSub;
  StreamSubscription<BleVitalMeasurementEvent>? _measurementSub;

  BleMedicalDeviceBloc() : super(const BleMedicalDeviceState()) {
    if (sl.isRegistered<BleGattMedicalService>()) {
      final ble = sl<BleGattMedicalService>();
      _scanSub = ble.scanResultsStream.listen((results) {
        if (!isClosed) add(_BleScanResultsUpdated(results));
      });
      _measurementSub = ble.measurementStream.listen((evt) {
        if (!isClosed) add(_BleLiveMeasurementArrived(evt));
      });
    }

    on<BleHydrationRequested>(_onHydrateSavedDevices,
        transformer: restartable());
    on<BleResetRequested>((_, emit) {
      _discoveredById.clear();
      emit(const BleMedicalDeviceState());
    });
    on<BleScanStarted>(_onScanStarted, transformer: restartable());
    on<_BleScanResultsUpdated>(_onScanResultsUpdated);
    on<BleDevicePairToggled>(_onPairToggled, transformer: droppable());
    on<BleSimulateRacpSyncRequested>(_onLiveSyncRequested, transformer: droppable());
    on<_BleLiveMeasurementArrived>(_onMeasurementArrived);

    add(const BleHydrationRequested());
  }

  Future<void> _onHydrateSavedDevices(
    BleHydrationRequested event,
    Emitter<BleMedicalDeviceState> emit,
  ) async {
    try {
      List<dynamic> rawBle = const [];
      if (sl.isRegistered<SanadOfflineFirstRepository>() &&
          sl<SanadOfflineFirstRepository>().localStandaloneMode) {
        rawBle = await sl<SanadOfflineFirstRepository>().fetchPairedBleDevices();
      } else if (sl.isRegistered<Dio>() &&
          SanadServiceLocator.currentJwtAccessToken != null) {
        final res = await sl<Dio>().get<Map<String, dynamic>>('/api/v1/users/me');
        rawBle = (res.data?['ble_devices'] as List?) ??
            (res.data?['user'] is Map
                ? (res.data!['user']['ble_devices'] as List?)
                : null) ??
            const [];
      }
      if (rawBle.isEmpty) return;
      final byId = <String, CertifiedBleDeviceItem>{
        for (final d in state.devices) d.id: d,
      };
      for (final raw in rawBle) {
        if (raw is! Map) continue;
        final m = Map<String, dynamic>.from(raw);
        final mac = (m['mac_address'] ?? m['id'] ?? '').toString();
        if (mac.isEmpty) continue;
        final name = (m['device_name'] ?? 'جهاز طبي مقترن').toString();
        byId[mac] = CertifiedBleDeviceItem(
          id: mac,
          nameAr: name,
          modelEn: name,
          gattServiceUuid:
              (m['gatt_service_uuid'] ?? 'Medical GATT').toString(),
          macAddress: mac,
          isPaired: m['is_paired'] as bool? ?? true,
        );
      }
      emit(state.copyWith(devices: byId.values.toList()));
    } catch (_) {}
  }

  Future<void> _onScanStarted(
    BleScanStarted event,
    Emitter<BleMedicalDeviceState> emit,
  ) async {
    if (!sl.isRegistered<BleGattMedicalService>()) {
      emit(state.copyWith(
        isScanning: false,
        syncFeedbackAr: 'خدمة البلوتوث غير متاحة حالياً.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
      return;
    }
    final ble = sl<BleGattMedicalService>();
    final adapterOn = await ble.isBluetoothAdapterOn();
    if (!adapterOn) {
      emit(state.copyWith(
        isScanning: false,
        syncFeedbackAr: 'يرجى تشغيل البلوتوث (Bluetooth) في الهاتف أولاً ثم إعادة البحث.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
      return;
    }

    emit(state.copyWith(
      isScanning: true,
      syncFeedbackAr: 'جاري البحث عن أجهزة قياس الضغط والسكر والأكسجين القريبة...',
      feedbackNonce: state.feedbackNonce + 1,
    ));

    try {
      await ble.startMedicalDeviceScan(timeout: const Duration(seconds: 8));
      await Future<void>.delayed(const Duration(seconds: 8));
      await ble.stopScan();
      emit(state.copyWith(
        isScanning: false,
        syncFeedbackAr: state.devices.isEmpty
            ? 'لم يتم العثور على أجهزة طبية نشطة قريبة. تأكد من تشغيل وضع الاقتران في الجهاز الطبي.'
            : 'تم العثور على ${state.devices.length} أجهزة طبية متوافقة عبر BLE.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
    } catch (e) {
      emit(state.copyWith(
        isScanning: false,
        syncFeedbackAr: 'تأكد من منح صلاحيات البلوتوث والموقع للبحث عن الأجهزة.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
    }
  }

  void _onScanResultsUpdated(
    _BleScanResultsUpdated event,
    Emitter<BleMedicalDeviceState> emit,
  ) {
    final byId = <String, CertifiedBleDeviceItem>{
      for (final d in state.devices)
        if (d.isPaired) d.id: d,
    };
    for (final dev in event.discovered) {
      _discoveredById[dev.remoteId] = dev;
      final existing = byId[dev.remoteId];
      final svcList = dev.advertisedServices.map((g) => g.str).join(', ');
      byId[dev.remoteId] = CertifiedBleDeviceItem(
        id: dev.remoteId,
        nameAr: dev.name,
        modelEn: dev.name,
        gattServiceUuid: svcList.isEmpty
            ? (existing?.gattServiceUuid ?? 'Medical GATT')
            : svcList,
        macAddress: dev.remoteId,
        isPaired: existing?.isPaired ?? false,
      );
    }
    emit(state.copyWith(devices: byId.values.toList()));
  }

  Future<void> _onPairToggled(
    BleDevicePairToggled event,
    Emitter<BleMedicalDeviceState> emit,
  ) async {
    if (!sl.isRegistered<BleGattMedicalService>()) return;
    final ble = sl<BleGattMedicalService>();
    final target =
        state.devices.where((d) => d.id == event.deviceId).firstOrNull;
    if (target == null) return;

    if (target.isPaired) {
      await ble.disconnectCurrentDevice();
      if (sl.isRegistered<SanadOfflineFirstRepository>()) {
        final repo = sl<SanadOfflineFirstRepository>();
        if (repo.localStandaloneMode ||
            SanadServiceLocator.currentJwtAccessToken != null) {
          try {
            await repo.unpairBleDevice(target.id);
          } catch (_) {}
        }
      }
      final updated = state.devices
          .map((d) => d.id == target.id ? d.copyWith(isPaired: false) : d)
          .toList();
      emit(state.copyWith(
        devices: updated,
        syncFeedbackAr: 'تم فك اقتران الجهاز الطبي (${target.modelEn}).',
        feedbackNonce: state.feedbackNonce + 1,
      ));
      return;
    }

    final scanned = _discoveredById[target.id];
    if (scanned == null) {
      emit(state.copyWith(
        syncFeedbackAr: 'الجهاز غير متصل بالبث حالياً؛ أعد المسح بالبلوتوث.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
      return;
    }

    try {
      final svcUuid = await ble.connectAndSubscribe(scanned.device);
      if (sl.isRegistered<SanadOfflineFirstRepository>()) {
        final repo = sl<SanadOfflineFirstRepository>();
        if (repo.localStandaloneMode ||
            SanadServiceLocator.currentJwtAccessToken != null) {
          await repo.registerBleDevice(
            deviceName: target.modelEn,
            macAddress: target.macAddress,
            gattServiceUuid:
                svcUuid ?? BleGattMedicalService.bloodPressureServiceUuid,
          );
        }
      }
      final updated = state.devices
          .map((d) => d.id == target.id
              ? d.copyWith(isPaired: true, gattServiceUuid: svcUuid)
              : d)
          .toList();
      emit(state.copyWith(
        devices: updated,
        syncFeedbackAr:
            'تم الاقتران الفعلي بجهاز (${target.modelEn}) والاستماع لقراءات GATT بنجاح.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
    } catch (_) {
      emit(state.copyWith(
        syncFeedbackAr:
            'تعذر الاتصال بالجهاز (${target.modelEn})؛ تأكد من قربه وتفعيل الاقتران.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
    }
  }

  Future<void> _onLiveSyncRequested(
    BleSimulateRacpSyncRequested event,
    Emitter<BleMedicalDeviceState> emit,
  ) async {
    final paired = state.devices.where((d) => d.isPaired).firstOrNull;
    if (paired == null) {
      emit(state.copyWith(
        syncFeedbackAr:
            'يرجى البحث والاقتران بجهاز قياس طبي فعلي أولاً لسحب القياسات عبر GATT/RACP.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
      return;
    }

    final scanned = _discoveredById[paired.id];
    if (!sl.isRegistered<BleGattMedicalService>()) return;

    try {
      final ok = await sl<BleGattMedicalService>()
          .syncStoredRacpRecords(scanned?.device);
      if (!ok) {
        emit(state.copyWith(
          syncFeedbackAr:
              'يرجى تشغيل الجهاز الطبي وإعادة البحث بالبلوتوث للاتصال قبل السحب.',
          feedbackNonce: state.feedbackNonce + 1,
        ));
        return;
      }
      emit(state.copyWith(
        syncFeedbackAr:
            'تم إرسال أمر سحب السجلات (RACP 0x2A52) إلى (${paired.modelEn}). في انتظار القراءة من الجهاز...',
        feedbackNonce: state.feedbackNonce + 1,
      ));
    } catch (_) {
      emit(state.copyWith(
        syncFeedbackAr: 'تعذر مزامنة الجهاز الآن — تأكد من بقائه قريباً ومفتوحاً.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
    }
  }

  Future<void> _onMeasurementArrived(
    _BleLiveMeasurementArrived event,
    Emitter<BleMedicalDeviceState> emit,
  ) async {
    final m = event.measurement;
    BleBloodPressureReading? bp;
    if (m.systolicBp != null && m.diastolicBp != null) {
      bp = BleBloodPressureReading(
        systolicMmHg: m.systolicBp!.toDouble(),
        diastolicMmHg: m.diastolicBp!.toDouble(),
        meanArterialPressureMmHg: ((m.systolicBp! + 2 * m.diastolicBp!) / 3.0),
        pulseBpm: m.heartRateBpm?.toDouble(),
      );
    }

    if (sl.isRegistered<SanadOfflineFirstRepository>()) {
      final model = VitalReadingHiveModel(
        id: 'ble_${DateTime.now().millisecondsSinceEpoch}',
        recordedAtIso: m.measuredAtUtc.toIso8601String(),
        systolicBp: m.systolicBp,
        diastolicBp: m.diastolicBp,
        heartRateBpm: m.heartRateBpm,
        spo2Percent: m.spo2Percent,
        glucoseMgDl: m.glucoseMgDl,
        sourceType: 'BLE_MEDICAL_DEVICE',
      );
      if (SanadServiceLocator.currentJwtAccessToken != null) {
        try {
          await sl<SanadOfflineFirstRepository>()
              .recordVitalReadingOnlineFirst(model);
        } catch (_) {}
      } else {
        await sl<SanadOfflineFirstRepository>()
            .recordVitalReadingOfflineFirst(model);
      }
    }

    emit(state.copyWith(
      lastDecodedBpReading: bp ?? state.lastDecodedBpReading,
      lastMeasurement: m,
      syncEventNonce: state.syncEventNonce + 1,
      syncFeedbackAr: 'تم استلام وحفظ قراءة طبية جديدة من (${m.sourceDeviceName}) تلقائياً.',
      feedbackNonce: state.feedbackNonce + 1,
    ));
  }

  @override
  Future<void> close() {
    _scanSub?.cancel();
    _measurementSub?.cancel();
    return super.close();
  }
}

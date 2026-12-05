import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../../features/health_record_and_vitals/domain/parsers/ieee_11073_parser.dart';

class BleScannedMedicalDevice {
  final BluetoothDevice device;
  final String name;
  final String remoteId;
  final int rssi;
  final List<Guid> advertisedServices;

  const BleScannedMedicalDevice({
    required this.device,
    required this.name,
    required this.remoteId,
    required this.rssi,
    required this.advertisedServices,
  });
}

class BleVitalMeasurementEvent {
  final String sourceDeviceName;
  final String sourceDeviceId;
  final int? systolicBp;
  final int? diastolicBp;
  final int? heartRateBpm;
  final int? spo2Percent;
  final int? glucoseMgDl;
  final DateTime measuredAtUtc;

  const BleVitalMeasurementEvent({
    required this.sourceDeviceName,
    required this.sourceDeviceId,
    this.systolicBp,
    this.diastolicBp,
    this.heartRateBpm,
    this.spo2Percent,
    this.glucoseMgDl,
    required this.measuredAtUtc,
  });
}

/// Standard Bluetooth SIG Medical GATT Profile Service (`SANAD_03 & SANAD_06` — Screen 46).
/// Supports Blood Pressure (`0x1810 -> 0x2A35`), Glucose (`0x1808 -> 0x2A18 + RACP 0x2A52`),
/// Pulse Oximeter (`0x1822 -> 0x2A5F`), and Heart Rate (`0x180D -> 0x2A37`).
class BleGattMedicalService {
  static const String bloodPressureServiceUuid =
      '00001810-0000-1000-8000-00805f9b34fb';
  static const String bloodPressureMeasurementCharUuid =
      '00002a35-0000-1000-8000-00805f9b34fb';
  static const String glucoseServiceUuid =
      '00001808-0000-1000-8000-00805f9b34fb';
  static const String glucoseMeasurementCharUuid =
      '00002a18-0000-1000-8000-00805f9b34fb';
  static const String racpCharUuid = '00002a52-0000-1000-8000-00805f9b34fb';
  static const String pulseOximeterServiceUuid =
      '00001822-0000-1000-8000-00805f9b34fb';
  static const String plxContinuousMeasurementCharUuid =
      '00002a5f-0000-1000-8000-00805f9b34fb';
  static const String heartRateServiceUuid =
      '0000180d-0000-1000-8000-00805f9b34fb';
  static const String heartRateMeasurementCharUuid =
      '00002a37-0000-1000-8000-00805f9b34fb';

  final StreamController<List<BleScannedMedicalDevice>> _scanController =
      StreamController<List<BleScannedMedicalDevice>>.broadcast();
  final StreamController<BleVitalMeasurementEvent> _measurementController =
      StreamController<BleVitalMeasurementEvent>.broadcast();
  StreamSubscription<dynamic>? _scanSub;
  StreamSubscription<BluetoothConnectionState>? _connectionStateSub;
  final List<StreamSubscription<dynamic>> _charSubs = [];
  final List<BluetoothCharacteristic> _racpCharacteristics = [];
  BluetoothDevice? _connectedDevice;

  Stream<List<BleScannedMedicalDevice>> get scanResultsStream =>
      _scanController.stream;
  Stream<BleVitalMeasurementEvent> get measurementStream =>
      _measurementController.stream;
  BluetoothDevice? get connectedDevice => _connectedDevice;

  Future<bool> isBluetoothAdapterOn() async {
    try {
      final state = await FlutterBluePlus.adapterState.first;
      return state == BluetoothAdapterState.on;
    } catch (_) {
      return false;
    }
  }

  Future<void> startMedicalDeviceScan({
    Duration timeout = const Duration(seconds: 12),
  }) async {
    await stopScan();
    await _scanSub?.cancel();
    _scanSub = FlutterBluePlus.scanResults.listen((results) {
      final filtered = <BleScannedMedicalDevice>[];
      for (final r in results) {
        final name = r.device.platformName.isNotEmpty
            ? r.device.platformName
            : r.advertisementData.advName;
        if (name.isEmpty && r.advertisementData.serviceUuids.isEmpty) {
          continue;
        }
        filtered.add(
          BleScannedMedicalDevice(
            device: r.device,
            name: name.isEmpty ? 'جهاز قياس طبي (${r.device.remoteId})' : name,
            remoteId: r.device.remoteId.str,
            rssi: r.rssi,
            advertisedServices: r.advertisementData.serviceUuids,
          ),
        );
      }
      _scanController.add(filtered);
    });

    await FlutterBluePlus.startScan(
      withServices: [
        Guid(bloodPressureServiceUuid),
        Guid(glucoseServiceUuid),
        Guid(pulseOximeterServiceUuid),
        Guid(heartRateServiceUuid),
      ],
      timeout: timeout,
    );
  }

  Future<void> stopScan() async {
    try {
      await FlutterBluePlus.stopScan();
    } catch (_) {}
  }

  Future<String?> connectAndSubscribe(BluetoothDevice device) async {
    await disconnectCurrentDevice();
    await device.connect(
      license: License.nonprofit,
      timeout: const Duration(seconds: 12),
      autoConnect: false,
    );
    _connectedDevice = device;
    _connectionStateSub?.cancel();
    _connectionStateSub = device.connectionState.listen((connState) {
      if (connState == BluetoothConnectionState.disconnected &&
          _connectedDevice?.remoteId == device.remoteId) {
        disconnectCurrentDevice();
      }
    });
    String? primaryServiceUuid;

    final services = await device.discoverServices();
    for (final svc in services) {
      final svcId = svc.serviceUuid.str.toLowerCase();
      if (svcId == bloodPressureServiceUuid ||
          svcId == glucoseServiceUuid ||
          svcId == pulseOximeterServiceUuid ||
          svcId == heartRateServiceUuid ||
          svcId.endsWith('1810-0000-1000-8000-00805f9b34fb') ||
          svcId.endsWith('1808-0000-1000-8000-00805f9b34fb') ||
          svcId.endsWith('1822-0000-1000-8000-00805f9b34fb') ||
          svcId.endsWith('180d-0000-1000-8000-00805f9b34fb')) {
        primaryServiceUuid ??= svcId;
      }

      BluetoothCharacteristic? racpChar;
      for (final char in svc.characteristics) {
        final cid = char.characteristicUuid.str.toLowerCase();
        if (cid == racpCharUuid || cid.contains('2a52')) {
          racpChar = char;
          continue;
        }
        if (cid.contains('2a35') ||
            cid.contains('2a18') ||
            cid.contains('2a5f') ||
            cid.contains('2a37')) {
          if (char.properties.notify || char.properties.indicate) {
            await char.setNotifyValue(true);
            final sub = char.onValueReceived.listen((raw) {
              _handleCharacteristicPacket(device, cid, Uint8List.fromList(raw));
            });
            _charSubs.add(sub);
          }
        }
      }
      if (racpChar != null && racpChar.properties.write) {
        if (racpChar.properties.indicate || racpChar.properties.notify) {
          try {
            await racpChar.setNotifyValue(true);
            final racpSub = racpChar.onValueReceived.listen((_) {});
            _charSubs.add(racpSub);
          } catch (_) {}
        }
        _racpCharacteristics.add(racpChar);
        try {
          await racpChar.write(
            buildGlucometerFetchStoredRecordsCommand(),
            withoutResponse: false,
          );
        } catch (_) {}
      }
    }
    return primaryServiceUuid ?? bloodPressureServiceUuid;
  }

  Future<bool> syncStoredRacpRecords([BluetoothDevice? fallbackDevice]) async {
    if (_connectedDevice != null && _racpCharacteristics.isNotEmpty) {
      var sentAny = false;
      for (final racp in _racpCharacteristics) {
        try {
          await racp.write(
            buildGlucometerFetchStoredRecordsCommand(),
            withoutResponse: false,
          );
          sentAny = true;
        } catch (_) {}
      }
      if (sentAny) return true;
    }
    if (fallbackDevice != null) {
      await connectAndSubscribe(fallbackDevice);
      return true;
    }
    return false;
  }

  void _handleCharacteristicPacket(
    BluetoothDevice device,
    String charUuidLower,
    Uint8List raw,
  ) {
    final name = device.platformName.isNotEmpty
        ? device.platformName
        : 'BLE Medical Device';
    final evt = parseCharacteristicEvent(
      deviceName: name,
      deviceId: device.remoteId.str,
      charUuidLower: charUuidLower,
      raw: raw,
    );
    if (evt != null) {
      _measurementController.add(evt);
    }
  }

  /// Parses raw BLE medical GATT notifications and rejects non-physiological outliers.
  BleVitalMeasurementEvent? parseCharacteristicEvent({
    required String deviceName,
    required String deviceId,
    required String charUuidLower,
    required Uint8List raw,
    DateTime? measuredAtUtc,
  }) {
    final now = measuredAtUtc ?? DateTime.now().toUtc();
    if (charUuidLower.contains('2a35')) {
      final bp = decodeBloodPressureNotification(raw);
      if (bp != null) {
        final sys = bp.systolicMmHg.round();
        final dia = bp.diastolicMmHg.round();
        final hr = bp.pulseBpm?.round();
        if (sys >= 50 && sys <= 280 && dia >= 30 && dia <= 180 && sys > dia) {
          return BleVitalMeasurementEvent(
            sourceDeviceName: deviceName,
            sourceDeviceId: deviceId,
            systolicBp: sys,
            diastolicBp: dia,
            heartRateBpm: (hr != null && hr >= 25 && hr <= 240) ? hr : null,
            measuredAtUtc: now,
          );
        }
      }
    } else if (charUuidLower.contains('2a18')) {
      final glu = decodeGlucoseMeasurementMgDl(raw);
      if (glu != null) {
        final mg = glu.round();
        if (mg >= 20 && mg <= 700) {
          return BleVitalMeasurementEvent(
            sourceDeviceName: deviceName,
            sourceDeviceId: deviceId,
            glucoseMgDl: mg,
            measuredAtUtc: now,
          );
        }
      }
    } else if (charUuidLower.contains('2a37') && raw.length >= 2) {
      final flags = raw[0];
      final isUint16 = (flags & 0x01) != 0;
      final hr = isUint16 && raw.length >= 3
          ? (raw[1] | (raw[2] << 8))
          : raw[1];
      if (hr >= 25 && hr <= 240) {
        return BleVitalMeasurementEvent(
          sourceDeviceName: deviceName,
          sourceDeviceId: deviceId,
          heartRateBpm: hr,
          measuredAtUtc: now,
        );
      }
    } else if (charUuidLower.contains('2a5f') && raw.length >= 5) {
      final bd = ByteData.sublistView(raw);
      final spo2 = Ieee11073Parser.parseSFloat(bd.getUint16(1, Endian.little));
      final pulse = Ieee11073Parser.parseSFloat(bd.getUint16(3, Endian.little));
      if (spo2.isFinite && spo2 >= 50 && spo2 <= 100) {
        final hr = pulse.isFinite ? pulse.round() : null;
        return BleVitalMeasurementEvent(
          sourceDeviceName: deviceName,
          sourceDeviceId: deviceId,
          spo2Percent: spo2.round(),
          heartRateBpm: (hr != null && hr >= 25 && hr <= 240) ? hr : null,
          measuredAtUtc: now,
        );
      }
    }
    return null;
  }

  Future<void> disconnectCurrentDevice() async {
    await _connectionStateSub?.cancel();
    _connectionStateSub = null;
    for (final sub in _charSubs) {
      await sub.cancel();
    }
    _charSubs.clear();
    _racpCharacteristics.clear();
    if (_connectedDevice != null) {
      try {
        await _connectedDevice!.disconnect();
      } catch (_) {}
      _connectedDevice = null;
    }
  }

  BleBloodPressureReading? decodeBloodPressureNotification(Uint8List rawBytes) {
    return Ieee11073Parser.parseBloodPressureMeasurement(rawBytes);
  }

  /// Decodes IEEE-11073 GATT `0x2A18` Glucose Measurement (converting `mol/L` to `mg/dL` if flagged).
  double? decodeGlucoseMeasurementMgDl(Uint8List packet) {
    if (packet.length < 12) return null;
    final bd = ByteData.sublistView(packet);
    final flags = bd.getUint8(0);
    final hasConcentration = (flags & 0x02) != 0;
    if (!hasConcentration) return null;
    final isMolPerLiter = (flags & 0x04) != 0;
    final offset = (flags & 0x01) != 0 ? 12 : 10;
    if (packet.length < offset + 2) return null;

    final rawVal =
        Ieee11073Parser.parseSFloat(bd.getUint16(offset, Endian.little));
    if (!rawVal.isFinite) return null;
    return isMolPerLiter
        ? (rawVal * 18016.0).roundToDouble()
        : (rawVal * 100000.0).roundToDouble();
  }

  Uint8List buildGlucometerFetchStoredRecordsCommand() {
    return Ieee11073Parser.buildRacpReportAllStoredRecordsCommand();
  }

  void dispose() {
    _scanSub?.cancel();
    _scanSub = null;
    disconnectCurrentDevice();
    _scanController.close();
    _measurementController.close();
  }
}

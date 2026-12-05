import 'dart:math' as math;
import 'dart:typed_data';

class BleBloodPressureReading {
  final double systolicMmHg;
  final double diastolicMmHg;
  final double meanArterialPressureMmHg;
  final double? pulseBpm;

  const BleBloodPressureReading({
    required this.systolicMmHg,
    required this.diastolicMmHg,
    required this.meanArterialPressureMmHg,
    this.pulseBpm,
  });
}

class Ieee11073Parser {
  /// Decodes IEEE-11073 16-bit SFLOAT and detects medical sentinel values (NaN 0x07FF, NRes 0x0800).
  static double parseSFloat(int raw16Bit) {
    final u16 = raw16Bit & 0xFFFF;
    if (u16 == 0x07FF || u16 == 0x0800 || u16 == 0x0801) {
      return double.nan;
    }
    if (u16 == 0x07FE) return double.infinity;
    if (u16 == 0x0802) return double.negativeInfinity;

    int mantissa = u16 & 0x0FFF;
    if ((mantissa & 0x0800) != 0) {
      mantissa = -((~mantissa & 0x0FFF) + 1);
    }
    int exponent = (u16 >> 12) & 0x0F;
    if ((exponent & 0x08) != 0) {
      exponent = -((~exponent & 0x0F) + 1);
    }
    return mantissa * math.pow(10.0, exponent).toDouble();
  }

  /// Parses standard GATT Characteristic 0x2A35 Blood Pressure Measurement with auto kPa -> mmHg conversion.
  static BleBloodPressureReading? parseBloodPressureMeasurement(
    Uint8List packet,
  ) {
    if (packet.length < 7) return null;
    final bd = ByteData.sublistView(packet);
    final flags = bd.getUint8(0);
    final isKpa = (flags & 0x01) != 0;
    final hasTimestamp = (flags & 0x02) != 0;
    final hasPulseRate = (flags & 0x04) != 0;

    double sys = parseSFloat(bd.getUint16(1, Endian.little));
    double dia = parseSFloat(bd.getUint16(3, Endian.little));
    double map = parseSFloat(bd.getUint16(5, Endian.little));
    if (!sys.isFinite || !dia.isFinite || !map.isFinite) return null;

    if (isKpa) {
      sys = (sys * 7.50062).roundToDouble();
      dia = (dia * 7.50062).roundToDouble();
      map = (map * 7.50062).roundToDouble();
    }

    int offset = 7;
    if (hasTimestamp) offset += 7;
    double? pulse;
    if (hasPulseRate && packet.length >= offset + 2) {
      final hr = parseSFloat(bd.getUint16(offset, Endian.little));
      if (hr.isFinite) pulse = hr;
    }

    return BleBloodPressureReading(
      systolicMmHg: sys,
      diastolicMmHg: dia,
      meanArterialPressureMmHg: map,
      pulseBpm: pulse,
    );
  }

  /// Record Access Control Point (0x2A52): Report All Stored Records command.
  static Uint8List buildRacpReportAllStoredRecordsCommand() {
    return Uint8List.fromList(const [0x01, 0x01]);
  }
}

import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:sanad_healthcare/features/health_record_and_vitals/domain/parsers/ieee_11073_parser.dart';

void main() {
  group('IEEE-11073 16-bit SFLOAT Medical Parser Tests', () {
    test('Returns double.nan for 0x07FF NaN sentinel instead of 2047', () {
      final val = Ieee11073Parser.parseSFloat(0x07FF);
      expect(val.isNaN, isTrue);
    });

    test('Decodes Blood Pressure packet (125/82 mmHg, HR 74 bpm) accurately', () {
      final packet = Uint8List.fromList([
        0x04,
        0x7D, 0x00,
        0x52, 0x00,
        0x60, 0x00,
        0x4A, 0x00,
      ]);
      final reading = Ieee11073Parser.parseBloodPressureMeasurement(packet);
      expect(reading, isNotNull);
      expect(reading!.systolicMmHg, equals(125.0));
      expect(reading.diastolicMmHg, equals(82.0));
      expect(reading.pulseBpm, equals(74.0));
    });

    test('Builds standard RACP (0x2A52) report all stored records command', () {
      final cmd = Ieee11073Parser.buildRacpReportAllStoredRecordsCommand();
      expect(cmd, equals(Uint8List.fromList([0x01, 0x01])));
    });
  });
}

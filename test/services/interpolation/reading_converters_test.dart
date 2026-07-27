import 'package:flutter_test/flutter_test.dart';
import 'package:valtra/database/app_database.dart';
import 'package:valtra/services/interpolation/reading_converters.dart';

void main() {
  group('Reading Converters', () {
    group('fromElectricityReadings', () {
      test('maps fields correctly', () {
        final readings = [
          ElectricityReading(
            id: 1,
            householdId: 1,
            timestamp: DateTime(2024, 1, 1),
            valueKwh: 100.0,
            isReset: false,
          ),
          ElectricityReading(
            id: 2,
            householdId: 1,
            timestamp: DateTime(2024, 2, 1),
            valueKwh: 200.0,
            isReset: false,
          ),
        ];

        final result = fromElectricityReadings(readings);

        expect(result.length, 2);
        expect(result[0].timestamp, DateTime(2024, 1, 1));
        expect(result[0].value, 100.0);
        expect(result[1].timestamp, DateTime(2024, 2, 1));
        expect(result[1].value, 200.0);
      });

      test('empty list returns empty', () {
        expect(fromElectricityReadings([]), isEmpty);
      });
    });

    group('fromGasReadings', () {
      test('maps fields correctly', () {
        final readings = [
          GasReading(
            id: 1,
            householdId: 1,
            timestamp: DateTime(2024, 1, 1),
            valueCubicMeters: 50.0,
            isReset: false,
          ),
        ];

        final result = fromGasReadings(readings);

        expect(result.length, 1);
        expect(result[0].timestamp, DateTime(2024, 1, 1));
        expect(result[0].value, 50.0);
      });

      test('empty list returns empty', () {
        expect(fromGasReadings([]), isEmpty);
      });
    });

    group('fromWaterReadings', () {
      test('maps fields correctly', () {
        final readings = [
          WaterReading(
            id: 1,
            waterMeterId: 1,
            timestamp: DateTime(2024, 1, 1),
            valueCubicMeters: 30.0,
            isReset: false,
          ),
        ];

        final result = fromWaterReadings(readings);

        expect(result.length, 1);
        expect(result[0].value, 30.0);
      });

      test('empty list returns empty', () {
        expect(fromWaterReadings([]), isEmpty);
      });
    });

    group('fromHeatingReadings', () {
      test('maps fields correctly', () {
        final readings = [
          HeatingReading(
            id: 1,
            heatingMeterId: 1,
            timestamp: DateTime(2024, 1, 1),
            value: 75.5,
            isReset: false,
          ),
        ];

        final result = fromHeatingReadings(readings);

        expect(result.length, 1);
        expect(result[0].value, 75.5);
      });

      test('empty list returns empty', () {
        expect(fromHeatingReadings([]), isEmpty);
      });
    });

    test('preserves order across all converters', () {
      final electricityReadings = [
        ElectricityReading(
            id: 1,
            householdId: 1,
            timestamp: DateTime(2024, 3, 1),
            valueKwh: 300.0,
            isReset: false),
        ElectricityReading(
            id: 2,
            householdId: 1,
            timestamp: DateTime(2024, 1, 1),
            valueKwh: 100.0,
            isReset: false),
      ];

      final result = fromElectricityReadings(electricityReadings);

      // Order should be preserved (not sorted)
      expect(result[0].value, 300.0);
      expect(result[1].value, 100.0);
    });

    group('resetPointsFromXxx', () {
      test('electricity maps reset markers', () {
        final points = resetPointsFromElectricity([
          ElectricityReading(
            id: 1,
            householdId: 1,
            timestamp: DateTime(2026, 5, 29),
            valueKwh: 4419.0,
            isReset: false,
          ),
          ElectricityReading(
            id: 2,
            householdId: 1,
            timestamp: DateTime(2026, 7, 25),
            valueKwh: 51.0,
            isReset: true,
            previousMeterValue: 4500.0,
          ),
        ]);

        expect(points.length, 2);
        expect(points[0].isReset, false);
        expect(points[0].previousMeterValue, isNull);
        expect(points[1].value, 51.0);
        expect(points[1].isReset, true);
        expect(points[1].previousMeterValue, 4500.0);
      });

      test('gas maps reset markers', () {
        final points = resetPointsFromGas([
          GasReading(
            id: 1,
            householdId: 1,
            timestamp: DateTime(2026, 1, 1),
            valueCubicMeters: 12.0,
            isReset: true,
          ),
        ]);
        expect(points.single.isReset, true);
        expect(points.single.previousMeterValue, isNull);
        expect(points.single.value, 12.0);
      });

      test('water maps reset markers', () {
        final points = resetPointsFromWater([
          WaterReading(
            id: 1,
            waterMeterId: 1,
            timestamp: DateTime(2026, 1, 1),
            valueCubicMeters: 7.0,
            isReset: true,
            previousMeterValue: 300.0,
          ),
        ]);
        expect(points.single.value, 7.0);
        expect(points.single.previousMeterValue, 300.0);
      });

      test('heating maps reset markers', () {
        final points = resetPointsFromHeating([
          HeatingReading(
            id: 1,
            heatingMeterId: 1,
            timestamp: DateTime(2026, 1, 1),
            value: 3.0,
            isReset: false,
          ),
        ]);
        expect(points.single.value, 3.0);
        expect(points.single.isReset, false);
      });

      test('empty lists return empty', () {
        expect(resetPointsFromElectricity([]), isEmpty);
        expect(resetPointsFromGas([]), isEmpty);
        expect(resetPointsFromWater([]), isEmpty);
        expect(resetPointsFromHeating([]), isEmpty);
      });
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:valtra/services/interpolation/reset_segments.dart';

/// Helper to build a ResetPoint tersely.
({DateTime timestamp, double value, bool isReset, double? previousMeterValue})
    rp(DateTime t, double v, {bool isReset = false, double? prev}) =>
        (timestamp: t, value: v, isReset: isReset, previousMeterValue: prev);

void main() {
  group('toContinuousRuns', () {
    test('empty input returns empty', () {
      expect(toContinuousRuns([]), isEmpty);
    });

    test('no resets returns a single run identical to input', () {
      final runs = toContinuousRuns([
        rp(DateTime(2026, 1, 1), 100),
        rp(DateTime(2026, 2, 1), 150),
        rp(DateTime(2026, 3, 1), 220),
      ]);

      expect(runs.length, 1);
      expect(runs.first.map((p) => p.value), [100, 150, 220]);
    });

    test('bridge reset yields one continuous run with correct cross-delta', () {
      // Real-world example: 4419 -> reset 51 with old final value 4500.
      final runs = toContinuousRuns([
        rp(DateTime(2026, 5, 29), 4419),
        rp(DateTime(2026, 7, 25), 51, isReset: true, prev: 4500),
      ]);

      expect(runs.length, 1);
      final run = runs.first;
      expect(run[0].value, 4419);
      // virtual = 51 + offset(4500) = 4551
      expect(run[1].value, 4551);
      // cross-reset delta = 4551 - 4419 = 132 = (4500-4419) + 51
      expect(run[1].value - run[0].value, 132);
    });

    test('gap reset yields two separate runs', () {
      final runs = toContinuousRuns([
        rp(DateTime(2026, 5, 29), 4419),
        rp(DateTime(2026, 7, 25), 51, isReset: true), // prev omitted -> gap
      ]);

      expect(runs.length, 2);
      expect(runs[0].map((p) => p.value), [4419]);
      expect(runs[1].map((p) => p.value), [51]);
    });

    test('reset flagged on the very first reading is a plain start point', () {
      final runs = toContinuousRuns([
        rp(DateTime(2026, 1, 1), 0, isReset: true, prev: 9999),
        rp(DateTime(2026, 2, 1), 30),
      ]);

      expect(runs.length, 1);
      // Offset must NOT be applied for a first-reading reset.
      expect(runs.first.map((p) => p.value), [0, 30]);
    });

    test('multiple bridge resets accumulate offsets', () {
      final runs = toContinuousRuns([
        rp(DateTime(2026, 1, 1), 100),
        rp(DateTime(2026, 3, 1), 10, isReset: true, prev: 200), // offset 200
        rp(DateTime(2026, 5, 1), 5, isReset: true, prev: 80), // offset 280
      ]);

      expect(runs.length, 1);
      final run = runs.first;
      expect(run[0].value, 100);
      expect(run[1].value, 210); // 10 + 200
      expect(run[2].value, 285); // 5 + 280
    });

    test('bridge after gap starts fresh offset in the new run', () {
      final runs = toContinuousRuns([
        rp(DateTime(2026, 1, 1), 100),
        rp(DateTime(2026, 3, 1), 10, isReset: true), // gap -> new run
        rp(DateTime(2026, 5, 1), 5, isReset: true, prev: 50), // bridge within run 2
      ]);

      expect(runs.length, 2);
      expect(runs[0].map((p) => p.value), [100]);
      // Run 2: 10 (offset 0), then 5 + 50 = 55.
      expect(runs[1].map((p) => p.value), [10, 55]);
    });

    test('unsorted input is sorted ascending in output', () {
      final runs = toContinuousRuns([
        rp(DateTime(2026, 3, 1), 220),
        rp(DateTime(2026, 1, 1), 100),
        rp(DateTime(2026, 2, 1), 150),
      ]);

      expect(runs.length, 1);
      expect(runs.first.map((p) => p.timestamp), [
        DateTime(2026, 1, 1),
        DateTime(2026, 2, 1),
        DateTime(2026, 3, 1),
      ]);
      expect(runs.first.map((p) => p.value), [100, 150, 220]);
    });
  });
}

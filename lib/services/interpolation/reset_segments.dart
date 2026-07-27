import 'models.dart';

/// Converts raw readings (with reset markers) into a list of continuous
/// "runs". Each run is a monotonic virtual series (`rawValue + offset`) that
/// is safe to feed to [InterpolationService] unchanged.
///
/// - **Bridged reset** (`previousMeterValue != null`): the reading stays in the
///   SAME run; `offset` grows by `previousMeterValue` so the virtual series is
///   continuous across the meter change. The existing `end.value - start.value`
///   consumption math then yields the correct cross-reset consumption.
/// - **Gap reset** (`previousMeterValue == null`): the current run is closed and
///   a NEW run starts at the raw value (offset reset to 0). The period between
///   the two runs is intentionally not interpolated (a gap).
/// - A reset flagged on the very FIRST reading is treated as a plain start
///   point (there is no prior segment to bridge or gap from).
///
/// Input need not be sorted; each output run is ascending by timestamp.
///
/// Worked example: `[(t1, 4419, false, null), (t2, 51, true, 4500)]`
/// → single run `[(t1, 4419), (t2, 4551)]`; cross-reset delta = 4551 − 4419
/// = 132 = (4500 − 4419) + 51. With `previousMeterValue: null` instead, the
/// output is two runs `[[(t1, 4419)], [(t2, 51)]]`.
List<List<ReadingPoint>> toContinuousRuns(List<ResetPoint> readings) {
  if (readings.isEmpty) return [];

  final sorted = [...readings]
    ..sort((a, b) => a.timestamp.compareTo(b.timestamp));

  final runs = <List<ReadingPoint>>[];
  var current = <ReadingPoint>[];
  var offset = 0.0;

  for (final r in sorted) {
    final isFirst = current.isEmpty;

    if (r.isReset && !isFirst) {
      if (r.previousMeterValue != null) {
        // Bridge: extend the current run continuously.
        offset += r.previousMeterValue!;
        current.add((timestamp: r.timestamp, value: r.value + offset));
      } else {
        // Gap: close the current run and start a fresh, independent one.
        runs.add(current);
        current = <ReadingPoint>[];
        offset = 0.0;
        current.add((timestamp: r.timestamp, value: r.value));
      }
    } else {
      // Normal reading, or a reset flagged on the very first reading.
      current.add((timestamp: r.timestamp, value: r.value + offset));
    }
  }

  if (current.isNotEmpty) runs.add(current);
  return runs;
}

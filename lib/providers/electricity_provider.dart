import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../database/app_database.dart';
import '../database/daos/electricity_dao.dart';
import '../services/interpolation/interpolation_service.dart';
import '../services/interpolation/models.dart';
import '../services/interpolation/reading_converters.dart';
import '../services/interpolation/reset_segments.dart';

/// Represents a reading with its calculated delta from the previous reading.
class ReadingWithDelta {
  final ElectricityReading reading;
  final double? deltaKwh;

  const ReadingWithDelta({required this.reading, this.deltaKwh});
}

/// Manages electricity reading state including CRUD operations and delta calculations.
class ElectricityProvider extends ChangeNotifier {
  final ElectricityDao _dao;
  final InterpolationService _interpolationService;

  List<ElectricityReading> _readings = [];
  int? _householdId;
  StreamSubscription<List<ElectricityReading>>? _readingsSubscription;
  bool _showInterpolatedValues = false;

  ElectricityProvider(this._dao, {InterpolationService? interpolationService})
      : _interpolationService =
            interpolationService ?? InterpolationService();

  /// Whether interpolated values are currently shown in the reading list.
  bool get showInterpolatedValues => _showInterpolatedValues;

  /// Toggle showing/hiding interpolated boundary values in the reading list.
  void toggleInterpolatedValues() {
    _showInterpolatedValues = !_showInterpolatedValues;
    notifyListeners();
  }

  /// List of all readings for the current household (newest first).
  List<ElectricityReading> get readings => List.unmodifiable(_readings);

  /// List of readings with calculated deltas.
  List<ReadingWithDelta> get readingsWithDeltas {
    if (_readings.isEmpty) return [];

    final result = <ReadingWithDelta>[];

    // Readings are sorted newest first, so iterate in order
    for (var i = 0; i < _readings.length; i++) {
      final current = _readings[i];

      // Previous reading is the next one in the list (older)
      final previous = i + 1 < _readings.length ? _readings[i + 1] : null;

      result.add(ReadingWithDelta(
        reading: current,
        deltaKwh: _deltaFor(current, previous),
      ));
    }

    return result;
  }

  /// Computes the delta from [previous] to [current], accounting for meter
  /// resets. A bridged reset (old final value known) yields the true crossing
  /// consumption; a gap reset yields null (list shows a "new counter" label).
  double? _deltaFor(ElectricityReading current, ElectricityReading? previous) {
    if (previous == null) return null;
    if (current.isReset) {
      final prevMeter = current.previousMeterValue;
      if (prevMeter == null) return null; // gap
      return (prevMeter - previous.valueKwh) + current.valueKwh; // bridge
    }
    return current.valueKwh - previous.valueKwh;
  }

  /// List of display items that may include interpolated boundary values.
  ///
  /// When [showInterpolatedValues] is true, interpolated 1st-of-month
  /// boundary values are merged into the list alongside real readings.
  /// When false, only real readings are returned.
  List<ReadingDisplayItem> get displayItems {
    if (_readings.isEmpty) return [];

    // Build real reading items (newest first)
    final realItems = <ReadingDisplayItem>[];
    for (var i = 0; i < _readings.length; i++) {
      final current = _readings[i];
      final previous = i + 1 < _readings.length ? _readings[i + 1] : null;

      realItems.add(ReadingDisplayItem(
        timestamp: current.timestamp,
        value: current.valueKwh,
        isInterpolated: false,
        delta: _deltaFor(current, previous),
        readingId: current.id,
        isReset: current.isReset,
        resetBridged: current.isReset && current.previousMeterValue != null,
      ));
    }

    if (!_showInterpolatedValues || _readings.length < 2) {
      return realItems;
    }

    // Compute interpolated boundaries per reset-run so a reset never produces
    // a spurious boundary spanning a gap, and bridged resets stay continuous.
    final runs = toContinuousRuns(resetPointsFromElectricity(_readings));

    final boundaryByMonth = <DateTime, double>{};
    final interpolatedBoundaries = <TimestampedValue>[];
    for (final run in runs) {
      if (run.length < 2) continue;
      final rangeStart = DateTime(run.first.timestamp.year,
          run.first.timestamp.month, 1);
      final rangeEnd =
          DateTime(run.last.timestamp.year, run.last.timestamp.month + 1, 1);
      final boundaries = _interpolationService.getMonthlyBoundaries(
        readings: run,
        rangeStart: rangeStart,
        rangeEnd: rangeEnd,
      );
      for (final b in boundaries) {
        boundaryByMonth[b.timestamp] = b.value;
        if (b.isInterpolated) interpolatedBoundaries.add(b);
      }
    }

    final interpolatedItems = interpolatedBoundaries.map((b) {
      final prevMonth = DateTime(b.timestamp.year, b.timestamp.month - 1, 1);
      final prevValue = boundaryByMonth[prevMonth];
      final delta = prevValue != null ? b.value - prevValue : null;
      return ReadingDisplayItem(
        timestamp: b.timestamp,
        value: b.value,
        isInterpolated: true,
        delta: delta != null && delta > 0 ? delta : null,
      );
    }).toList();

    // Merge and sort newest first
    final merged = [...realItems, ...interpolatedItems];
    merged.sort((a, b) => b.timestamp.compareTo(a.timestamp));

    return merged;
  }

  /// The currently selected household ID.
  int? get householdId => _householdId;

  /// Sets the household ID and refreshes readings.
  void setHouseholdId(int? householdId) {
    if (_householdId == householdId) return;

    _householdId = householdId;
    _readingsSubscription?.cancel();

    if (householdId == null) {
      _readings = [];
      notifyListeners();
      return;
    }

    _readingsSubscription = _dao.watchReadingsForHousehold(householdId).listen(
      (readings) {
        _readings = readings;
        notifyListeners();
      },
    );
  }

  /// Adds a new reading for the current household.
  Future<int> addReading(DateTime timestamp, double valueKwh) async {
    if (_householdId == null) {
      throw StateError('No household selected');
    }

    return _dao.insertReading(ElectricityReadingsCompanion.insert(
      householdId: _householdId!,
      timestamp: timestamp,
      valueKwh: valueKwh,
    ));
  }

  /// Adds a new reading that marks a meter reset (new counter segment).
  ///
  /// [previousMeterValue] is the final value of the old meter before removal:
  /// non-null bridges consumption across the reset, null leaves a gap.
  Future<int> addReadingWithReset(
    DateTime timestamp,
    double valueKwh, {
    double? previousMeterValue,
  }) async {
    if (_householdId == null) {
      throw StateError('No household selected');
    }

    return _dao.insertReading(ElectricityReadingsCompanion.insert(
      householdId: _householdId!,
      timestamp: timestamp,
      valueKwh: valueKwh,
      isReset: const Value(true),
      previousMeterValue: Value(previousMeterValue),
    ));
  }

  /// Updates an existing reading.
  Future<bool> updateReading(int id, DateTime timestamp, double valueKwh) {
    return _dao.updateReading(ElectricityReadingsCompanion(
      id: Value(id),
      timestamp: Value(timestamp),
      valueKwh: Value(valueKwh),
    ));
  }

  /// Updates an existing reading, marking it as a meter reset.
  Future<bool> updateReadingWithReset(
    int id,
    DateTime timestamp,
    double valueKwh, {
    double? previousMeterValue,
  }) {
    return _dao.updateReading(ElectricityReadingsCompanion(
      id: Value(id),
      timestamp: Value(timestamp),
      valueKwh: Value(valueKwh),
      isReset: const Value(true),
      previousMeterValue: Value(previousMeterValue),
    ));
  }

  /// Deletes a reading by ID.
  Future<void> deleteReading(int id) {
    return _dao.deleteReading(id);
  }

  /// Checks whether [value] is lower than the previous reading (a reset
  /// candidate). Returns the previous reading's value if so, else null.
  /// Ignores the reading being edited ([excludeId]).
  Future<double?> checkResetCandidate(
    double value,
    DateTime timestamp, {
    int? excludeId,
  }) async {
    if (_householdId == null) return null;
    final previous = await _dao.getPreviousReading(_householdId!, timestamp);
    if (previous != null &&
        previous.id != excludeId &&
        value < previous.valueKwh) {
      return previous.valueKwh;
    }
    return null;
  }

  /// Validates a reading value against the NEXT reading (edit-mode upper bound).
  ///
  /// The "lower than previous" case is no longer an error here — it is handled
  /// as a possible meter reset via [checkResetCandidate]. Returns the boundary
  /// value as a raw double if invalid, null if valid.
  Future<double?> validateReading(
    double value,
    DateTime timestamp, {
    int? excludeId,
  }) async {
    if (_householdId == null) return null;

    // In edit mode, ensure the value doesn't exceed the next reading — unless
    // that next reading starts a new segment (a reset), where the drop is
    // expected and must not be treated as an upper-bound violation.
    if (excludeId != null) {
      final next = await _dao.getNextReading(_householdId!, timestamp);
      if (next != null &&
          next.id != excludeId &&
          !next.isReset &&
          next.valueKwh < value) {
        return next.valueKwh;
      }
    }

    return null;
  }

  /// Gets the latest reading for validation purposes.
  Future<ElectricityReading?> getLatestReading() {
    if (_householdId == null) return Future.value(null);
    return _dao.getLatestReading(_householdId!);
  }

  @override
  void dispose() {
    _readingsSubscription?.cancel();
    super.dispose();
  }
}

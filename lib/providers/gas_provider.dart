import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../database/app_database.dart';
import '../database/daos/gas_dao.dart';
import '../services/interpolation/interpolation_service.dart';
import '../services/interpolation/models.dart';
import '../services/interpolation/reading_converters.dart';
import '../services/interpolation/reset_segments.dart';

/// Represents a reading with its calculated delta from the previous reading.
class GasReadingWithDelta {
  final GasReading reading;
  final double? deltaCubicMeters;

  const GasReadingWithDelta({required this.reading, this.deltaCubicMeters});
}

/// Manages gas reading state including CRUD operations and delta calculations.
class GasProvider extends ChangeNotifier {
  final GasDao _dao;
  final InterpolationService _interpolationService;

  List<GasReading> _readings = [];
  int? _householdId;
  StreamSubscription<List<GasReading>>? _readingsSubscription;
  bool _showInterpolatedValues = false;

  GasProvider(this._dao, {InterpolationService? interpolationService})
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
  List<GasReading> get readings => List.unmodifiable(_readings);

  /// List of readings with calculated deltas.
  List<GasReadingWithDelta> get readingsWithDeltas {
    if (_readings.isEmpty) return [];

    final result = <GasReadingWithDelta>[];

    // Readings are sorted newest first, so iterate in order
    for (var i = 0; i < _readings.length; i++) {
      final current = _readings[i];

      // Previous reading is the next one in the list (older)
      final previous = i + 1 < _readings.length ? _readings[i + 1] : null;

      result.add(GasReadingWithDelta(
        reading: current,
        deltaCubicMeters: _deltaFor(current, previous),
      ));
    }

    return result;
  }

  /// Computes the delta from [previous] to [current], accounting for meter
  /// resets. Bridged reset yields the true crossing consumption; gap reset
  /// yields null.
  double? _deltaFor(GasReading current, GasReading? previous) {
    if (previous == null) return null;
    if (current.isReset) {
      final prevMeter = current.previousMeterValue;
      if (prevMeter == null) return null; // gap
      return (prevMeter - previous.valueCubicMeters) +
          current.valueCubicMeters; // bridge
    }
    return current.valueCubicMeters - previous.valueCubicMeters;
  }

  /// List of display items that may include interpolated boundary values.
  List<ReadingDisplayItem> get displayItems {
    if (_readings.isEmpty) return [];

    final realItems = <ReadingDisplayItem>[];
    for (var i = 0; i < _readings.length; i++) {
      final current = _readings[i];
      final previous = i + 1 < _readings.length ? _readings[i + 1] : null;

      realItems.add(ReadingDisplayItem(
        timestamp: current.timestamp,
        value: current.valueCubicMeters,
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

    // Compute interpolated boundaries per reset-run.
    final runs = toContinuousRuns(resetPointsFromGas(_readings));

    final boundaryByMonth = <DateTime, double>{};
    final interpolatedBoundaries = <TimestampedValue>[];
    for (final run in runs) {
      if (run.length < 2) continue;
      final rangeStart =
          DateTime(run.first.timestamp.year, run.first.timestamp.month, 1);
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
  Future<int> addReading(DateTime timestamp, double valueCubicMeters) async {
    if (_householdId == null) {
      throw StateError('No household selected');
    }

    return _dao.insertReading(GasReadingsCompanion.insert(
      householdId: _householdId!,
      timestamp: timestamp,
      valueCubicMeters: valueCubicMeters,
    ));
  }

  /// Adds a new reading that marks a meter reset (new counter segment).
  Future<int> addReadingWithReset(
    DateTime timestamp,
    double valueCubicMeters, {
    double? previousMeterValue,
  }) async {
    if (_householdId == null) {
      throw StateError('No household selected');
    }

    return _dao.insertReading(GasReadingsCompanion.insert(
      householdId: _householdId!,
      timestamp: timestamp,
      valueCubicMeters: valueCubicMeters,
      isReset: const Value(true),
      previousMeterValue: Value(previousMeterValue),
    ));
  }

  /// Updates an existing reading.
  Future<bool> updateReading(
      int id, DateTime timestamp, double valueCubicMeters) {
    return _dao.updateReading(GasReadingsCompanion(
      id: Value(id),
      timestamp: Value(timestamp),
      valueCubicMeters: Value(valueCubicMeters),
    ));
  }

  /// Updates an existing reading, marking it as a meter reset.
  Future<bool> updateReadingWithReset(
    int id,
    DateTime timestamp,
    double valueCubicMeters, {
    double? previousMeterValue,
  }) {
    return _dao.updateReading(GasReadingsCompanion(
      id: Value(id),
      timestamp: Value(timestamp),
      valueCubicMeters: Value(valueCubicMeters),
      isReset: const Value(true),
      previousMeterValue: Value(previousMeterValue),
    ));
  }

  /// Deletes a reading by ID.
  Future<void> deleteReading(int id) {
    return _dao.deleteReading(id);
  }

  /// Checks whether [value] is lower than the previous reading (reset candidate).
  Future<double?> checkResetCandidate(
    double value,
    DateTime timestamp, {
    int? excludeId,
  }) async {
    if (_householdId == null) return null;
    final previous = await _dao.getPreviousReading(_householdId!, timestamp);
    if (previous != null &&
        previous.id != excludeId &&
        value < previous.valueCubicMeters) {
      return previous.valueCubicMeters;
    }
    return null;
  }

  /// Validates a reading value against the NEXT reading (edit-mode upper bound).
  Future<double?> validateReading(
    double value,
    DateTime timestamp, {
    int? excludeId,
  }) async {
    if (_householdId == null) return null;

    if (excludeId != null) {
      final next = await _dao.getNextReading(_householdId!, timestamp);
      if (next != null &&
          next.id != excludeId &&
          !next.isReset &&
          next.valueCubicMeters < value) {
        return next.valueCubicMeters;
      }
    }

    return null;
  }

  /// Gets the latest reading for validation purposes.
  Future<GasReading?> getLatestReading() {
    if (_householdId == null) return Future.value(null);
    return _dao.getLatestReading(_householdId!);
  }

  @override
  void dispose() {
    _readingsSubscription?.cancel();
    super.dispose();
  }
}

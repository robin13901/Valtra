import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../database/app_database.dart';
import '../database/daos/water_dao.dart';
import '../database/tables.dart';
import '../services/interpolation/interpolation_service.dart';
import '../services/interpolation/models.dart';
import '../services/interpolation/reading_converters.dart';
import '../services/interpolation/reset_segments.dart';

/// Represents a reading with its calculated delta from the previous reading.
class WaterReadingWithDelta {
  final WaterReading reading;
  final double? deltaCubicMeters;

  const WaterReadingWithDelta({required this.reading, this.deltaCubicMeters});
}

/// Manages water meter and reading state including CRUD operations and delta calculations.
class WaterProvider extends ChangeNotifier {
  final WaterDao _dao;
  final InterpolationService _interpolationService;

  List<WaterMeter> _meters = [];
  final Map<int, List<WaterReading>> _readingsByMeter = {};
  final Map<int, StreamSubscription<List<WaterReading>>> _readingSubscriptions =
      {};
  int? _householdId;
  int? _selectedMeterId;
  StreamSubscription<List<WaterMeter>>? _metersSubscription;
  bool _showInterpolatedValues = false;

  WaterProvider(this._dao, {InterpolationService? interpolationService})
      : _interpolationService =
            interpolationService ?? InterpolationService();

  /// Whether interpolated values are currently shown in the reading list.
  bool get showInterpolatedValues => _showInterpolatedValues;

  /// Toggle showing/hiding interpolated boundary values in the reading list.
  void toggleInterpolatedValues() {
    _showInterpolatedValues = !_showInterpolatedValues;
    notifyListeners();
  }

  /// List of all water meters for the current household.
  List<WaterMeter> get meters => List.unmodifiable(_meters);

  /// The currently selected household ID.
  int? get householdId => _householdId;

  /// The currently selected meter ID.
  int? get selectedMeterId => _selectedMeterId;

  /// Sets the household ID and refreshes meters.
  void setHouseholdId(int? householdId) {
    if (_householdId == householdId) return;

    _householdId = householdId;
    _selectedMeterId = null;
    _metersSubscription?.cancel();
    _cancelAllReadingSubscriptions();
    _readingsByMeter.clear();

    if (householdId == null) {
      _meters = [];
      notifyListeners();
      return;
    }

    _metersSubscription = _dao.watchMetersForHousehold(householdId).listen(
      (meters) {
        _meters = meters;
        // Subscribe to readings for each meter
        for (final meter in meters) {
          _subscribeToReadings(meter.id);
        }
        notifyListeners();
      },
    );
  }

  /// Sets the selected meter ID.
  void setSelectedMeterId(int? meterId) {
    if (_selectedMeterId == meterId) return;
    _selectedMeterId = meterId;
    notifyListeners();
  }

  void _subscribeToReadings(int meterId) {
    if (_readingSubscriptions.containsKey(meterId)) return;

    _readingSubscriptions[meterId] =
        _dao.watchReadingsForMeter(meterId).listen((readings) {
      _readingsByMeter[meterId] = readings;
      notifyListeners();
    });
  }

  void _cancelAllReadingSubscriptions() {
    for (final subscription in _readingSubscriptions.values) {
      subscription.cancel();
    }
    _readingSubscriptions.clear();
  }

  // ============== Meter Operations ==============

  /// Adds a new water meter.
  Future<int> addMeter(String name, WaterMeterType type) async {
    if (_householdId == null) {
      throw StateError('No household selected');
    }

    return _dao.insertMeter(WaterMetersCompanion.insert(
      householdId: _householdId!,
      name: name,
      type: type,
    ));
  }

  /// Updates an existing water meter.
  Future<bool> updateMeter(int id, String name, WaterMeterType type) {
    return _dao.updateMeter(WaterMetersCompanion(
      id: Value(id),
      name: Value(name),
      type: Value(type),
    ));
  }

  /// Deletes a water meter and all its readings.
  Future<void> deleteMeter(int id) async {
    // Cancel reading subscription for this meter
    _readingSubscriptions[id]?.cancel();
    _readingSubscriptions.remove(id);
    _readingsByMeter.remove(id);

    if (_selectedMeterId == id) {
      _selectedMeterId = null;
    }

    await _dao.deleteMeter(id);
  }

  /// Gets the count of readings for a water meter.
  Future<int> getReadingCountForMeter(int meterId) {
    return _dao.getReadingCountForMeter(meterId);
  }

  // ============== Reading Operations ==============

  /// Adds a new reading for a water meter.
  Future<int> addReading(int meterId, DateTime timestamp, double valueCubicMeters) {
    return _dao.insertReading(WaterReadingsCompanion.insert(
      waterMeterId: meterId,
      timestamp: timestamp,
      valueCubicMeters: valueCubicMeters,
    ));
  }

  /// Adds a new reading that marks a meter reset (new counter segment).
  Future<int> addReadingWithReset(
    int meterId,
    DateTime timestamp,
    double valueCubicMeters, {
    double? previousMeterValue,
  }) {
    return _dao.insertReading(WaterReadingsCompanion.insert(
      waterMeterId: meterId,
      timestamp: timestamp,
      valueCubicMeters: valueCubicMeters,
      isReset: const Value(true),
      previousMeterValue: Value(previousMeterValue),
    ));
  }

  /// Updates an existing reading.
  Future<bool> updateReading(
      int id, DateTime timestamp, double valueCubicMeters) {
    return _dao.updateReading(WaterReadingsCompanion(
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
    return _dao.updateReading(WaterReadingsCompanion(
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

  /// Gets readings for a meter with calculated deltas.
  List<WaterReadingWithDelta> getReadingsWithDeltas(int meterId) {
    final readings = _readingsByMeter[meterId] ?? [];
    if (readings.isEmpty) return [];

    final result = <WaterReadingWithDelta>[];

    // Readings are sorted newest first, so iterate in order
    for (var i = 0; i < readings.length; i++) {
      final current = readings[i];

      // Previous reading is the next one in the list (older)
      final previous = i + 1 < readings.length ? readings[i + 1] : null;

      result.add(WaterReadingWithDelta(
        reading: current,
        deltaCubicMeters: _deltaFor(current, previous),
      ));
    }

    return result;
  }

  /// Computes the delta from [previous] to [current], accounting for meter
  /// resets. Bridged reset yields the true crossing consumption; gap reset
  /// yields null.
  double? _deltaFor(WaterReading current, WaterReading? previous) {
    if (previous == null) return null;
    if (current.isReset) {
      final prevMeter = current.previousMeterValue;
      if (prevMeter == null) return null; // gap
      return (prevMeter - previous.valueCubicMeters) +
          current.valueCubicMeters; // bridge
    }
    return current.valueCubicMeters - previous.valueCubicMeters;
  }

  /// Gets display items for a meter that may include interpolated values.
  List<ReadingDisplayItem> getDisplayItems(int meterId) {
    final readings = _readingsByMeter[meterId] ?? [];
    if (readings.isEmpty) return [];

    final realItems = <ReadingDisplayItem>[];
    for (var i = 0; i < readings.length; i++) {
      final current = readings[i];
      final previous = i + 1 < readings.length ? readings[i + 1] : null;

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

    if (!_showInterpolatedValues || readings.length < 2) {
      return realItems;
    }

    // Compute interpolated boundaries per reset-run.
    final runs = toContinuousRuns(resetPointsFromWater(readings));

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

  /// Gets the latest reading for a water meter.
  Future<WaterReading?> getLatestReading(int meterId) {
    return _dao.getLatestReading(meterId);
  }

  /// Checks whether [value] is lower than the previous reading (reset candidate).
  Future<double?> checkResetCandidate(
    int meterId,
    double value,
    DateTime timestamp, {
    int? excludeId,
  }) async {
    final previous = await _dao.getPreviousReading(meterId, timestamp);
    if (previous != null &&
        previous.id != excludeId &&
        value < previous.valueCubicMeters) {
      return previous.valueCubicMeters;
    }
    return null;
  }

  /// Validates a reading value against the NEXT reading (edit-mode upper bound).
  Future<double?> validateReading(
    int meterId,
    double value,
    DateTime timestamp, {
    int? excludeId,
  }) async {
    // Only check the upper bound in edit mode; skip when the next reading
    // starts a new segment (a reset), where the drop is expected.
    if (excludeId != null) {
      final next = await _dao.getNextReading(meterId, timestamp);
      if (next != null &&
          next.id != excludeId &&
          !next.isReset &&
          next.valueCubicMeters < value) {
        return next.valueCubicMeters;
      }
    }

    return null;
  }

  @override
  void dispose() {
    _metersSubscription?.cancel();
    _cancelAllReadingSubscriptions();
    super.dispose();
  }
}

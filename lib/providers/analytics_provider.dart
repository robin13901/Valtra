import 'dart:async';

import 'package:flutter/material.dart';

import '../database/daos/electricity_dao.dart';
import '../database/daos/gas_dao.dart';
import '../database/daos/heating_dao.dart';
import '../database/daos/household_dao.dart';
import '../database/daos/water_dao.dart';
import '../providers/interpolation_settings_provider.dart';
import '../providers/cost_config_provider.dart';
import '../database/tables.dart';
import '../services/analytics/analytics_models.dart';
import '../services/gas_conversion_service.dart';
import '../services/interpolation/interpolation_service.dart';
import '../services/interpolation/models.dart';
import '../services/interpolation/reading_converters.dart';
import '../services/interpolation/reset_segments.dart';
import '../widgets/charts/household_comparison_chart.dart';

/// Orchestrates analytics data across all meter types.
///
/// Combines DAOs, interpolation, and gas conversion to produce
/// chart-ready data for the analytics hub and detail screens.
class AnalyticsProvider extends ChangeNotifier {
  final ElectricityDao _electricityDao;
  final GasDao _gasDao;
  final WaterDao _waterDao;
  final HeatingDao _heatingDao;
  final HouseholdDao _householdDao;
  final InterpolationService _interpolationService;
  final GasConversionService _gasConversionService;
  final InterpolationSettingsProvider _settingsProvider;
  final CostConfigProvider _costConfigProvider;

  int? _householdId;
  bool _disposed = false;
  Timer? _reloadDebounce;
  DateTime _selectedMonth =
      DateTime(DateTime.now().year, DateTime.now().month, 1);
  MeterType _selectedMeterType = MeterType.electricity;
  int _selectedYear = DateTime.now().year;

  // Computed state
  MonthlyAnalyticsData? _monthlyData;
  YearlyAnalyticsData? _yearlyData;
  Map<MeterType, MeterTypeSummary> _overviewSummaries = {};
  bool _isLoading = false;
  List<HouseholdChartData> _householdComparisonData = [];
  List<HouseholdChartData> _allTimeHouseholdData = [];

  AnalyticsProvider({
    required ElectricityDao electricityDao,
    required GasDao gasDao,
    required WaterDao waterDao,
    required HeatingDao heatingDao,
    required HouseholdDao householdDao,
    required InterpolationService interpolationService,
    required GasConversionService gasConversionService,
    required InterpolationSettingsProvider settingsProvider,
    required CostConfigProvider costConfigProvider,
  })  : _electricityDao = electricityDao,
        _gasDao = gasDao,
        _waterDao = waterDao,
        _heatingDao = heatingDao,
        _householdDao = householdDao,
        _interpolationService = interpolationService,
        _gasConversionService = gasConversionService,
        _settingsProvider = settingsProvider,
        _costConfigProvider = costConfigProvider;

  @override
  void dispose() {
    _disposed = true;
    _reloadDebounce?.cancel();
    super.dispose();
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  /// Reloads the currently displayed analytics (overview + monthly + yearly)
  /// for the active household/meter type/month/year.
  ///
  /// Debounced so that a single underlying data change (which may notify
  /// several reading providers within one frame) triggers at most one reload
  /// cycle. Call this whenever readings change so the Analyse tab reflects
  /// list-tab edits immediately without re-entering the screen.
  void reloadCurrent() {
    if (_disposed || _householdId == null) return;
    _reloadDebounce?.cancel();
    _reloadDebounce = Timer(const Duration(milliseconds: 150), () {
      if (_disposed || _householdId == null) return;
      _loadOverview();
      _loadMonthlyData();
      _loadYearlyData();
    });
  }

  // Getters
  int? get householdId => _householdId;
  DateTime get selectedMonth => _selectedMonth;
  MeterType get selectedMeterType => _selectedMeterType;
  MonthlyAnalyticsData? get monthlyData => _monthlyData;
  YearlyAnalyticsData? get yearlyData => _yearlyData;
  int get selectedYear => _selectedYear;
  Map<MeterType, MeterTypeSummary> get overviewSummaries => _overviewSummaries;
  bool get isLoading => _isLoading;
  List<HouseholdChartData> get householdComparisonData => _householdComparisonData;
  List<HouseholdChartData> get allTimeHouseholdData => _allTimeHouseholdData;

  void setHouseholdId(int? id) {
    if (_householdId == id) return;
    _householdId = id;
    notifyListeners();
    if (id != null) {
      _loadOverview();
    } else {
      _overviewSummaries = {};
      _monthlyData = null;
      _yearlyData = null;
      notifyListeners();
    }
  }

  void setSelectedMonth(DateTime month) {
    _selectedMonth = DateTime(month.year, month.month, 1);
    notifyListeners();
    _loadMonthlyData();
  }

  void setSelectedMeterType(MeterType type) {
    _selectedMeterType = type;
    notifyListeners();
    _loadMonthlyData();
    _loadYearlyData();
  }

  /// Re-load data if the active meter type doesn't match [type].
  ///
  /// Call from screen `build` methods to handle the case where Navigator
  /// pops back to a screen whose `initState` already ran with a different type.
  void ensureMeterType(MeterType type) {
    if (_selectedMeterType == type) return;
    _selectedMeterType = type;
    notifyListeners();
    _loadMonthlyData();
    _loadYearlyData();
  }

  void navigateMonth(int delta) {
    _selectedMonth =
        DateTime(_selectedMonth.year, _selectedMonth.month + delta, 1);
    notifyListeners();
    _loadMonthlyData();
  }

  void setSelectedYear(int year) {
    _selectedYear = year;
    notifyListeners();
    _loadYearlyData();
  }

  void navigateYear(int delta) {
    _selectedYear += delta;
    notifyListeners();
    _loadYearlyData();
  }

  /// Load overview summaries for all 4 meter types (analytics hub).
  Future<void> _loadOverview() async {
    if (_householdId == null) return;

    _isLoading = true;
    notifyListeners();

    try {
      final now = DateTime.now();
      final currentMonthStart = DateTime(now.year, now.month, 1);
      // Range: go back 6 months for overview data
      final rangeStart = DateTime(now.year, now.month - 6, 1);
      final rangeEnd = DateTime(now.year, now.month + 1, 1);

      final summaries = <MeterType, MeterTypeSummary>{};

      for (final type in MeterType.values) {
        final readingsPerMeter =
            await _getReadingsPerMeter(type, rangeStart, rangeEnd);

        if (readingsPerMeter.isEmpty) {
          summaries[type] = MeterTypeSummary(
            meterType: type,
            latestMonthConsumption: null,
            hasInterpolation: false,
            unit: unitForMeterType(type),
          );
          continue;
        }

        final consumption = _aggregateMonthlyConsumption(
          readingsPerMeter,
          rangeStart,
          rangeEnd,
        );

        // Find current month consumption
        double? currentConsumption;
        bool hasInterpolation = false;
        for (final period in consumption) {
          if (period.periodStart.year == currentMonthStart.year &&
              period.periodStart.month == currentMonthStart.month) {
            currentConsumption = period.consumption;
            hasInterpolation =
                period.startInterpolated || period.endInterpolated;
            break;
          }
        }

        // Calculate cost for current month if config exists
        // For gas: convert m³ to kWh for cost calculation (cost config uses €/kWh)
        double? latestMonthCost;
        String? currencySymbol;
        final costMeterType = _toCostMeterType(type);
        if (costMeterType != null && currentConsumption != null) {
          final costConsumption = type == MeterType.gas
              ? _gasConversionService.toKwh(
                  currentConsumption,
                  factor: _settingsProvider.gasKwhFactor,
                )
              : currentConsumption;
          final costResult = _costConfigProvider.calculateCost(
            meterType: costMeterType,
            consumption: costConsumption,
            periodStart: currentMonthStart,
            periodEnd: DateTime(now.year, now.month + 1, 1),
          );
          if (costResult != null) {
            latestMonthCost = costResult.totalCost;
            currencySymbol = costResult.currencySymbol;
          }
        }

        summaries[type] = MeterTypeSummary(
          meterType: type,
          latestMonthConsumption: currentConsumption,
          hasInterpolation: hasInterpolation,
          unit: unitForMeterType(type),
          latestMonthCost: latestMonthCost,
          currencySymbol: currencySymbol,
        );
      }

      _overviewSummaries = summaries;
    } catch (e) {
      // Silently handle errors - show empty data
      _overviewSummaries = {};
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Load detailed monthly data for selected meter type + month/range.
  Future<void> _loadMonthlyData() async {
    if (_householdId == null) return;

    _isLoading = true;
    notifyListeners();

    try {
      // Determine date range for data
      final DateTime lineStart = _selectedMonth;
      final DateTime lineEnd =
          DateTime(_selectedMonth.year, _selectedMonth.month + 1, 1);

      // Bar chart range: center selected month in a 12-bar window
      // Clamp future months to not exceed current month
      final now = DateTime.now();
      final currentMonthStart = DateTime(now.year, now.month, 1);
      int monthsAfter = 5;
      final desiredEnd = DateTime(
          _selectedMonth.year, _selectedMonth.month + monthsAfter + 1, 1);
      if (desiredEnd.isAfter(
          DateTime(currentMonthStart.year, currentMonthStart.month + 1, 1))) {
        monthsAfter = (currentMonthStart.year - _selectedMonth.year) * 12 +
            (currentMonthStart.month - _selectedMonth.month);
        if (monthsAfter < 0) monthsAfter = 0;
      }
      final monthsBefore = 11 - monthsAfter;
      final barStart =
          DateTime(_selectedMonth.year, _selectedMonth.month - monthsBefore, 1);
      final barEnd =
          DateTime(_selectedMonth.year, _selectedMonth.month + monthsAfter + 1, 1);

      // Combine range for data fetch (earliest to latest)
      final fetchStart = barStart.isBefore(lineStart) ? barStart : lineStart;
      final fetchEnd = barEnd.isAfter(lineEnd) ? barEnd : lineEnd;

      final readingsPerMeter = await _getReadingsPerMeter(
        _selectedMeterType,
        fetchStart,
        fetchEnd,
      );

      if (readingsPerMeter.isEmpty) {
        _monthlyData = MonthlyAnalyticsData(
          meterType: _selectedMeterType,
          month: _selectedMonth,
          dailyValues: [],
          recentMonths: [],
          totalConsumption: null,
          unit: _getDisplayUnit(_selectedMeterType),
        );
        _isLoading = false;
        notifyListeners();
        return;
      }

      // Daily boundaries for line chart
      final dailyBoundaries = _aggregateDailyBoundaries(
        readingsPerMeter,
        lineStart,
        lineEnd,
      );

      // Monthly consumption for bar chart
      var monthlyConsumption = _aggregateMonthlyConsumption(
        readingsPerMeter,
        barStart,
        barEnd,
      );

      // Calculate total consumption for the selected month
      double? totalConsumption;
      for (final period in monthlyConsumption) {
        if (period.periodStart.year == _selectedMonth.year &&
            period.periodStart.month == _selectedMonth.month) {
          totalConsumption = period.consumption;
          break;
        }
      }

      // Convert daily boundaries to ChartDataPoints
      final dailyValues = dailyBoundaries
          .map((b) => ChartDataPoint(
                timestamp: b.timestamp,
                value: b.value,
                isInterpolated: b.isInterpolated,
              ))
          .toList();

      // Calculate cost per period and total cost
      final periodCosts = monthlyConsumption
          .map((p) => _calculatePeriodCost(p, _selectedMeterType))
          .toList();
      final totalCost = _calculatePeriodCost(
        PeriodConsumption(
          periodStart: lineStart,
          periodEnd: lineEnd,
          startValue: 0,
          endValue: 0,
          consumption: totalConsumption ?? 0,
          startInterpolated: false,
          endInterpolated: false,
        ),
        _selectedMeterType,
      );

      // Get currency symbol from active config
      String? currencySymbol;
      final costMeterType = _toCostMeterType(_selectedMeterType);
      if (costMeterType != null) {
        final config = _costConfigProvider.getActiveConfig(
          costMeterType,
          _selectedMonth,
        );
        currencySymbol = config?.currencySymbol;
      }

      _monthlyData = MonthlyAnalyticsData(
        meterType: _selectedMeterType,
        month: _selectedMonth,
        dailyValues: dailyValues,
        recentMonths: monthlyConsumption,
        totalConsumption: totalConsumption,
        unit: _getDisplayUnit(_selectedMeterType),
        totalCost: totalConsumption != null ? totalCost : null,
        currencySymbol: currencySymbol,
        periodCosts: periodCosts,
      );
    } catch (e) {
      _monthlyData = null;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  String _getDisplayUnit(MeterType type) {
    return unitForMeterType(type);
  }

  /// Map MeterType to CostMeterType.
  CostMeterType? _toCostMeterType(MeterType type) {
    switch (type) {
      case MeterType.electricity:
        return CostMeterType.electricity;
      case MeterType.gas:
        return CostMeterType.gas;
      case MeterType.water:
        return CostMeterType.water;
      case MeterType.heating:
        return null;
    }
  }

  /// Calculate cost for a single period using active config.
  /// For gas: converts m³ consumption to kWh before applying cost config.
  double? _calculatePeriodCost(
      PeriodConsumption period, MeterType meterType) {
    final costMeterType = _toCostMeterType(meterType);
    if (costMeterType == null) return null;

    // Gas cost config uses €/kWh, so convert m³ to kWh for cost math
    final costConsumption = meterType == MeterType.gas
        ? _gasConversionService.toKwh(
            period.consumption,
            factor: _settingsProvider.gasKwhFactor,
          )
        : period.consumption;

    final result = _costConfigProvider.calculateCost(
      meterType: costMeterType,
      consumption: costConsumption,
      periodStart: period.periodStart,
      periodEnd: period.periodEnd,
    );
    return result?.totalCost;
  }

  /// Load yearly analytics data for selected meter type + year.
  Future<void> _loadYearlyData() async {
    if (_householdId == null) return;

    _isLoading = true;
    notifyListeners();

    try {
      // Current year: Jan 1 to Jan 1 of next year
      final yearStart = DateTime(_selectedYear, 1, 1);
      final yearEnd = DateTime(_selectedYear + 1, 1, 1);

      final readingsPerMeter = await _getReadingsPerMeter(
        _selectedMeterType,
        yearStart,
        yearEnd,
      );

      if (readingsPerMeter.isEmpty) {
        _yearlyData = YearlyAnalyticsData(
          meterType: _selectedMeterType,
          year: _selectedYear,
          monthlyBreakdown: [],
          totalConsumption: null,
          unit: _getDisplayUnit(_selectedMeterType),
        );
        // Still load cross-household data — current household being empty
        // doesn't mean other households have no data for this meter type.
        _householdComparisonData = [];
        try {
          await _loadAllTimeHouseholdData(_selectedMeterType);
        } catch (_) {
          _allTimeHouseholdData = [];
        }
        _isLoading = false;
        notifyListeners();
        return;
      }

      var monthlyBreakdown = _aggregateMonthlyConsumption(
        readingsPerMeter,
        yearStart,
        yearEnd,
      );

      final totalConsumption = monthlyBreakdown.isEmpty
          ? null
          : monthlyBreakdown.fold<double>(
              0, (sum, p) => sum + p.consumption);

      // Previous year data for comparison
      final prevYearStart = DateTime(_selectedYear - 1, 1, 1);
      final prevYearEnd = DateTime(_selectedYear, 1, 1);

      final prevReadingsPerMeter = await _getReadingsPerMeter(
        _selectedMeterType,
        prevYearStart,
        prevYearEnd,
      );

      List<PeriodConsumption>? prevBreakdown;
      double? prevTotal;

      if (prevReadingsPerMeter.isNotEmpty) {
        prevBreakdown = _aggregateMonthlyConsumption(
          prevReadingsPerMeter,
          prevYearStart,
          prevYearEnd,
        );
        if (prevBreakdown.isNotEmpty) {
          prevTotal = prevBreakdown.fold<double>(
              0, (sum, p) => sum + p.consumption);
        } else {
          prevBreakdown = null;
        }
      }

      // Calculate yearly cost totals and per-month cost lists
      double? totalCost;
      double? prevYearTotalCost;
      String? currencySymbol;
      List<double?>? monthlyCosts;
      List<double?>? prevMonthlyCosts;
      final costMeterType = _toCostMeterType(_selectedMeterType);
      if (costMeterType != null && monthlyBreakdown.isNotEmpty) {
        final costs = monthlyBreakdown
            .map((p) => _calculatePeriodCost(p, _selectedMeterType))
            .toList();
        if (costs.any((c) => c != null)) {
          totalCost = costs
              .where((c) => c != null)
              .fold<double>(0, (sum, c) => sum + c!);
          monthlyCosts = costs;
        }
        final config = _costConfigProvider.getActiveConfig(
          costMeterType,
          yearStart,
        );
        currencySymbol = config?.currencySymbol;

        if (prevBreakdown != null && prevBreakdown.isNotEmpty) {
          final prevCosts = prevBreakdown
              .map((p) => _calculatePeriodCost(p, _selectedMeterType))
              .toList();
          if (prevCosts.any((c) => c != null)) {
            prevYearTotalCost = prevCosts
                .where((c) => c != null)
                .fold<double>(0, (sum, c) => sum + c!);
            prevMonthlyCosts = prevCosts;
          }
        }
      }

      // Extrapolate year-end for current year only
      double? extrapolatedTotal;
      int? extrapolationBasisMonths;
      final now = DateTime.now();
      final isCurrentYear = _selectedYear == now.year;
      if (isCurrentYear && monthlyBreakdown.isNotEmpty && monthlyBreakdown.length < 12) {
        final extrapolation = _interpolationService.extrapolateYearEnd(
          actualMonths: monthlyBreakdown,
          year: _selectedYear,
        );
        if (extrapolation != null) {
          extrapolatedTotal = extrapolation.projectedTotal;
          extrapolationBasisMonths = extrapolation.actualMonthCount;
          // Append extrapolated months to breakdown for chart display
          monthlyBreakdown = [
            ...monthlyBreakdown,
            ...extrapolation.projectedMonths,
          ];
        }
      }

      await _loadHouseholdComparison(_selectedMeterType, yearStart, yearEnd);
      try {
        await _loadAllTimeHouseholdData(_selectedMeterType);
      } catch (_) {
        _allTimeHouseholdData = [];
      }

      _yearlyData = YearlyAnalyticsData(
        meterType: _selectedMeterType,
        year: _selectedYear,
        monthlyBreakdown: monthlyBreakdown,
        previousYearBreakdown: prevBreakdown,
        totalConsumption: totalConsumption,
        previousYearTotal: prevTotal,
        unit: _getDisplayUnit(_selectedMeterType),
        totalCost: totalCost,
        previousYearTotalCost: prevYearTotalCost,
        currencySymbol: currencySymbol,
        extrapolatedTotal: extrapolatedTotal,
        extrapolationBasisMonths: extrapolationBasisMonths,
        monthlyCosts: monthlyCosts,
        previousYearMonthlyCosts: prevMonthlyCosts,
      );
    } catch (e) {
      _yearlyData = null;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Get readings for a meter type for the currently selected household.
  ///
  /// Returns per meter a list of continuous "runs" (segments split by meter
  /// resets). Shape: meters → runs → points.
  Future<List<List<List<ReadingPoint>>>> _getReadingsPerMeter(
    MeterType type,
    DateTime rangeStart,
    DateTime rangeEnd,
  ) async {
    if (_householdId == null) return [];
    return _getReadingsPerMeterForHousehold(_householdId!, type, rangeStart, rangeEnd);
  }

  /// Get readings for a meter type for a specific household.
  /// Extracted so that _loadHouseholdComparison can load data for any household.
  ///
  /// Each meter's raw readings are converted to reset-aware [ResetPoint]s and
  /// split into continuous runs via [toContinuousRuns], so meter resets never
  /// produce negative consumption and gap resets leave a gap.
  Future<List<List<List<ReadingPoint>>>> _getReadingsPerMeterForHousehold(
    int householdId,
    MeterType type,
    DateTime rangeStart,
    DateTime rangeEnd,
  ) async {
    final List<List<List<ReadingPoint>>> perMeter;
    switch (type) {
      case MeterType.electricity:
        final readings = await _electricityDao.getReadingsForRange(
            householdId, rangeStart, rangeEnd);
        perMeter = [toContinuousRuns(resetPointsFromElectricity(readings))];
      case MeterType.gas:
        final readings = await _gasDao.getReadingsForRange(
            householdId, rangeStart, rangeEnd);
        perMeter = [toContinuousRuns(resetPointsFromGas(readings))];
      case MeterType.water:
        final meters =
            await _waterDao.getMetersForHousehold(householdId);
        if (meters.isEmpty) return [];
        final result = <List<List<ReadingPoint>>>[];
        for (final meter in meters) {
          final readings = await _waterDao.getReadingsForRange(
              meter.id, rangeStart, rangeEnd);
          result.add(toContinuousRuns(resetPointsFromWater(readings)));
        }
        perMeter = result;
      case MeterType.heating:
        final meters =
            await _heatingDao.getMetersForHousehold(householdId);
        if (meters.isEmpty) return [];
        final result = <List<List<ReadingPoint>>>[];
        for (final meter in meters) {
          final readings = await _heatingDao.getReadingsForRange(
              meter.id, rangeStart, rangeEnd);
          result.add(toContinuousRuns(resetPointsFromHeating(readings)));
        }
        perMeter = result;
    }
    // Keep only meters that produced at least one non-empty run.
    return perMeter
        .map((runs) => runs.where((run) => run.isNotEmpty).toList())
        .where((runs) => runs.isNotEmpty)
        .toList();
  }

  /// Load household comparison data for [type] across all households.
  /// Populates [_householdComparisonData]. Only populated when 2+ households exist.
  Future<void> _loadHouseholdComparison(
    MeterType type,
    DateTime rangeStart,
    DateTime rangeEnd,
  ) async {
    final allHouseholds = await _householdDao.getAllHouseholds();
    if (allHouseholds.length <= 1) {
      _householdComparisonData = [];
      return;
    }
    final result = <HouseholdChartData>[];
    for (int i = 0; i < allHouseholds.length; i++) {
      final household = allHouseholds[i];
      final readings = await _getReadingsPerMeterForHousehold(
        household.id, type, rangeStart, rangeEnd,
      );
      if (readings.isEmpty) continue;
      final consumption = _aggregateMonthlyConsumption(
        readings, rangeStart, rangeEnd,
      );
      if (consumption.isEmpty) continue;
      result.add(HouseholdChartData(
        name: household.name,
        periods: consumption,
        color: pieChartColors[i % pieChartColors.length],
        personCount: household.personCount,
      ));
    }
    _householdComparisonData = result;
  }

  Future<void> _loadAllTimeHouseholdData(MeterType type) async {
    final allHouseholds = await _householdDao.getAllHouseholds();
    if (allHouseholds.isEmpty) {
      _allTimeHouseholdData = [];
      return;
    }

    final result = <HouseholdChartData>[];
    for (int i = 0; i < allHouseholds.length; i++) {
      final household = allHouseholds[i];
      final rangeStart = DateTime(2020, 1, 1);
      final now = DateTime.now();
      final rangeEnd = DateTime(now.year, now.month + 1, 1);

      final readings = await _getReadingsPerMeterForHousehold(
        household.id, type, rangeStart, rangeEnd,
      );
      if (readings.isEmpty) continue;

      final consumption = _aggregateMonthlyConsumption(
        readings, rangeStart, rangeEnd,
      );
      if (consumption.isEmpty) continue;

      result.add(HouseholdChartData(
        name: household.name,
        periods: consumption,
        color: pieChartColors[i % pieChartColors.length],
        personCount: household.personCount,
      ));
    }
    _allTimeHouseholdData = result;
  }

  /// Aggregate monthly consumption across multiple meters (each split into
  /// reset-runs). Summation is keyed by period start (not list index), so
  /// meters with different month coverage — e.g. one meter with a gap reset —
  /// combine correctly and gap months simply carry no consumption.
  List<PeriodConsumption> _aggregateMonthlyConsumption(
    List<List<List<ReadingPoint>>> readingsPerMeter,
    DateTime rangeStart,
    DateTime rangeEnd,
  ) {
    if (readingsPerMeter.isEmpty) return [];

    // Accumulate consumption and interpolation flag per period start.
    final consumptionByMonth = <DateTime, double>{};
    final interpolatedByMonth = <DateTime, bool>{};
    final periodEndByMonth = <DateTime, DateTime>{};

    for (final meterRuns in readingsPerMeter) {
      for (final run in meterRuns) {
        final periods = _interpolationService.getMonthlyConsumption(
          readings: run,
          rangeStart: rangeStart,
          rangeEnd: rangeEnd,
        );
        for (final p in periods) {
          consumptionByMonth.update(
            p.periodStart,
            (v) => v + p.consumption,
            ifAbsent: () => p.consumption,
          );
          final interp = p.startInterpolated || p.endInterpolated;
          interpolatedByMonth.update(
            p.periodStart,
            (v) => v || interp,
            ifAbsent: () => interp,
          );
          periodEndByMonth[p.periodStart] = p.periodEnd;
        }
      }
    }

    final sortedStarts = consumptionByMonth.keys.toList()
      ..sort((a, b) => a.compareTo(b));

    return sortedStarts
        .map((start) => PeriodConsumption(
              periodStart: start,
              periodEnd: periodEndByMonth[start]!,
              startValue: 0,
              endValue: 0,
              consumption: consumptionByMonth[start]!,
              startInterpolated: interpolatedByMonth[start]!,
              endInterpolated: interpolatedByMonth[start]!,
            ))
        .toList();
  }

  /// Aggregate daily boundaries across multiple meters (each split into
  /// reset-runs). Summation is keyed by timestamp (not list index); a boundary
  /// that falls inside a gap simply doesn't exist for that meter and is skipped.
  List<TimestampedValue> _aggregateDailyBoundaries(
    List<List<List<ReadingPoint>>> readingsPerMeter,
    DateTime rangeStart,
    DateTime rangeEnd,
  ) {
    if (readingsPerMeter.isEmpty) return [];

    final valueByTs = <DateTime, double>{};
    final interpolatedByTs = <DateTime, bool>{};

    for (final meterRuns in readingsPerMeter) {
      for (final run in meterRuns) {
        final boundaries = _interpolationService.getMonthlyBoundaries(
          readings: run,
          rangeStart: rangeStart,
          rangeEnd: rangeEnd,
        );
        for (final b in boundaries) {
          valueByTs.update(
            b.timestamp,
            (v) => v + b.value,
            ifAbsent: () => b.value,
          );
          interpolatedByTs.update(
            b.timestamp,
            (v) => v || b.isInterpolated,
            ifAbsent: () => b.isInterpolated,
          );
        }
      }
    }

    final sortedTs = valueByTs.keys.toList()
      ..sort((a, b) => a.compareTo(b));

    return sortedTs
        .map((ts) => TimestampedValue(
              timestamp: ts,
              value: valueByTs[ts]!,
              isInterpolated: interpolatedByTs[ts]!,
            ))
        .toList();
  }
}

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../services/interpolation/models.dart';
import '../../services/number_format_service.dart';
import 'chart_style.dart';

/// Data for one household in the comparison chart.
class HouseholdChartData {
  /// Display name of the household.
  final String name;

  /// Monthly consumption data for this household.
  final List<PeriodConsumption> periods;

  /// Color for this household's line (from pieChartColors by default).
  final Color color;

  /// Number of persons in this household (for per-person normalization).
  final int personCount;

  const HouseholdChartData({
    required this.name,
    required this.periods,
    required this.color,
    this.personCount = 1,
  });
}

/// A multi-line chart comparing monthly consumption across households.
///
/// Each household is one smooth line. Actual values use solid lines with
/// filled dots; interpolated values use dashed lines with open dots.
class HouseholdComparisonChart extends StatelessWidget {
  /// Data for each household to compare.
  final List<HouseholdChartData> households;

  /// Display unit (e.g., 'kWh', 'm3').
  final String unit;

  /// Locale for formatting month names and numbers.
  final String locale;

  const HouseholdComparisonChart({
    super.key,
    required this.households,
    required this.unit,
    this.locale = 'de',
  });

  @override
  Widget build(BuildContext context) {
    final style = ChartStyle.of(context);
    if (households.isEmpty || households.every((h) => h.periods.isEmpty)) {
      return style.emptyPlaceholder();
    }
    return LineChart(
      _buildData(style),
      duration: const Duration(milliseconds: 300),
    );
  }

  LineChartData _buildData(ChartStyle style) {
    final lineBars = <LineChartBarData>[];
    final minYear = _minYear;

    for (final household in households) {
      if (household.periods.isEmpty) continue;

      final actualSpots = <FlSpot>[];
      final interpolatedSpots = <FlSpot>[];

      for (final period in household.periods) {
        final x = (period.periodStart.month - 1).toDouble() +
            ((period.periodStart.year - minYear) * 12);
        final spot = FlSpot(x, period.consumption);
        final isInterpolated = period.startInterpolated ||
            period.endInterpolated ||
            period.isExtrapolated;

        if (isInterpolated) {
          interpolatedSpots.add(spot);
          actualSpots.add(FlSpot.nullSpot);
        } else {
          actualSpots.add(spot);
          interpolatedSpots.add(FlSpot.nullSpot);
        }
      }

      if (actualSpots.any((spot) => spot != FlSpot.nullSpot)) {
        lineBars.add(style.line(
          spots: actualSpots,
          color: household.color,
          showArea: false,
        ));
      }

      if (interpolatedSpots.any((spot) => spot != FlSpot.nullSpot)) {
        lineBars.add(style
            .line(
              spots: interpolatedSpots,
              color: household.color.withValues(alpha: 0.5),
              showArea: false,
              dashed: true,
              width: 2,
            )
            .copyWith(dashArray: const [8, 4]));
      }
    }

    final presentSpots = lineBars
        .expand((bar) => bar.spots)
        .where((spot) => spot != FlSpot.nullSpot);
    final maximum = presentSpots.isEmpty
        ? 0.0
        : presentSpots
            .map((spot) => spot.y)
            .reduce((first, second) => first > second ? first : second);
    final scale = niceAxisScale(dataMinimum: 0, dataMaximum: maximum);

    final allX = presentSpots.map((spot) => spot.x);
    final maxX =
        allX.isEmpty ? 11.0 : allX.reduce((a, b) => a > b ? a : b);
    final minX = allX.isEmpty ? 0.0 : allX.reduce((a, b) => a < b ? a : b);
    final range = (maxX - minX).toInt() + 1;

    return LineChartData(
      minX: minX,
      maxX: maxX,
      minY: scale.minimum,
      maxY: scale.maximum,
      lineBarsData: lineBars,
      titlesData: style.titles(
        left: style.leftValueTitles(scale, locale),
        bottom: style.bottomTitles((index) {
          if (range > 6 && index.isOdd) return null;
          return DateFormat.MMM(locale)
              .format(DateTime(2024, (index % 12) + 1));
        }),
      ),
      gridData: style.horizontalGrid(scale),
      borderData: style.noBorder,
      lineTouchData: style.lineTouch((spot) {
        final monthName = DateFormat.MMM(locale)
            .format(DateTime(2024, (spot.x.toInt() % 12) + 1));
        return '$monthName\n'
            '${ValtraNumberFormat.consumption(spot.y, locale)} $unit';
      }),
    );
  }

  int get _minYear {
    var minimum = 9999;
    for (final household in households) {
      for (final period in household.periods) {
        if (period.periodStart.year < minimum) {
          minimum = period.periodStart.year;
        }
      }
    }
    return minimum == 9999 ? DateTime.now().year : minimum;
  }
}

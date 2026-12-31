import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../services/interpolation/models.dart';
import '../../services/number_format_service.dart';
import 'chart_style.dart';

/// Current year (solid line with soft gradient) vs. previous year (faint
/// dashed line), x = month of year.
class YearComparisonChart extends StatelessWidget {
  final List<PeriodConsumption> currentYear;
  final List<PeriodConsumption>? previousYear;
  final Color primaryColor;
  final String unit;
  final String locale;

  final List<double?>? currentYearCosts;
  final List<double?>? previousYearCosts;

  final bool showCosts;
  final String? costUnit;

  const YearComparisonChart({
    super.key,
    required this.currentYear,
    this.previousYear,
    required this.primaryColor,
    required this.unit,
    this.locale = 'de',
    this.currentYearCosts,
    this.previousYearCosts,
    this.showCosts = false,
    this.costUnit,
  });

  @override
  Widget build(BuildContext context) {
    final style = ChartStyle.of(context);
    if (currentYear.isEmpty) return style.emptyPlaceholder();
    return LineChart(
      _buildData(style),
      duration: const Duration(milliseconds: 300),
    );
  }

  double _computeMaxX() {
    double maxMonth = 0;
    for (final period in [...currentYear, ...?previousYear]) {
      final month = (period.periodStart.month - 1).toDouble();
      if (month > maxMonth) maxMonth = month;
    }
    return maxMonth;
  }

  List<FlSpot> _spots(
    List<PeriodConsumption> periods,
    List<double?>? costs, {
    required bool skipExtrapolated,
  }) {
    final spots = <FlSpot>[];
    for (var index = 0; index < periods.length; index++) {
      final period = periods[index];
      if (skipExtrapolated && period.isExtrapolated) continue;
      final x = (period.periodStart.month - 1).toDouble();
      if (showCosts && costs != null) {
        final cost = index < costs.length ? costs[index] : null;
        if (cost != null) spots.add(FlSpot(x, cost));
      } else {
        spots.add(FlSpot(x, period.consumption));
      }
    }
    return spots;
  }

  LineChartData _buildData(ChartStyle style) {
    final currentSpots =
        _spots(currentYear, currentYearCosts, skipExtrapolated: true);
    final previousSpots = previousYear == null
        ? null
        : _spots(previousYear!, previousYearCosts, skipExtrapolated: false);

    final allValues = [
      ...currentSpots.map((spot) => spot.y),
      ...?previousSpots?.map((spot) => spot.y),
    ];
    final maximum = allValues.isEmpty
        ? 0.0
        : allValues.reduce((first, second) => first > second ? first : second);
    final scale = niceAxisScale(dataMinimum: 0, dataMaximum: maximum);
    final displayUnit = showCosts && costUnit != null ? costUnit! : unit;
    final maxX = _computeMaxX();
    final monthRange = maxX.toInt() + 1;

    return LineChartData(
      minX: 0,
      maxX: maxX,
      minY: scale.minimum,
      maxY: scale.maximum,
      lineBarsData: [
        if (currentSpots.isNotEmpty)
          style.line(spots: currentSpots, color: primaryColor),
        if (previousSpots != null && previousSpots.isNotEmpty)
          style.line(
            spots: previousSpots,
            color: primaryColor.withValues(alpha: 0.45),
            showArea: false,
            dashed: true,
            width: 1.75,
          ),
      ],
      titlesData: style.titles(
        left: style.leftValueTitles(scale, locale),
        bottom: style.bottomTitles((index) {
          if (index < 0 || index > 11) return null;
          if (monthRange > 6 && index.isOdd) return null;
          return DateFormat.MMM(locale).format(DateTime(2024, index + 1));
        }),
      ),
      gridData: style.horizontalGrid(scale),
      borderData: style.noBorder,
      lineTouchData: style.lineTouch((spot) {
        final monthName =
            DateFormat.MMM(locale).format(DateTime(2024, spot.x.toInt() + 1));
        return '$monthName\n'
            '${ValtraNumberFormat.consumption(spot.y, locale)} $displayUnit';
      }),
    );
  }
}

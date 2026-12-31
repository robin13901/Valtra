import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../l10n/app_localizations.dart';
import '../../services/number_format_service.dart';
import 'chart_legend.dart';
import 'chart_style.dart';
import 'household_comparison_chart.dart';

/// Household comparison card: one line per household over the 12 months
/// ending at [selectedMonth], toggle between total and per-person values.
class AllTimeHouseholdChart extends StatefulWidget {
  final List<HouseholdChartData> households;
  final String unit;
  final String locale;
  final DateTime selectedMonth;

  const AllTimeHouseholdChart({
    super.key,
    required this.households,
    required this.unit,
    required this.selectedMonth,
    this.locale = 'de',
  });

  @override
  State<AllTimeHouseholdChart> createState() => _AllTimeHouseholdChartState();
}

class _AllTimeHouseholdChartState extends State<AllTimeHouseholdChart> {
  bool _perPerson = false;

  DateTime get _windowEnd =>
      DateTime(widget.selectedMonth.year, widget.selectedMonth.month, 1);

  DateTime get _windowStart => DateTime(_windowEnd.year, _windowEnd.month - 11, 1);

  /// Households filtered to the 12-month window ending at selectedMonth.
  List<HouseholdChartData> get _windowedHouseholds {
    final start = _windowStart;
    final end = _windowEnd;
    return widget.households
        .map((household) {
          final filtered = household.periods.where((period) {
            final periodStart =
                DateTime(period.periodStart.year, period.periodStart.month, 1);
            return !periodStart.isBefore(start) && !periodStart.isAfter(end);
          }).toList();
          return HouseholdChartData(
            name: household.name,
            periods: filtered,
            color: household.color,
            personCount: household.personCount,
          );
        })
        .where((household) => household.periods.isNotEmpty)
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final style = ChartStyle.of(context);
    final households = _windowedHouseholds;

    if (households.isEmpty) {
      return Center(child: Text(l10n.noData));
    }

    return StatsCard(
      title: l10n.households,
      trailing: ChartSegmentToggle<bool>(
        options: {false: l10n.total, true: l10n.perPerson},
        selected: _perPerson,
        onChanged: (perPerson) => setState(() => _perPerson = perPerson),
      ),
      footer: ChartLegend(
        items: households
            .map((household) =>
                ChartLegendItem(color: household.color, label: household.name))
            .toList(),
      ),
      child: SizedBox(
        height: 220,
        child: LineChart(
          _buildData(style, households),
          duration: const Duration(milliseconds: 300),
        ),
      ),
    );
  }

  LineChartData _buildData(
      ChartStyle style, List<HouseholdChartData> households) {
    final start = _windowStart;
    final end = _windowEnd;
    final baseYear = start.year;
    final lineBars = <LineChartBarData>[];

    for (final household in households) {
      final divisor =
          _perPerson && household.personCount > 0 ? household.personCount : 1;
      final spots = <FlSpot>[];
      for (final period in household.periods) {
        if (period.consumption <= 0 && !period.isExtrapolated) continue;
        final x = (period.periodStart.month - 1).toDouble() +
            ((period.periodStart.year - baseYear) * 12);
        spots.add(FlSpot(x, period.consumption / divisor));
      }
      if (spots.isNotEmpty) {
        lineBars.add(style.line(
          spots: spots,
          color: household.color,
          showArea: households.length == 1,
          showDots: false,
        ));
      }
    }

    final windowMinX =
        (start.month - 1).toDouble() + ((start.year - baseYear) * 12);
    final windowMaxX =
        (end.month - 1).toDouble() + ((end.year - baseYear) * 12);

    final values = lineBars.expand((bar) => bar.spots).map((spot) => spot.y);
    final maximum = values.isEmpty
        ? 0.0
        : values.reduce((first, second) => first > second ? first : second);
    final scale = niceAxisScale(dataMinimum: 0, dataMaximum: maximum);

    return LineChartData(
      minX: windowMinX,
      maxX: windowMaxX,
      minY: scale.minimum,
      maxY: scale.maximum,
      lineBarsData: lineBars,
      titlesData: style.titles(
        left: style.leftValueTitles(scale, widget.locale),
        bottom: style.bottomTitles((index) {
          // Four labels across the 12-month window.
          if ((index - windowMinX.toInt()) % 3 != 0) return null;
          final monthIndex = index % 12;
          final year = baseYear + index ~/ 12;
          final monthName = DateFormat.MMM(widget.locale)
              .format(DateTime(year, monthIndex + 1));
          return monthIndex == 0 ? '$monthName ${year % 100}' : monthName;
        }),
      ),
      gridData: style.horizontalGrid(scale),
      borderData: style.noBorder,
      lineTouchData: style.lineTouch((spot) {
        final monthIndex = spot.x.toInt() % 12;
        final year = baseYear + spot.x.toInt() ~/ 12;
        final monthName =
            DateFormat.MMM(widget.locale).format(DateTime(year, monthIndex + 1));
        return '$monthName $year\n'
            '${ValtraNumberFormat.consumption(spot.y, widget.locale)} '
            '${widget.unit}';
      }),
    );
  }
}

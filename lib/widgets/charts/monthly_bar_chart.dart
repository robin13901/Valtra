import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../services/interpolation/models.dart';
import '../../services/number_format_service.dart';
import 'chart_style.dart';

/// One rounded bar per month in the category colour.
///
/// The [highlightMonth] bar is drawn in full colour, the others slightly
/// dimmed; extrapolated / future months are drawn faint. With more than
/// [visibleBars] months the bar area scrolls horizontally while the value
/// labels stay fixed on the left.
class MonthlyBarChart extends StatefulWidget {
  final List<PeriodConsumption> periods;
  final Color primaryColor;
  final String unit;
  final DateTime? highlightMonth;
  final String locale;

  /// Optional cost data for kWh/EUR toggle support (parallel to periods).
  final List<double?>? periodCosts;

  /// When true, chart displays cost values instead of consumption.
  final bool showCosts;

  /// Unit label for cost mode (e.g. 'EUR').
  final String? costUnit;

  /// Number of bars visible at once before scrolling kicks in.
  final int visibleBars;

  const MonthlyBarChart({
    super.key,
    required this.periods,
    required this.primaryColor,
    required this.unit,
    this.highlightMonth,
    this.locale = 'de',
    this.periodCosts,
    this.showCosts = false,
    this.costUnit,
    this.visibleBars = 12,
  });

  @override
  State<MonthlyBarChart> createState() => _MonthlyBarChartState();
}

class _MonthlyBarChartState extends State<MonthlyBarChart> {
  late final ScrollController _scrollController;

  static const double _scrollingBarWidth = 16;
  static const double _scrollingSlotWidth = 34;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToHighlight());
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  bool _isHighlighted(PeriodConsumption period) =>
      widget.highlightMonth != null &&
      period.periodStart.year == widget.highlightMonth!.year &&
      period.periodStart.month == widget.highlightMonth!.month;

  void _scrollToHighlight() {
    if (widget.highlightMonth == null || widget.periods.isEmpty) return;
    final index = widget.periods.indexWhere(_isHighlighted);
    if (index < 0 || !_scrollController.hasClients) return;
    final targetOffset = (index - 2) * _scrollingSlotWidth;
    _scrollController.jumpTo(
      targetOffset.clamp(0.0, _scrollController.position.maxScrollExtent),
    );
  }

  double _valueAt(int index) {
    final costs = widget.periodCosts;
    if (widget.showCosts &&
        costs != null &&
        index < costs.length &&
        costs[index] != null) {
      return costs[index]!;
    }
    return widget.periods[index].consumption;
  }

  AxisScale get _scale {
    var maximum = 0.0;
    for (var index = 0; index < widget.periods.length; index++) {
      final value = _valueAt(index);
      if (value > maximum) maximum = value;
    }
    return niceAxisScale(dataMinimum: 0, dataMaximum: maximum);
  }

  @override
  Widget build(BuildContext context) {
    final style = ChartStyle.of(context);
    if (widget.periods.isEmpty) return style.emptyPlaceholder();
    final scale = _scale;

    if (widget.periods.length <= widget.visibleBars) {
      return LayoutBuilder(builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth - ChartStyle.leftAxisReservedSize
            : 300.0;
        return BarChart(
          _buildData(
            style,
            scale,
            barWidth: ChartStyle.barWidth(width, widget.periods.length),
            showLeftTitles: true,
          ),
          swapAnimationDuration: const Duration(milliseconds: 300),
        );
      });
    }

    // Fixed value labels + horizontally scrolling bar area.
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: ChartStyle.leftAxisReservedSize,
          child: BarChart(
            _buildAxisOnlyData(style, scale),
            swapAnimationDuration: Duration.zero,
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            controller: _scrollController,
            child: SizedBox(
              width: widget.periods.length * _scrollingSlotWidth,
              child: BarChart(
                _buildData(
                  style,
                  scale,
                  barWidth: _scrollingBarWidth,
                  showLeftTitles: false,
                ),
                swapAnimationDuration: const Duration(milliseconds: 300),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Color _barColor(PeriodConsumption period) {
    final now = DateTime.now();
    final isFuture =
        period.periodStart.isAfter(DateTime(now.year, now.month, 1));
    if (_isHighlighted(period)) return widget.primaryColor;
    if (period.isExtrapolated || isFuture) {
      return widget.primaryColor.withValues(alpha: ChartStyle.partialAlpha);
    }
    if (widget.highlightMonth == null) return widget.primaryColor;
    return widget.primaryColor.withValues(alpha: ChartStyle.dimmedAlpha);
  }

  BarChartData _buildData(
    ChartStyle style,
    AxisScale scale, {
    required double barWidth,
    required bool showLeftTitles,
  }) {
    final showYearInLabel = widget.periods.length > 12;
    return BarChartData(
      minY: scale.minimum,
      maxY: scale.maximum,
      alignment: BarChartAlignment.spaceAround,
      borderData: style.noBorder,
      gridData: style.horizontalGrid(scale),
      titlesData: style.titles(
        left: showLeftTitles
            ? style.leftValueTitles(scale, widget.locale)
            : ChartStyle.hiddenTitles,
        bottom: style.bottomTitles((index) {
          if (index < 0 || index >= widget.periods.length) return null;
          final periodStart = widget.periods[index].periodStart;
          if (!showYearInLabel &&
              widget.periods.length > 6 &&
              index.isOdd &&
              !_isHighlighted(widget.periods[index])) {
            return null;
          }
          return DateFormat.MMM(widget.locale).format(periodStart);
        }),
      ),
      barTouchData: style.barTouch((index) {
        final period = widget.periods[index];
        final displayUnit = widget.showCosts && widget.costUnit != null
            ? widget.costUnit!
            : widget.unit;
        final monthName =
            DateFormat.yMMM(widget.locale).format(period.periodStart);
        return '$monthName\n'
            '${ValtraNumberFormat.consumption(_valueAt(index), widget.locale)} '
            '$displayUnit';
      }),
      barGroups: [
        for (var index = 0; index < widget.periods.length; index++)
          BarChartGroupData(
            x: index,
            barRods: [
              BarChartRodData(
                toY: _valueAt(index),
                width: barWidth,
                borderRadius: ChartStyle.rodBorderRadius,
                color: _barColor(widget.periods[index]),
              ),
            ],
          ),
      ],
    );
  }

  BarChartData _buildAxisOnlyData(ChartStyle style, AxisScale scale) {
    return BarChartData(
      minY: scale.minimum,
      maxY: scale.maximum,
      barGroups: [
        BarChartGroupData(x: 0, barRods: [
          BarChartRodData(toY: 0, color: Colors.transparent, width: 0),
        ]),
      ],
      titlesData: style.titles(
        left: style.leftValueTitles(scale, widget.locale),
        bottom: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: ChartStyle.bottomAxisReservedSize,
            getTitlesWidget: (value, meta) => const SizedBox.shrink(),
          ),
        ),
      ),
      gridData: const FlGridData(show: false),
      borderData: style.noBorder,
      barTouchData: BarTouchData(enabled: false),
    );
  }
}

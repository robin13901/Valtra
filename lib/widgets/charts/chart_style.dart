// Shared look of all Valtra charts (Trailblazer style): modern + minimal —
// one category colour, a few horizontal hairlines, no border, rounded bar
// tops, round line caps, a soft gradient under lines, at most 3 value labels
// and dark rounded tooltips.

import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../l10n/app_localizations.dart';

/// A value axis: `[minimum, maximum]` in steps of [interval].
class AxisScale {
  const AxisScale({
    required this.minimum,
    required this.maximum,
    required this.interval,
  });

  final double minimum;
  final double maximum;
  final double interval;
}

/// "Nice" value axis covering `[dataMinimum, dataMaximum]` with at most
/// [maximumSteps] steps of 1 / 2 / 2.5 / 5 × 10ⁿ, never finer than
/// [minimumInterval].
AxisScale niceAxisScale({
  required double dataMinimum,
  required double dataMaximum,
  int maximumSteps = 3,
  double minimumInterval = 0,
}) {
  var low = dataMinimum;
  var high = dataMaximum;
  if (high <= low) {
    if (high == 0) {
      high = 1;
    } else {
      final padding = high.abs() * 0.05;
      low -= padding;
      high += padding;
    }
  }
  final rawInterval = (high - low) / maximumSteps;
  final magnitude =
      math.pow(10, (math.log(rawInterval) / math.ln10).floor()).toDouble();
  for (final multiplier in const [1.0, 2.0, 2.5, 5.0, 10.0, 20.0, 25.0, 50.0]) {
    final interval = math.max(multiplier * magnitude, minimumInterval);
    final minimum = (low / interval).floor() * interval;
    var maximum = (high / interval).ceil() * interval;
    if (maximum <= minimum) maximum = minimum + interval;
    if (((maximum - minimum) / interval).round() <= maximumSteps) {
      return AxisScale(minimum: minimum, maximum: maximum, interval: interval);
    }
  }
  return AxisScale(minimum: low, maximum: high, interval: high - low);
}

/// Compact locale-aware axis label for [value] on an axis stepping by
/// [interval]: `1500` → `1.500` (de) / `1,500` (en), `1.5` → `1,5` / `1.5`,
/// values ≥ 10 000 abbreviated as `12k`.
String formatAxisValue(double value, double interval, String locale) {
  if (value.abs() >= 10000 && interval >= 1000) {
    final thousands = value / 1000;
    final digits = thousands == thousands.roundToDouble() ? 0 : 1;
    return '${NumberFormat.decimalPatternDigits(locale: locale, decimalDigits: digits).format(thousands)}k';
  }
  final fractionDigits = interval >= 1
      ? 0
      : interval >= 0.1 &&
              (interval * 10 - (interval * 10).round()).abs() < 1e-9
          ? 1
          : 2;
  return NumberFormat.decimalPatternDigits(
    locale: locale,
    decimalDigits: fractionDigits,
  ).format(value);
}

/// Colours, text styles and fl_chart building blocks shared by all charts.
class ChartStyle {
  const ChartStyle._({
    required this.gridColor,
    required this.axisLabelStyle,
    required this.tooltipBackgroundColor,
    required this.tooltipTextStyle,
    required this.placeholderStyle,
    required this.surfaceColor,
    required this.noDataText,
  });

  factory ChartStyle.of(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return ChartStyle._(
      gridColor: colorScheme.onSurface.withValues(alpha: 0.08),
      axisLabelStyle: (theme.textTheme.labelSmall ?? const TextStyle())
          .copyWith(color: colorScheme.onSurfaceVariant),
      tooltipBackgroundColor: colorScheme.inverseSurface,
      tooltipTextStyle: (theme.textTheme.labelMedium ?? const TextStyle())
          .copyWith(color: colorScheme.onInverseSurface),
      placeholderStyle: (theme.textTheme.bodySmall ?? const TextStyle())
          .copyWith(color: colorScheme.onSurfaceVariant),
      surfaceColor: colorScheme.surface,
      noDataText: AppLocalizations.of(context)?.noData ?? '–',
    );
  }

  /// Default height of every chart area.
  static const double chartHeight = 180;

  /// Opacity of bars that are only estimated (extrapolated / future months).
  static const double partialAlpha = 0.35;

  /// Opacity of bars that are not highlighted while one bar is.
  static const double dimmedAlpha = 0.55;

  /// Space reserved for the left value labels.
  static const double leftAxisReservedSize = 40;

  /// Space reserved for the bottom labels.
  static const double bottomAxisReservedSize = 24;

  /// Line stroke width.
  static const double lineWidth = 2.5;

  final Color gridColor;
  final TextStyle axisLabelStyle;
  final Color tooltipBackgroundColor;
  final TextStyle tooltipTextStyle;
  final TextStyle placeholderStyle;
  final Color surfaceColor;
  final String noDataText;

  /// Rounded top of a bar.
  static const BorderRadius rodBorderRadius =
      BorderRadius.vertical(top: Radius.circular(6));

  /// Bar width for [count] bars across [availableWidth] (60 % of a slot,
  /// between 4 and 18 dp).
  static double barWidth(double availableWidth, int count) {
    if (count <= 0) return 14;
    return (availableWidth / count * 0.6).clamp(4, 18).toDouble();
  }

  /// No border at all.
  FlBorderData get noBorder => FlBorderData(show: false);

  /// Horizontal hairlines only, one per [AxisScale.interval].
  FlGridData horizontalGrid(AxisScale scale) => FlGridData(
        drawVerticalLine: false,
        horizontalInterval: scale.interval,
        getDrawingHorizontalLine: (_) =>
            FlLine(color: gridColor, strokeWidth: 1),
      );

  /// Titles with the given left / bottom axes and nothing on top / right.
  FlTitlesData titles({
    required AxisTitles left,
    required AxisTitles bottom,
  }) =>
      FlTitlesData(
        leftTitles: left,
        bottomTitles: bottom,
        topTitles: const AxisTitles(),
        rightTitles: const AxisTitles(),
      );

  /// Left value labels, the minimum (baseline) omitted → at most 3 labels.
  AxisTitles leftValueTitles(AxisScale scale, String locale) => AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: leftAxisReservedSize,
          interval: scale.interval,
          getTitlesWidget: (value, meta) {
            if ((value - scale.minimum).abs() < scale.interval * 1e-6) {
              return const SizedBox.shrink();
            }
            return SideTitleWidget(
              axisSide: meta.axisSide,
              child: Text(
                formatAxisValue(value, scale.interval, locale),
                style: axisLabelStyle,
              ),
            );
          },
        ),
      );

  /// Hidden left axis that still reserves the label space (used when the
  /// labels are drawn by a fixed side chart).
  static const AxisTitles hiddenTitles = AxisTitles();

  /// Bottom labels: [labelFor] returns the label of an integer x position, or
  /// null to leave the slot empty.
  AxisTitles bottomTitles(String? Function(int index) labelFor) => AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: bottomAxisReservedSize,
          interval: 1,
          getTitlesWidget: (value, meta) {
            final index = value.round();
            if ((value - index).abs() > 1e-6) return const SizedBox.shrink();
            final label = labelFor(index);
            if (label == null) return const SizedBox.shrink();
            return SideTitleWidget(
              axisSide: meta.axisSide,
              child: Text(label, style: axisLabelStyle),
            );
          },
        ),
      );

  /// Bar tooltips; [textForGroup] returns null for bars without a tooltip.
  BarTouchData barTouch(String? Function(int groupIndex) textForGroup) =>
      BarTouchData(
        touchTooltipData: BarTouchTooltipData(
          getTooltipColor: (_) => tooltipBackgroundColor,
          tooltipRoundedRadius: 8,
          tooltipPadding:
              const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          tooltipMargin: 8,
          fitInsideHorizontally: true,
          fitInsideVertically: true,
          getTooltipItem: (group, groupIndex, rod, rodIndex) {
            final text = textForGroup(groupIndex);
            return text == null ? null : BarTooltipItem(text, tooltipTextStyle);
          },
        ),
      );

  /// Line tooltips; [textForSpot] builds the text of one touched spot.
  LineTouchData lineTouch(String Function(LineBarSpot spot) textForSpot) =>
      LineTouchData(
        touchTooltipData: LineTouchTooltipData(
          getTooltipColor: (_) => tooltipBackgroundColor,
          tooltipRoundedRadius: 8,
          tooltipPadding:
              const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          fitInsideHorizontally: true,
          fitInsideVertically: true,
          getTooltipItems: (touchedSpots) => [
            for (final spot in touchedSpots)
              LineTooltipItem(
                textForSpot(spot),
                tooltipTextStyle.copyWith(
                  color: touchedSpots.length > 1 ? spot.bar.color : null,
                  fontWeight: FontWeight.w600,
                ),
              ),
          ],
        ),
      );

  /// A smooth line in [color] with an optional soft gradient below it.
  LineChartBarData line({
    required List<FlSpot> spots,
    required Color color,
    bool showArea = true,
    bool showDots = true,
    bool dashed = false,
    double width = lineWidth,
  }) {
    return LineChartBarData(
      spots: spots,
      color: color,
      barWidth: width,
      isCurved: true,
      curveSmoothness: 0.3,
      preventCurveOverShooting: true,
      isStrokeCapRound: true,
      dashArray: dashed ? const [4, 4] : null,
      dotData: FlDotData(
        show: showDots,
        getDotPainter: (spot, percent, bar, index) => dashed
            ? FlDotCirclePainter(
                radius: 2.5,
                color: surfaceColor,
                strokeColor: color,
                strokeWidth: 1.5,
              )
            : FlDotCirclePainter(
                radius: 3,
                color: color,
                strokeColor: surfaceColor,
                strokeWidth: 1.5,
              ),
      ),
      belowBarData: BarAreaData(
        show: showArea,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.22), color.withValues(alpha: 0)],
        ),
      ),
    );
  }

  /// "No data" area of [height].
  Widget emptyPlaceholder({double height = chartHeight}) => SizedBox(
        height: height,
        child: Center(child: Text(noDataText, style: placeholderStyle)),
      );
}

/// Rounded card holding one chart: title, optional subtitle / trailing
/// widget, content (Trailblazer `StatsCard`).
class StatsCard extends StatelessWidget {
  const StatsCard({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.trailing,
    this.footer,
  });

  final String title;
  final String? subtitle;

  /// Widget at the right of the title row (e.g. a segmented toggle).
  final Widget? trailing;

  /// Widget below the chart (e.g. a legend).
  final Widget? footer;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleSmall),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 16),
          child,
          if (footer != null) ...[
            const SizedBox(height: 12),
            footer!,
          ],
        ],
      ),
    );
  }
}

/// One KPI: a small muted label above a large value, with an optional hint
/// line below (e.g. a trend). `–` when the value is unknown.
class KpiTile extends StatelessWidget {
  const KpiTile({
    super.key,
    required this.label,
    required this.value,
    this.valueColor,
    this.hint,
  });

  final String label;

  /// Formatted value; null shows the `–` placeholder.
  final String? value;
  final Color? valueColor;

  /// Optional widget below the value (trend, projection …).
  final Widget? hint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value ?? '\u2013',
              maxLines: 1,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: valueColor,
              ),
            ),
          ),
          if (hint != null) ...[
            const SizedBox(height: 4),
            hint!,
          ],
        ],
      ),
    );
  }
}

/// KPI tiles two per row.
class KpiGrid extends StatelessWidget {
  const KpiGrid({super.key, required this.tiles});

  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) {
    const gap = 12.0;
    return Column(
      children: [
        for (var start = 0; start < tiles.length; start += 2) ...[
          if (start > 0) const SizedBox(height: gap),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: tiles[start]),
                const SizedBox(width: gap),
                Expanded(
                  child: start + 1 < tiles.length
                      ? tiles[start + 1]
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Trend line "▲ +4,2 % vs. last month" — red for increase, green for
/// decrease (less consumption is good).
class TrendIndicator extends StatelessWidget {
  const TrendIndicator({
    super.key,
    required this.changePercent,
    required this.label,
  });

  final double changePercent;

  /// Full text, e.g. "+4.2% vs. last month".
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isIncrease = changePercent > 0;
    final color =
        isIncrease ? theme.colorScheme.error : const Color(0xFF22C55E);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          isIncrease ? Icons.trending_up : Icons.trending_down,
          size: 16,
          color: color,
        ),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

/// Compact two-option stadium toggle used in chart card headers
/// (e.g. "Total / Per person", "kWh / €").
class ChartSegmentToggle<T> extends StatelessWidget {
  const ChartSegmentToggle({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  /// Value → label.
  final Map<T, String> options;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: colorScheme.onSurface.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final entry in options.entries)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onChanged(entry.key),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: entry.key == selected
                      ? colorScheme.surface
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: entry.key == selected
                      ? const [
                          BoxShadow(
                            color: Color(0x14000000),
                            blurRadius: 4,
                            offset: Offset(0, 1),
                          ),
                        ]
                      : null,
                ),
                child: Text(
                  entry.value,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: entry.key == selected
                        ? FontWeight.w600
                        : FontWeight.w500,
                    color: entry.key == selected
                        ? colorScheme.onSurface
                        : colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

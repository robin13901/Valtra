import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../services/analytics/analytics_models.dart';
import '../../services/number_format_service.dart';
import 'chart_style.dart';

/// A line chart displaying consumption data points over a date range.
///
/// Actual readings: smooth solid line with a soft gradient below.
/// Interpolated readings: faint dashed line with open dots.
class ConsumptionLineChart extends StatelessWidget {
  final List<ChartDataPoint> dataPoints;
  final DateTime rangeStart;
  final DateTime rangeEnd;
  final Color primaryColor;
  final String unit;
  final String locale;

  const ConsumptionLineChart({
    super.key,
    required this.dataPoints,
    required this.rangeStart,
    required this.rangeEnd,
    required this.primaryColor,
    required this.unit,
    this.locale = 'de',
  });

  @override
  Widget build(BuildContext context) {
    final style = ChartStyle.of(context);
    if (dataPoints.isEmpty) return style.emptyPlaceholder();
    return LineChart(
      _buildData(style),
      duration: const Duration(milliseconds: 300),
    );
  }

  LineChartData _buildData(ChartStyle style) {
    final (actualSpots, interpolatedSpots) = _splitByInterpolation();
    final maximum = dataPoints
        .map((point) => point.value)
        .reduce((first, second) => first > second ? first : second);
    final scale = niceAxisScale(dataMinimum: 0, dataMaximum: maximum);
    return LineChartData(
      minX: rangeStart.millisecondsSinceEpoch.toDouble(),
      maxX: rangeEnd.millisecondsSinceEpoch.toDouble(),
      minY: scale.minimum,
      maxY: scale.maximum,
      clipData: const FlClipData.all(),
      lineBarsData: [
        style.line(spots: actualSpots, color: primaryColor),
        if (interpolatedSpots.any((spot) => spot != FlSpot.nullSpot))
          style
              .line(
                spots: interpolatedSpots,
                color: primaryColor.withValues(alpha: 0.5),
                showArea: false,
                dashed: true,
                width: 2,
              )
              .copyWith(dashArray: const [8, 4]),
      ],
      titlesData: style.titles(
        left: style.leftValueTitles(scale, locale),
        bottom: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: ChartStyle.bottomAxisReservedSize,
            getTitlesWidget: (value, meta) {
              final date = DateTime.fromMillisecondsSinceEpoch(value.toInt());
              if (date.day != 1 && date.day != 15) {
                return const SizedBox.shrink();
              }
              return SideTitleWidget(
                axisSide: meta.axisSide,
                child: Text(
                  DateFormat.MMMd(locale).format(date),
                  style: style.axisLabelStyle,
                ),
              );
            },
          ),
        ),
      ),
      gridData: style.horizontalGrid(scale),
      borderData: style.noBorder,
      lineTouchData: style.lineTouch((spot) {
        final date = DateTime.fromMillisecondsSinceEpoch(spot.x.toInt());
        return '${DateFormat.MMMd(locale).format(date)}\n'
            '${ValtraNumberFormat.consumption(spot.y, locale)} $unit';
      }),
    );
  }

  /// Splits data points into actual (solid) and interpolated (dashed) spot
  /// lists. [FlSpot.nullSpot] creates gaps where the other series has data;
  /// bridge points keep both series visually connected.
  (List<FlSpot>, List<FlSpot>) _splitByInterpolation() {
    final actual = <FlSpot>[];
    final interpolated = <FlSpot>[];

    for (var index = 0; index < dataPoints.length; index++) {
      final point = dataPoints[index];
      final spot = FlSpot(
        point.timestamp.millisecondsSinceEpoch.toDouble(),
        point.value,
      );

      if (point.isInterpolated) {
        interpolated.add(spot);
        if (index > 0 && !dataPoints[index - 1].isInterpolated) {
          final previous = dataPoints[index - 1];
          interpolated.insert(
            interpolated.length - 1,
            FlSpot(
              previous.timestamp.millisecondsSinceEpoch.toDouble(),
              previous.value,
            ),
          );
        }
        actual.add(FlSpot.nullSpot);
      } else {
        actual.add(spot);
        if (index > 0 && dataPoints[index - 1].isInterpolated) {
          interpolated.add(spot);
        } else {
          interpolated.add(FlSpot.nullSpot);
        }
      }
    }
    return (actual, interpolated);
  }
}

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../services/analytics/analytics_models.dart';
import '../../services/number_format_service.dart';
import 'chart_style.dart';

/// Donut chart for a consumption breakdown: thin ring with small gaps,
/// percentage labels on slices that are large enough to hold them.
class ConsumptionPieChart extends StatelessWidget {
  final List<PieSliceData> slices;
  final String unit;
  final String locale;

  /// Slices below this share (in %) get no label.
  static const double minimumLabelledPercentage = 6;

  const ConsumptionPieChart({
    super.key,
    required this.slices,
    required this.unit,
    this.locale = 'de',
  });

  @override
  Widget build(BuildContext context) {
    final style = ChartStyle.of(context);
    if (slices.isEmpty) return style.emptyPlaceholder();
    final labelStyle = Theme.of(context).textTheme.labelSmall?.copyWith(
          fontWeight: FontWeight.w700,
          color: Colors.white,
        );
    return PieChart(
      PieChartData(
        sections: [
          for (final slice in slices)
            PieChartSectionData(
              value: slice.value,
              color: slice.color,
              title:
                  '${ValtraNumberFormat.consumption(slice.percentage, locale)}%',
              showTitle: slice.percentage >= minimumLabelledPercentage,
              radius: 36,
              titleStyle: labelStyle,
              titlePositionPercentageOffset: 0.5,
            ),
        ],
        centerSpaceRadius: 56,
        sectionsSpace: 3,
        startDegreeOffset: -90,
      ),
    );
  }
}

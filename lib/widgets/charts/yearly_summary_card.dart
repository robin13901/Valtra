import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../services/number_format_service.dart';
import 'chart_style.dart';

/// Yearly KPIs as a tile grid: total consumption (with year-over-year trend),
/// total cost and the projected year-end total.
class YearlySummaryCard extends StatelessWidget {
  final int year;
  final double? totalConsumption;
  final double? totalCost;
  final double? extrapolatedTotal;
  final int? extrapolationBasisMonths;
  final double? previousYearTotal;
  final double? previousYearTotalCost;
  final String unit;
  final String? currencySymbol;
  final Color color;
  final String locale;

  const YearlySummaryCard({
    super.key,
    required this.year,
    this.totalConsumption,
    this.totalCost,
    this.extrapolatedTotal,
    this.extrapolationBasisMonths,
    this.previousYearTotal,
    this.previousYearTotalCost,
    required this.unit,
    this.currencySymbol,
    required this.color,
    this.locale = 'de',
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    final tiles = <Widget>[
      KpiTile(
        label: l10n.totalForYear(year.toString()),
        value: totalConsumption != null
            ? '${ValtraNumberFormat.consumption(totalConsumption!, locale)} $unit'
            : null,
        valueColor: color,
        hint: _buildYearOverYearChange(l10n),
      ),
      if (totalCost != null && currencySymbol != null)
        KpiTile(
          label: l10n.totalCost,
          value:
              '${ValtraNumberFormat.consumption(totalCost!, locale)} $currencySymbol',
        ),
      if (extrapolatedTotal != null)
        KpiTile(
          label: l10n.projectedTotalLabel,
          value:
              '${ValtraNumberFormat.consumption(extrapolatedTotal!, locale)} $unit',
          hint: extrapolationBasisMonths == null
              ? null
              : Text(
                  l10n.basedOnMonths(extrapolationBasisMonths!),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
        ),
    ];

    return KpiGrid(tiles: tiles);
  }

  Widget? _buildYearOverYearChange(AppLocalizations l10n) {
    if (totalConsumption == null ||
        previousYearTotal == null ||
        previousYearTotal! <= 0) {
      return null;
    }
    final change =
        ((totalConsumption! - previousYearTotal!) / previousYearTotal!) * 100;
    final changeText = change >= 0
        ? '+${change.toStringAsFixed(1)}'
        : change.toStringAsFixed(1);
    return TrendIndicator(
      changePercent: change,
      label: l10n.changeFromLastYear(changeText),
    );
  }
}

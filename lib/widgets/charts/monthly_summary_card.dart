import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../app_theme.dart';
import '../../l10n/app_localizations.dart';
import '../../services/number_format_service.dart';
import 'chart_style.dart';

/// Hero card of the analysis page: total consumption of the selected month
/// in the category colour on a soft category-tinted gradient, the change vs.
/// the previous month and (electricity) the smart-plug coverage.
class MonthlySummaryCard extends StatelessWidget {
  /// Total consumption for the selected month (null if no data).
  final double? totalConsumption;

  /// Total consumption for the previous month (for the % change).
  final double? previousMonthTotal;

  /// Display unit (e.g., 'kWh', 'm³').
  final String unit;

  /// The selected month (for the card label).
  final DateTime month;

  /// Category colour.
  final Color color;

  /// Locale for number/date formatting.
  final String locale;

  /// Optional smart plug kWh tracked (electricity). Shown only together with
  /// [smartPlugPercent].
  final double? smartPlugKwh;

  /// Optional smart plug coverage percentage (0-100).
  final double? smartPlugPercent;

  const MonthlySummaryCard({
    super.key,
    required this.totalConsumption,
    required this.previousMonthTotal,
    required this.unit,
    required this.month,
    required this.color,
    this.locale = 'de',
    this.smartPlugKwh,
    this.smartPlugPercent,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final monthName = DateFormat.yMMMM(locale).format(month);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            color.withValues(alpha: 0.22),
            color.withValues(alpha: 0.06),
          ],
        ),
        border: Border.all(color: color.withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.totalForMonth(monthName),
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              totalConsumption != null
                  ? '${ValtraNumberFormat.consumption(totalConsumption!, locale)} $unit'
                  : '\u2014',
              style: theme.textTheme.headlineLarge?.copyWith(
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
          if (totalConsumption != null &&
              previousMonthTotal != null &&
              previousMonthTotal! > 0) ...[
            const SizedBox(height: 8),
            _buildChange(l10n),
          ],
          if (smartPlugKwh != null && smartPlugPercent != null) ...[
            const SizedBox(height: 10),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.power,
                    size: 16, color: AppColors.smartPlugColor),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    l10n.smartPlugCoverage(
                      ValtraNumberFormat.consumption(smartPlugKwh!, locale),
                      smartPlugPercent!.toStringAsFixed(1),
                    ),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildChange(AppLocalizations l10n) {
    final change =
        ((totalConsumption! - previousMonthTotal!) / previousMonthTotal!) * 100;
    final changeText = change >= 0
        ? '+${change.toStringAsFixed(1)}'
        : change.toStringAsFixed(1);
    return TrendIndicator(
      changePercent: change,
      label: l10n.changeFromLastMonth(changeText),
    );
  }
}

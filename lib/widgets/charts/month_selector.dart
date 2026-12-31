import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../l10n/app_localizations.dart';

/// Month navigation: a rounded capsule with the month name centred between
/// two round chevron buttons. Forward navigation stops at the current month.
class MonthSelector extends StatelessWidget {
  /// The currently selected month (only year + month matter).
  final DateTime selectedMonth;

  /// Called with the first day of the newly selected month.
  final ValueChanged<DateTime> onMonthChanged;

  /// Locale string for formatting the month name (e.g., 'de', 'en').
  final String locale;

  const MonthSelector({
    super.key,
    required this.selectedMonth,
    required this.onMonthChanged,
    this.locale = 'de',
  });

  bool get _isCurrentMonth {
    final now = DateTime.now();
    return selectedMonth.year == now.year && selectedMonth.month == now.month;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final monthText = DateFormat.yMMMM(locale).format(selectedMonth);
    final buttonStyle = IconButton.styleFrom(
      backgroundColor: colorScheme.surface.withValues(alpha: 0.7),
      disabledBackgroundColor: Colors.transparent,
    );

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        children: [
          IconButton(
            style: buttonStyle,
            icon: const Icon(Icons.chevron_left),
            onPressed: () => onMonthChanged(
              DateTime(selectedMonth.year, selectedMonth.month - 1, 1),
            ),
            tooltip: l10n.previousMonth,
          ),
          Expanded(
            child: Text(
              monthText,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleSmall,
            ),
          ),
          IconButton(
            style: buttonStyle,
            icon: const Icon(Icons.chevron_right),
            onPressed: _isCurrentMonth
                ? null
                : () => onMonthChanged(
                      DateTime(selectedMonth.year, selectedMonth.month + 1, 1),
                    ),
            tooltip: l10n.nextMonth,
          ),
        ],
      ),
    );
  }
}

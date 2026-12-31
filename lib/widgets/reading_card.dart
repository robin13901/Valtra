import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import 'liquid_glass_widgets.dart';

/// One meter reading in a list (Trailblazer history-row style):
///
/// `[icon badge]  value + unit            [delta capsule] [⋮]`
/// `              date · time`
/// `              optional note (first reading / new counter …)`
///
/// * Real readings are tappable (edit) and offer a ⋮ menu with *Delete*.
/// * Interpolated readings use a faint fill, a dashed-looking muted icon and
///   an "interpolated" chip instead of the menu; they are not tappable.
/// * With [embedded] the row renders without its own card (for readings
///   nested inside a meter card).
class ReadingCard extends StatelessWidget {
  const ReadingCard({
    super.key,
    required this.icon,
    required this.color,
    required this.valueText,
    required this.dateText,
    this.deltaText,
    this.note,
    this.noteColor,
    this.noteItalic = false,
    this.isInterpolated = false,
    this.onTap,
    this.onDelete,
    this.onEdit,
    this.embedded = false,
  });

  final IconData icon;

  /// Category colour.
  final Color color;

  /// e.g. "12.345,6 kWh".
  final String valueText;

  /// e.g. "09.03.2026, 14:30 Uhr".
  final String dateText;

  /// Consumption since the previous reading, e.g. "+123,4 kWh".
  final String? deltaText;

  /// Optional extra line (e.g. "First reading", "New counter started").
  final String? note;
  final Color? noteColor;
  final bool noteItalic;

  final bool isInterpolated;

  /// Tap on the row (usually: edit).
  final VoidCallback? onTap;

  /// Shows a ⋮ menu with *Delete* when non-null.
  final VoidCallback? onDelete;

  /// Adds *Edit* to the ⋮ menu when non-null.
  final VoidCallback? onEdit;

  /// Render without own card (nested inside another card).
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final accent = isInterpolated ? colorScheme.onSurfaceVariant : color;

    final row = Padding(
      padding: EdgeInsets.symmetric(
        horizontal: embedded ? 4 : 14,
        vertical: embedded ? 8 : 12,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CategoryIconBadge(icon: icon, color: accent, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  valueText,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: isInterpolated
                        ? colorScheme.onSurface.withValues(alpha: 0.7)
                        : null,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  dateText,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                if (note != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    note!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: noteColor ?? colorScheme.onSurfaceVariant,
                      fontWeight: noteColor != null ? FontWeight.w600 : null,
                      fontStyle: noteItalic ? FontStyle.italic : null,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (isInterpolated)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: StatusChip(
                    label: l10n.interpolated,
                    color: colorScheme.primary,
                  ),
                )
              else if (onDelete != null || onEdit != null)
                SizedBox(
                  height: 32,
                  child: PopupMenuButton<String>(
                    padding: EdgeInsets.zero,
                    icon: Icon(Icons.more_vert,
                        size: 20, color: colorScheme.onSurfaceVariant),
                    onSelected: (value) {
                      if (value == 'delete') onDelete?.call();
                      if (value == 'edit') onEdit?.call();
                    },
                    itemBuilder: (context) => [
                      if (onEdit != null)
                        PopupMenuItem(
                          value: 'edit',
                          child: Row(
                            children: [
                              const Icon(Icons.edit, size: 20),
                              const SizedBox(width: 8),
                              Text(l10n.edit),
                            ],
                          ),
                        ),
                      if (onDelete != null)
                        PopupMenuItem(
                          value: 'delete',
                          child: Row(
                            children: [
                              Icon(Icons.delete,
                                  color: colorScheme.error, size: 20),
                              const SizedBox(width: 8),
                              Text(l10n.delete,
                                  style: TextStyle(color: colorScheme.error)),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              if (deltaText != null) ...[
                const SizedBox(height: 6),
                StatusChip(label: deltaText!, color: accent),
              ],
            ],
          ),
        ],
      ),
    );

    if (embedded) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: row,
      );
    }
    return GlassCard(
      padding: EdgeInsets.zero,
      color: isInterpolated
          ? colorScheme.surfaceContainerHighest.withValues(alpha: 0.25)
          : null,
      child: InkWell(onTap: onTap, child: row),
    );
  }
}

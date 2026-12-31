import 'package:flutter/material.dart';

import '../app_theme.dart';

/// Shows [builder] as a scroll-controlled modal bottom sheet in the frosted
/// Trailblazer style. The sheet pops with a value via `Navigator.pop`, exactly
/// like a dialog, so form widgets work unchanged.
Future<T?> showEntrySheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    showDragHandle: false,
    backgroundColor: Colors.transparent,
    builder: builder,
  );
}

/// Shared frame of every entry form sheet: near-opaque surface, hairline
/// border, 28 dp top radius, drag handle, title, content and a row of actions
/// (secondary actions left, primary action right), with keyboard-aware bottom
/// padding.
class EntrySheetFrame extends StatelessWidget {
  const EntrySheetFrame({
    super.key,
    required this.title,
    required this.child,
    this.actions = const [],
    this.subtitle,
  });

  final Widget title;
  final Widget? subtitle;
  final Widget child;

  /// Buttons shown below the content, right-aligned.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final safeBottom = MediaQuery.viewPaddingOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: keyboardInset),
      child: Container(
        decoration: BoxDecoration(
          color: colorScheme.surface.withValues(alpha: 0.97),
          border: Border.all(color: GlassTokens.border(theme.brightness)),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(20, 12, 20, 16 + safeBottom / 2),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: colorScheme.onSurface.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  DefaultTextStyle(
                    style: theme.textTheme.titleLarge!,
                    child: title,
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 4),
                    DefaultTextStyle(
                      style: theme.textTheme.bodyMedium!.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                      child: subtitle!,
                    ),
                  ],
                  const SizedBox(height: 20),
                  child,
                  if (actions.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 8,
                      runSpacing: 8,
                      children: actions,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../app_theme.dart';

/// Diameter of every round floating action button (add, more, …).
const double kGlassActionButtonSize = 64;

/// Icon size inside a [GlassActionButton].
const double kGlassActionIconSize = 28;

/// Height of the floating bottom navigation pill.
const double kBottomNavHeight = 64;

/// Bottom padding a scrollable list needs so its last item is not hidden
/// behind the floating bottom navigation row.
const double kBottomNavClearance = 104;

/// Short fade route used for all in-app navigation.
Route<T> noAnimRoute<T>(Widget page) {
  return PageRouteBuilder<T>(
    pageBuilder: (context, animation, secondaryAnimation) => page,
    transitionDuration: const Duration(milliseconds: 220),
    reverseTransitionDuration: const Duration(milliseconds: 180),
    transitionsBuilder: (context, animation, secondaryAnimation, child) =>
        FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
      child: child,
    ),
    opaque: true,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// Glass primitives
// ─────────────────────────────────────────────────────────────────────────────

/// Rounded frosted "glass" pill: backdrop blur, ~70 % tint in the scaffold
/// colour, hairline border and a soft shadow.
class GlassPill extends StatelessWidget {
  const GlassPill({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(vertical: 12, horizontal: 20),
    this.borderRadius = GlassTokens.pillBorderRadius,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final radius = BorderRadius.circular(borderRadius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: GlassTokens.shadow,
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: GlassTokens.frostedBlurSigma,
            sigmaY: GlassTokens.frostedBlurSigma,
          ),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: GlassTokens.frostedTint(brightness),
              border: Border.all(
                color: GlassTokens.border(brightness),
                width: 0.5,
              ),
              borderRadius: radius,
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Circular frosted "glass" container (same look as [GlassPill]).
class GlassCircle extends StatelessWidget {
  const GlassCircle({super.key, required this.size, required this.child});

  final double size;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return DecoratedBox(
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: GlassTokens.shadow,
      ),
      child: ClipOval(
        child: BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: GlassTokens.frostedBlurSigma,
            sigmaY: GlassTokens.frostedBlurSigma,
          ),
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: GlassTokens.frostedTint(brightness),
              border: Border.all(
                color: GlassTokens.border(brightness),
                width: 0.5,
              ),
              shape: BoxShape.circle,
            ),
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}

/// Round glass action button used for every floating button (add, more …).
///
/// The icon uses the full `onSurface` colour — no greyed-out floating icons.
class GlassActionButton extends StatelessWidget {
  const GlassActionButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.size = kGlassActionButtonSize,
    this.iconSize = kGlassActionIconSize,
  });

  final IconData icon;

  /// Accessibility label / tooltip.
  final String label;
  final VoidCallback? onTap;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: Tooltip(
        message: label,
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: GlassCircle(
            size: size,
            child: Icon(
              icon,
              size: iconSize,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}

/// Builds a round glass button (kept for existing call sites).
Widget buildCircleButton({
  required BuildContext context,
  required IconData icon,
  required VoidCallback onPressed,
  double size = 56,
}) {
  return GlassActionButton(
    icon: icon,
    label: '',
    onTap: onPressed,
    size: size,
    iconSize: size * 0.43,
  );
}

/// Frosted-glass fill for an app bar whose body scrolls beneath it.
class FrostedAppBarBackground extends StatelessWidget {
  const FrostedAppBarBackground({super.key});

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: GlassTokens.frostedBlurSigma,
          sigmaY: GlassTokens.frostedBlurSigma,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: GlassTokens.frostedTint(brightness),
            border: Border(
              bottom: BorderSide(
                color: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: 0.08),
                width: 0.5,
              ),
            ),
          ),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// App bar
// ─────────────────────────────────────────────────────────────────────────────

/// Builds the frosted glass app bar.
///
/// Returns a [Positioned] widget — must be placed inside a [Stack] that fills
/// the [Scaffold.body]. Body content needs top padding of
/// [liquidGlassAppBarHeight] so it starts below the bar and scrolls under it.
Widget buildLiquidGlassAppBar(
  BuildContext context, {
  required String title,
  bool showBackButton = true,
  List<Widget>? actions,
  String? subtitle,
}) {
  final statusBarHeight = MediaQuery.of(context).padding.top;
  final theme = Theme.of(context);
  final titleStyle =
      theme.appBarTheme.titleTextStyle ?? theme.textTheme.titleMedium!;

  return Positioned(
    top: 0,
    left: 0,
    right: 0,
    height: statusBarHeight + kToolbarHeight,
    child: Stack(
      children: [
        const Positioned.fill(child: FrostedAppBarBackground()),
        Positioned(
          left: 0,
          right: 0,
          top: statusBarHeight,
          height: kToolbarHeight,
          child: NavigationToolbar(
            leading: showBackButton
                ? const BackButton()
                : const SizedBox(width: 8),
            middle: DefaultTextStyle(
              style: titleStyle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              child: subtitle == null
                  ? Text(title)
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(title),
                        Text(
                          subtitle,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
            ),
            trailing: actions == null
                ? null
                : Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Row(mainAxisSize: MainAxisSize.min, children: actions),
                  ),
            centerMiddle: true,
            middleSpacing: 12,
          ),
        ),
      ],
    ),
  );
}

/// Top inset for body content placed below a [buildLiquidGlassAppBar].
double liquidGlassAppBarHeight(BuildContext context) =>
    MediaQuery.of(context).padding.top + kToolbarHeight;

// ─────────────────────────────────────────────────────────────────────────────
// Bottom navigation
// ─────────────────────────────────────────────────────────────────────────────

/// Floating bottom navigation: a frosted stadium pill with the tabs, centred,
/// and an optional round glass action button on the right (e.g. "add").
///
/// The active tab is shown in the accent colour with a soft accent capsule
/// behind its icon.
class LiquidGlassBottomNav extends StatelessWidget {
  final List<IconData> icons;
  final List<String> labels;
  final List<Key> keys;
  final int currentIndex;
  final ValueChanged<int> onTap;

  /// Right round action button (separate element outside the pill).
  final IconData rightIcon;
  final VoidCallback? onRightTap;

  /// Tab indices for which the right button is shown; null = always.
  final Set<int>? rightVisibleForIndices;

  /// Accessibility label of the right button.
  final String? rightLabel;

  final double height;
  final double horizontalPadding;

  const LiquidGlassBottomNav({
    super.key,
    required this.icons,
    required this.labels,
    required this.keys,
    required this.currentIndex,
    required this.onTap,
    this.rightIcon = Icons.more_horiz,
    this.onRightTap,
    this.rightVisibleForIndices,
    this.rightLabel,
    this.height = kBottomNavHeight,
    this.horizontalPadding = 12.0,
  }) : assert(icons.length == labels.length,
            'icons and labels must be same length');

  @override
  Widget build(BuildContext context) {
    final navHeight =
        height < kGlassActionButtonSize ? kGlassActionButtonSize : height;
    final showRight = rightVisibleForIndices == null ||
        rightVisibleForIndices!.contains(currentIndex);
    // ~84 dp per tab, capped so the pill never spans the whole screen.
    final pillWidth = (icons.length * 84.0).clamp(168.0, 336.0);

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(horizontalPadding, 8, horizontalPadding, 4),
        child: SizedBox(
          width: double.infinity,
          height: navHeight,
          child: Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: pillWidth,
                height: navHeight,
                child: GlassPill(
                  borderRadius: 999,
                  padding:
                      const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                  child: Row(
                    children: List.generate(icons.length, (index) {
                      return Expanded(
                        child: _NavTabItem(
                          key: keys[index],
                          icon: icons[index],
                          label: labels[index],
                          isSelected: index == currentIndex,
                          onTap: () => onTap(index),
                        ),
                      );
                    }),
                  ),
                ),
              ),
              if (showRight)
                Positioned(
                  right: 0,
                  child: GlassActionButton(
                    key: const Key('right_fab'),
                    icon: rightIcon,
                    label: rightLabel ?? '',
                    onTap: onRightTap,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A single tappable tab inside [LiquidGlassBottomNav].
class _NavTabItem extends StatelessWidget {
  const _NavTabItem({
    super.key,
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final color = isSelected
        ? colorScheme.primary
        : colorScheme.onSurface.withValues(alpha: 0.55);

    return Semantics(
      selected: isSelected,
      label: label,
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
              decoration: BoxDecoration(
                color: isSelected
                    ? colorScheme.primary.withValues(alpha: 0.14)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Icon(icon, size: 22, color: color),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                softWrap: false,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 10,
                  color: color,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Cards & sections
// ─────────────────────────────────────────────────────────────────────────────

/// Rounded content card: muted surface fill, 20 dp radius, no shadow.
///
/// Backed by a [Material] so ink splashes of child [ListTile]s / [InkWell]s
/// render correctly.
class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final Color? color;
  final double borderRadius;

  const GlassCard({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.color,
    this.borderRadius = 20,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: margin ?? const EdgeInsets.symmetric(vertical: 6),
      child: Material(
        color: color ??
            colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(borderRadius),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: padding ?? const EdgeInsets.all(16),
          child: child,
        ),
      ),
    );
  }
}

/// Uppercase accent section header (Trailblazer settings style).
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.padding});

  final String title;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: padding ?? const EdgeInsets.fromLTRB(4, 24, 4, 8),
      child: Text(
        title.toUpperCase(),
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.primary,
          letterSpacing: 1.2,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// Small rounded icon badge in a category colour (used in list rows/tiles).
class CategoryIconBadge extends StatelessWidget {
  const CategoryIconBadge({
    super.key,
    required this.icon,
    required this.color,
    this.size = 40,
  });

  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      child: Icon(icon, color: color, size: size * 0.55),
    );
  }
}

/// Centered placeholder for empty lists.
class EmptyListHint extends StatelessWidget {
  const EmptyListHint({super.key, required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final color =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: color),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context)
                  .textTheme
                  .bodyLarge
                  ?.copyWith(color: color),
            ),
          ],
        ),
      ),
    );
  }
}

/// Small capsule label (e.g. "interpolated").
class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }
}

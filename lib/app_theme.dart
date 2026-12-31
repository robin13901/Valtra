import 'package:flutter/material.dart';

/// Brand and category colors for Valtra.
///
/// 2026-12 redesign: calm, modern palette modelled on the Trailblazer app —
/// a cool off-white (light) / deep navy (dark) canvas, a single teal accent
/// for actions and selection, and one saturated colour per utility so charts
/// and tiles stay recognisable at a glance.
class AppColors {
  AppColors._();

  // ── Accent ────────────────────────────────────────────────────────────────
  /// Primary accent (buttons, selection, active navigation).
  static const accent = Color(0xFF0D9488);

  /// Lighter accent used as primary in dark mode for contrast on navy.
  static const accentLight = Color(0xFF2DD4BF);

  // ── Canvas ────────────────────────────────────────────────────────────────
  static const lightBackground = Color(0xFFF3F4F6);
  static const lightSurface = Color(0xFFFFFFFF);
  static const lightOnSurface = Color(0xFF111827);

  static const darkBackground = Color(0xFF0B1220);
  static const darkSurface = Color(0xFF151E2E);
  static const darkOnSurface = Color(0xFFF3F4F6);

  static const lightError = Color(0xFFDC2626);
  static const darkError = Color(0xFFF87171);

  // ── Utility categories ────────────────────────────────────────────────────
  static const electricityColor = Color(0xFFF5A524);
  static const smartPlugColor = Color(0xFFA78BFA);
  static const gasColor = Color(0xFFF97316);
  static const waterColor = Color(0xFF38BDF8);
  static const heatingColor = Color(0xFFF43F5E);
  static const otherColor = Color(0xFF94A3B8);

  // ── Semantic ──────────────────────────────────────────────────────────────
  static const successColor = Color(0xFF22C55E);

  /// Accent for the current brightness (teal-600 light / teal-400 dark).
  static Color accentFor(Brightness brightness) =>
      brightness == Brightness.dark ? accentLight : accent;
}

/// Visual tokens of the tinted / frosted "glass" chrome (app bar, bottom
/// navigation pill, round action buttons) — the Trailblazer look: a
/// semi-transparent tint, a hairline border, a soft shadow and a backdrop blur
/// over the content that scrolls beneath.
class GlassTokens {
  GlassTokens._();

  /// Corner radius of glass pills.
  static const double pillBorderRadius = 28;

  /// Gaussian blur sigma behind frosted chrome.
  static const double frostedBlurSigma = 16;

  /// ~70 % of the light scaffold background.
  static const Color lightFrostedTint = Color(0xB3F3F4F6);

  /// ~70 % of the dark scaffold background.
  static const Color darkFrostedTint = Color(0xB30B1220);

  static const Color lightGlassBorder = Color(0x59FFFFFF);
  static const Color darkGlassBorder = Color(0x40FFFFFF);

  /// Soft drop shadow under floating chrome.
  static const List<BoxShadow> shadow = [
    BoxShadow(color: Color(0x25000000), blurRadius: 12, offset: Offset(0, 4)),
  ];

  static Color frostedTint(Brightness brightness) =>
      brightness == Brightness.dark ? darkFrostedTint : lightFrostedTint;

  static Color border(Brightness brightness) =>
      brightness == Brightness.dark ? darkGlassBorder : lightGlassBorder;
}

/// App theme configuration.
class AppTheme {
  AppTheme._();

  static ThemeData get lightTheme => _build(Brightness.light);

  static ThemeData get darkTheme => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final background =
        isDark ? AppColors.darkBackground : AppColors.lightBackground;
    final colorScheme = ColorScheme.fromSeed(
      seedColor: AppColors.accent,
      brightness: brightness,
    ).copyWith(
      primary: AppColors.accentFor(brightness),
      onPrimary: isDark ? AppColors.darkBackground : Colors.white,
      surface: background,
      onSurface: isDark ? AppColors.darkOnSurface : AppColors.lightOnSurface,
      error: isDark ? AppColors.darkError : AppColors.lightError,
    );
    final mutedFill =
        colorScheme.surfaceContainerHighest.withValues(alpha: 0.5);
    final hairline = colorScheme.onSurface.withValues(alpha: 0.08);
    const stadium = StadiumBorder();
    final baseTextTheme = ThemeData(brightness: brightness).textTheme;
    final textTheme = baseTextTheme.copyWith(
      headlineLarge: baseTextTheme.headlineLarge
          ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.5),
      headlineMedium: baseTextTheme.headlineMedium
          ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.4),
      headlineSmall: baseTextTheme.headlineSmall
          ?.copyWith(fontWeight: FontWeight.w600, letterSpacing: -0.2),
      titleLarge:
          baseTextTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600),
      titleMedium:
          baseTextTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      titleSmall:
          baseTextTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      textTheme: textTheme,
      scaffoldBackgroundColor: background,
      // Plain ripple: modern, cheap and independent of the ink-sparkle shader.
      splashFactory: InkRipple.splashFactory,
      dividerTheme: DividerThemeData(color: hairline, thickness: 1, space: 1),
      appBarTheme: AppBarTheme(
        backgroundColor: GlassTokens.frostedTint(brightness),
        foregroundColor: colorScheme.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle:
            textTheme.titleMedium?.copyWith(color: colorScheme.onSurface),
        shape: Border(
          bottom: BorderSide(color: GlassTokens.border(brightness), width: 0.5),
        ),
      ),
      cardTheme: CardThemeData(
        color: mutedFill,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      listTileTheme: ListTileThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        iconColor: colorScheme.onSurfaceVariant,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: mutedFill,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colorScheme.primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colorScheme.error, width: 1),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colorScheme.error, width: 1.5),
        ),
        floatingLabelStyle: TextStyle(color: colorScheme.primary),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: stadium,
          minimumSize: const Size(64, 48),
          padding: const EdgeInsets.symmetric(horizontal: 22),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: stadium,
          minimumSize: const Size(64, 48),
          side: BorderSide(color: colorScheme.onSurface.withValues(alpha: 0.15)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(shape: stadium),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          shape: stadium,
          side: BorderSide(color: colorScheme.onSurface.withValues(alpha: 0.12)),
          selectedBackgroundColor: colorScheme.primary.withValues(alpha: 0.16),
          selectedForegroundColor: colorScheme.primary,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: colorScheme.primary,
        foregroundColor: colorScheme.onPrimary,
        shape: const CircleBorder(),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: isDark ? AppColors.darkSurface : AppColors.lightSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
          side: BorderSide(color: GlassTokens.border(brightness)),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: background.withValues(alpha: 0.97),
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          side: BorderSide(color: GlassTokens.border(brightness)),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: colorScheme.inverseSurface,
        contentTextStyle: TextStyle(color: colorScheme.onInverseSurface),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      chipTheme: ChipThemeData(
        shape: stadium,
        side: BorderSide.none,
        backgroundColor: mutedFill,
      ),
      switchTheme: SwitchThemeData(
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),
      progressIndicatorTheme:
          ProgressIndicatorThemeData(color: colorScheme.primary),
    );
  }
}

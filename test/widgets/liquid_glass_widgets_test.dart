import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:valtra/app_theme.dart';
import 'package:valtra/widgets/liquid_glass_widgets.dart';

import '../helpers/test_utils.dart';

void main() {
  group('GlassPill', () {
    testWidgets('renders child inside a blurred, tinted, bordered pill',
        (tester) async {
      await tester.pumpWidget(buildThemedTestApp(
        const GlassPill(child: Text('Pill')),
      ));

      expect(find.text('Pill'), findsOneWidget);
      final backdrop =
          tester.widget<BackdropFilter>(find.byType(BackdropFilter));
      expect(
        backdrop.filter,
        ImageFilter.blur(
          sigmaX: GlassTokens.frostedBlurSigma,
          sigmaY: GlassTokens.frostedBlurSigma,
        ),
      );
      final tinted = tester
          .widgetList<Container>(find.byType(Container))
          .map((container) => container.decoration)
          .whereType<BoxDecoration>()
          .firstWhere((decoration) => decoration.color != null);
      expect(tinted.color, GlassTokens.lightFrostedTint);
      expect(tinted.border, isNotNull);
    });

    testWidgets('uses the dark frosted tint in dark mode', (tester) async {
      await tester.pumpWidget(buildThemedTestApp(
        const GlassPill(child: Text('Dark')),
        brightness: Brightness.dark,
      ));

      final tinted = tester
          .widgetList<Container>(find.byType(Container))
          .map((container) => container.decoration)
          .whereType<BoxDecoration>()
          .firstWhere((decoration) => decoration.color != null);
      expect(tinted.color, GlassTokens.darkFrostedTint);
    });
  });

  group('GlassCircle / GlassActionButton', () {
    testWidgets('GlassCircle has the requested size', (tester) async {
      await tester.pumpWidget(buildThemedTestApp(
        const Center(child: GlassCircle(size: 50, child: Icon(Icons.add))),
      ));

      expect(tester.getSize(find.byType(GlassCircle)), const Size(50, 50));
      expect(find.byIcon(Icons.add), findsOneWidget);
    });

    testWidgets('GlassActionButton fires onTap and exposes its label',
        (tester) async {
      var tapCount = 0;
      await tester.pumpWidget(buildThemedTestApp(
        Center(
          child: GlassActionButton(
            icon: Icons.add,
            label: 'Add',
            onTap: () => tapCount++,
          ),
        ),
      ));

      await tester.tap(find.byIcon(Icons.add));
      expect(tapCount, 1);
      expect(
        tester.getSize(find.byType(GlassCircle)),
        const Size(kGlassActionButtonSize, kGlassActionButtonSize),
      );
      expect(find.byTooltip('Add'), findsOneWidget);
    });

    testWidgets('buildCircleButton renders a glass action button',
        (tester) async {
      var pressed = false;
      await tester.pumpWidget(buildThemedTestApp(
        Builder(
          builder: (context) => Center(
            child: buildCircleButton(
              context: context,
              icon: Icons.settings,
              onPressed: () => pressed = true,
              size: 48,
            ),
          ),
        ),
      ));

      expect(find.byType(GlassActionButton), findsOneWidget);
      await tester.tap(find.byIcon(Icons.settings));
      expect(pressed, isTrue);
    });
  });

  group('buildLiquidGlassAppBar', () {
    Widget buildBar({
      String title = 'Title',
      String? subtitle,
      bool showBackButton = true,
      List<Widget>? actions,
      Brightness brightness = Brightness.light,
    }) {
      return buildThemedTestApp(
        Builder(
          builder: (context) => Stack(
            children: [
              buildLiquidGlassAppBar(
                context,
                title: title,
                subtitle: subtitle,
                showBackButton: showBackButton,
                actions: actions,
              ),
            ],
          ),
        ),
        brightness: brightness,
      );
    }

    testWidgets('renders title on a frosted background', (tester) async {
      await tester.pumpWidget(buildBar());

      expect(find.text('Title'), findsOneWidget);
      expect(find.byType(FrostedAppBarBackground), findsOneWidget);
      expect(find.byType(BackButton), findsOneWidget);
    });

    testWidgets('renders subtitle, actions and no back button',
        (tester) async {
      await tester.pumpWidget(buildBar(
        subtitle: 'Sub',
        showBackButton: false,
        actions: [IconButton(icon: const Icon(Icons.euro), onPressed: () {})],
        brightness: Brightness.dark,
      ));

      expect(find.text('Sub'), findsOneWidget);
      expect(find.byIcon(Icons.euro), findsOneWidget);
      expect(find.byType(BackButton), findsNothing);
    });

    testWidgets('liquidGlassAppBarHeight is status bar + toolbar',
        (tester) async {
      late double height;
      await tester.pumpWidget(buildThemedTestApp(Builder(builder: (context) {
        height = liquidGlassAppBarHeight(context);
        return const SizedBox();
      })));

      expect(height, kToolbarHeight);
    });
  });

  group('LiquidGlassBottomNav', () {
    Widget buildNav({
      int currentIndex = 0,
      ValueChanged<int>? onTap,
      VoidCallback? onRightTap,
      Set<int>? rightVisibleForIndices,
      Brightness brightness = Brightness.light,
    }) {
      return buildThemedTestApp(
        Align(
          alignment: Alignment.bottomCenter,
          child: LiquidGlassBottomNav(
            icons: const [Icons.insights_rounded, Icons.list],
            labels: const ['Analysis', 'List'],
            keys: const [Key('nav_0'), Key('nav_1')],
            currentIndex: currentIndex,
            onTap: onTap ?? (_) {},
            rightIcon: Icons.add,
            rightLabel: 'Add',
            onRightTap: onRightTap,
            rightVisibleForIndices: rightVisibleForIndices,
          ),
        ),
        brightness: brightness,
      );
    }

    testWidgets('renders icons and labels, selected tab in accent colour',
        (tester) async {
      await tester.pumpWidget(buildNav());

      expect(find.text('Analysis'), findsOneWidget);
      expect(find.text('List'), findsOneWidget);
      final selectedIcon =
          tester.widget<Icon>(find.byIcon(Icons.insights_rounded));
      expect(selectedIcon.color, AppColors.accent);
      final unselectedIcon = tester.widget<Icon>(find.byIcon(Icons.list));
      expect(unselectedIcon.color, isNot(AppColors.accent));
    });

    testWidgets('tapping a tab reports its index', (tester) async {
      int? tappedIndex;
      await tester.pumpWidget(buildNav(onTap: (index) => tappedIndex = index));

      await tester.tap(find.byKey(const Key('nav_1')));
      expect(tappedIndex, 1);
    });

    testWidgets('right button visible only for listed indices',
        (tester) async {
      await tester.pumpWidget(buildNav(rightVisibleForIndices: const {1}));
      expect(find.byKey(const Key('right_fab')), findsNothing);

      await tester.pumpWidget(
          buildNav(currentIndex: 1, rightVisibleForIndices: const {1}));
      expect(find.byKey(const Key('right_fab')), findsOneWidget);
    });

    testWidgets('right button always visible without index set and fires',
        (tester) async {
      var rightTaps = 0;
      await tester.pumpWidget(buildNav(
        onRightTap: () => rightTaps++,
        brightness: Brightness.dark,
      ));

      await tester.tap(find.byKey(const Key('right_fab')));
      expect(rightTaps, 1);
    });
  });

  group('GlassCard', () {
    testWidgets('renders child on a Material with default fill',
        (tester) async {
      await tester.pumpWidget(buildThemedTestApp(
        const GlassCard(child: Text('Hello')),
      ));

      expect(find.text('Hello'), findsOneWidget);
      final material = tester.widget<Material>(find
          .ancestor(of: find.text('Hello'), matching: find.byType(Material))
          .first);
      expect(material.borderRadius, BorderRadius.circular(20));
      expect(material.color, isNotNull);
    });

    testWidgets('honours custom colour, padding and margin', (tester) async {
      await tester.pumpWidget(buildThemedTestApp(
        const GlassCard(
          color: Colors.red,
          padding: EdgeInsets.all(32),
          margin: EdgeInsets.all(16),
          child: Text('Custom'),
        ),
      ));

      final material = tester.widget<Material>(find
          .ancestor(of: find.text('Custom'), matching: find.byType(Material))
          .first);
      expect(material.color, Colors.red);
    });

    testWidgets('ListTile inside renders without decoration assertion',
        (tester) async {
      await tester.pumpWidget(buildThemedTestApp(
        GlassCard(child: ListTile(title: const Text('Tile'), onTap: () {})),
      ));

      await tester.tap(find.text('Tile'));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  });

  group('small building blocks', () {
    testWidgets('SectionHeader renders uppercase accent text', (tester) async {
      await tester.pumpWidget(buildThemedTestApp(const SectionHeader('Data')));

      final text = tester.widget<Text>(find.text('DATA'));
      expect(text.style?.color, AppColors.accent);
    });

    testWidgets('CategoryIconBadge tints icon and background',
        (tester) async {
      await tester.pumpWidget(buildThemedTestApp(
        const CategoryIconBadge(icon: Icons.water_drop, color: Colors.blue),
      ));

      expect(tester.widget<Icon>(find.byIcon(Icons.water_drop)).color,
          Colors.blue);
    });

    testWidgets('EmptyListHint shows icon and message', (tester) async {
      await tester.pumpWidget(buildThemedTestApp(
        const EmptyListHint(icon: Icons.inbox, message: 'Nothing here'),
      ));

      expect(find.byIcon(Icons.inbox), findsOneWidget);
      expect(find.text('Nothing here'), findsOneWidget);
    });

    testWidgets('StatusChip shows label in colour', (tester) async {
      await tester.pumpWidget(buildThemedTestApp(
        const StatusChip(label: 'Interpolated', color: Colors.green),
      ));

      expect(
          tester.widget<Text>(find.text('Interpolated')).style?.color,
          Colors.green);
    });
  });

  group('noAnimRoute', () {
    testWidgets('pushes the page with a short fade', (tester) async {
      await tester.pumpWidget(buildThemedTestApp(Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context)
              .push(noAnimRoute<void>(const Text('Next page'))),
          child: const Text('Go'),
        ),
      )));

      await tester.tap(find.text('Go'));
      await tester.pump();
      expect(find.byType(FadeTransition), findsWidgets);
      await tester.pumpAndSettle();
      expect(find.text('Next page'), findsOneWidget);
    });
  });
}

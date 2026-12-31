import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:valtra/widgets/charts/chart_style.dart';

import '../../helpers/test_utils.dart';

void main() {
  group('niceAxisScale', () {
    test('rounds up to at most three nice steps', () {
      final scale = niceAxisScale(dataMinimum: 0, dataMaximum: 237);
      expect(scale.minimum, 0);
      expect(scale.interval, 100);
      expect(scale.maximum, 300);
    });

    test('handles an all-zero range', () {
      final scale = niceAxisScale(dataMinimum: 0, dataMaximum: 0);
      expect(scale.maximum, greaterThan(0));
    });

    test('pads a constant non-zero range', () {
      final scale = niceAxisScale(dataMinimum: 50, dataMaximum: 50);
      expect(scale.minimum, lessThan(50));
      expect(scale.maximum, greaterThan(50));
    });

    test('respects the minimum interval', () {
      final scale = niceAxisScale(
          dataMinimum: 0, dataMaximum: 2, minimumInterval: 1);
      expect(scale.interval, greaterThanOrEqualTo(1));
    });
  });

  group('formatAxisValue', () {
    test('uses locale grouping and decimals', () {
      expect(formatAxisValue(1500, 500, 'de'), '1.500');
      expect(formatAxisValue(1500, 500, 'en'), '1,500');
      expect(formatAxisValue(1.5, 0.5, 'de'), '1,5');
      expect(formatAxisValue(0.25, 0.25, 'en'), '0.25');
    });

    test('abbreviates large values', () {
      expect(formatAxisValue(20000, 10000, 'en'), '20k');
      expect(formatAxisValue(12500, 2500, 'de'), '12,5k');
    });
  });

  group('ChartStyle', () {
    late ChartStyle style;

    Future<void> pumpStyle(WidgetTester tester) async {
      await tester.pumpWidget(buildThemedTestApp(Builder(builder: (context) {
        style = ChartStyle.of(context);
        return const SizedBox();
      })));
    }

    testWidgets('grid has horizontal hairlines only, no border',
        (tester) async {
      await pumpStyle(tester);
      const scale = AxisScale(minimum: 0, maximum: 300, interval: 100);

      final grid = style.horizontalGrid(scale);
      expect(grid.drawVerticalLine, isFalse);
      expect(grid.horizontalInterval, 100);
      expect(grid.getDrawingHorizontalLine(100).dashArray, isNull);
      expect(style.noBorder.show, isFalse);
    });

    testWidgets('left titles skip the baseline label', (tester) async {
      await pumpStyle(tester);
      const scale = AxisScale(minimum: 0, maximum: 300, interval: 100);
      final titles = style.leftValueTitles(scale, 'en');
      expect(titles.sideTitles.showTitles, isTrue);
      expect(titles.sideTitles.interval, 100);
      final data = style.titles(left: titles, bottom: const AxisTitles());
      expect(data.topTitles.sideTitles.showTitles, isFalse);
      expect(data.rightTitles.sideTitles.showTitles, isFalse);
    });

    testWidgets('line has rounded caps and an area gradient', (tester) async {
      await pumpStyle(tester);
      final line = style.line(
          spots: const [FlSpot(0, 1), FlSpot(1, 2)], color: Colors.teal);
      expect(line.isCurved, isTrue);
      expect(line.isStrokeCapRound, isTrue);
      expect(line.belowBarData.show, isTrue);
      expect(line.dashArray, isNull);

      final dashed = style.line(
          spots: const [FlSpot(0, 1)],
          color: Colors.teal,
          dashed: true,
          showArea: false);
      expect(dashed.dashArray, [4, 4]);
      expect(dashed.belowBarData.show, isFalse);
    });

    testWidgets('bar width is clamped', (tester) async {
      expect(ChartStyle.barWidth(1000, 3), 18);
      expect(ChartStyle.barWidth(10, 12), 4);
      expect(ChartStyle.barWidth(100, 0), 14);
    });

    testWidgets('empty placeholder shows localized no-data text',
        (tester) async {
      await tester.pumpWidget(buildThemedTestApp(Builder(
          builder: (context) => ChartStyle.of(context).emptyPlaceholder())));
      expect(find.text('No data available'), findsOneWidget);
    });
  });

  group('cards & tiles', () {
    testWidgets('StatsCard renders title, subtitle, trailing and footer',
        (tester) async {
      await tester.pumpWidget(buildThemedTestApp(const StatsCard(
        title: 'Monthly',
        subtitle: 'kWh per month',
        trailing: Icon(Icons.tune),
        footer: Text('Legend'),
        child: SizedBox(height: 10),
      )));

      expect(find.text('Monthly'), findsOneWidget);
      expect(find.text('kWh per month'), findsOneWidget);
      expect(find.byIcon(Icons.tune), findsOneWidget);
      expect(find.text('Legend'), findsOneWidget);
    });

    testWidgets('KpiGrid lays out tiles two per row; null value shows dash',
        (tester) async {
      await tester.pumpWidget(buildThemedTestApp(const KpiGrid(tiles: [
        KpiTile(label: 'A', value: '1'),
        KpiTile(label: 'B', value: null, hint: Text('hint')),
        KpiTile(label: 'C', value: '3', valueColor: Colors.red),
      ])));

      expect(find.text('\u2013'), findsOneWidget);
      expect(find.text('hint'), findsOneWidget);
      expect(tester.getTopLeft(find.text('A')).dy,
          tester.getTopLeft(find.text('B')).dy);
      expect(tester.getTopLeft(find.text('C')).dy,
          greaterThan(tester.getTopLeft(find.text('A')).dy));
    });

    testWidgets('TrendIndicator picks icon by sign', (tester) async {
      await tester.pumpWidget(buildThemedTestApp(const Column(children: [
        TrendIndicator(changePercent: 5, label: 'up'),
        TrendIndicator(changePercent: -5, label: 'down'),
      ])));

      expect(find.byIcon(Icons.trending_up), findsOneWidget);
      expect(find.byIcon(Icons.trending_down), findsOneWidget);
    });

    testWidgets('ChartSegmentToggle reports the tapped option',
        (tester) async {
      bool? selected;
      await tester.pumpWidget(buildThemedTestApp(ChartSegmentToggle<bool>(
        options: const {false: 'Total', true: 'Per person'},
        selected: false,
        onChanged: (value) => selected = value,
      )));

      await tester.tap(find.text('Per person'));
      expect(selected, isTrue);
    });
  });
}

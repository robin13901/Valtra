import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:valtra/widgets/liquid_glass_widgets.dart';
import 'package:valtra/widgets/reading_card.dart';

import '../helpers/test_utils.dart';

void main() {
  group('ReadingCard', () {
    testWidgets('shows value, date, delta chip and note', (tester) async {
      await tester.pumpWidget(buildThemedTestApp(
        const ReadingCard(
          icon: Icons.electric_bolt,
          color: Colors.amber,
          valueText: '1,000.0 kWh',
          dateText: '01.03.2026, 10:00',
          deltaText: '+50.0 kWh',
          note: 'New counter started',
          noteColor: Colors.teal,
        ),
      ));

      expect(find.text('1,000.0 kWh'), findsOneWidget);
      expect(find.text('01.03.2026, 10:00'), findsOneWidget);
      expect(find.text('+50.0 kWh'), findsOneWidget);
      expect(find.text('New counter started'), findsOneWidget);
      expect(find.byType(GlassCard), findsOneWidget);
      expect(find.byType(PopupMenuButton<String>), findsNothing);
    });

    testWidgets('tap calls onTap, menu offers edit and delete',
        (tester) async {
      var taps = 0;
      var edits = 0;
      var deletes = 0;
      await tester.pumpWidget(buildThemedTestApp(
        ReadingCard(
          icon: Icons.water_drop,
          color: Colors.blue,
          valueText: '12.000 m³',
          dateText: 'today',
          note: 'First reading',
          noteItalic: true,
          onTap: () => taps++,
          onEdit: () => edits++,
          onDelete: () => deletes++,
        ),
      ));

      await tester.tap(find.text('12.000 m³'));
      expect(taps, 1);

      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(edits, 1);

      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(deletes, 1);
      expect(
        tester.widget<Text>(find.text('First reading')).style?.fontStyle,
        FontStyle.italic,
      );
    });

    testWidgets('interpolated reading shows chip and no menu',
        (tester) async {
      await tester.pumpWidget(buildThemedTestApp(
        ReadingCard(
          icon: Icons.local_fire_department,
          color: Colors.orange,
          valueText: '500.0 m³',
          dateText: '01.02.2026',
          isInterpolated: true,
          onDelete: () {},
        ),
      ));

      expect(find.text('Interpolated'), findsOneWidget);
      expect(find.byType(PopupMenuButton<String>), findsNothing);
    });

    testWidgets('embedded variant renders without own card', (tester) async {
      var taps = 0;
      await tester.pumpWidget(buildThemedTestApp(
        ReadingCard(
          icon: Icons.thermostat,
          color: Colors.red,
          valueText: '42.0',
          dateText: 'now',
          embedded: true,
          onTap: () => taps++,
        ),
        brightness: Brightness.dark,
      ));

      expect(find.byType(GlassCard), findsNothing);
      await tester.tap(find.text('42.0'));
      expect(taps, 1);
    });
  });
}

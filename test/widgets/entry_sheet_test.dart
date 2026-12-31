import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:valtra/widgets/entry_sheet.dart';

import '../helpers/test_utils.dart';

void main() {
  group('EntrySheetFrame / showEntrySheet', () {
    testWidgets('shows title, subtitle, content and actions; pops value',
        (tester) async {
      String? result;
      await tester.pumpWidget(buildThemedTestApp(Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            result = await showEntrySheet<String>(
              context: context,
              builder: (sheetContext) => EntrySheetFrame(
                title: const Text('Add Reading'),
                subtitle: const Text('Electricity'),
                actions: [
                  FilledButton(
                    onPressed: () => Navigator.of(sheetContext).pop('saved'),
                    child: const Text('Save'),
                  ),
                ],
                child: const Text('Form body'),
              ),
            );
          },
          child: const Text('Open'),
        ),
      )));

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Add Reading'), findsOneWidget);
      expect(find.text('Electricity'), findsOneWidget);
      expect(find.text('Form body'), findsOneWidget);

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(result, 'saved');
      expect(find.text('Form body'), findsNothing);
    });

    testWidgets('renders without actions and subtitle in dark mode',
        (tester) async {
      await tester.pumpWidget(buildThemedTestApp(
        const EntrySheetFrame(title: Text('Only title'), child: SizedBox()),
        brightness: Brightness.dark,
      ));

      expect(find.text('Only title'), findsOneWidget);
      expect(find.byType(Wrap), findsNothing);
    });
  });
}

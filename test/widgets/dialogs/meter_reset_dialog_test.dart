import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:valtra/l10n/app_localizations.dart';
import 'package:valtra/widgets/dialogs/meter_reset_dialog.dart';

void main() {
  Widget buildHost({
    required void Function(MeterResetResult?) onResult,
    double newValue = 51.0,
    double previousValue = 4419.0,
    String unit = 'kWh',
  }) {
    return MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      // Disable ink ripples: they load the ink_sparkle fragment shader, which
      // fails to decode in the test environment (engine/shader mismatch).
      theme: ThemeData(splashFactory: NoSplash.splashFactory),
      home: Builder(
        builder: (context) => Scaffold(
          body: ElevatedButton(
            onPressed: () async {
              final result = await MeterResetDialog.show(
                context,
                newValue: newValue,
                previousValue: previousValue,
                unit: unit,
              );
              onResult(result);
            },
            child: const Text('Open'),
          ),
        ),
      ),
    );
  }

  group('MeterResetDialog', () {
    testWidgets('renders title and previous value in message', (tester) async {
      await tester.pumpWidget(buildHost(onResult: (_) {}));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Meter changed?'), findsOneWidget);
      expect(find.textContaining('4419.0 kWh'), findsOneWidget);
      expect(find.text('Confirm change'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
    });

    testWidgets('confirm with empty field returns null previousMeterValue',
        (tester) async {
      MeterResetResult? captured;
      await tester.pumpWidget(buildHost(onResult: (r) => captured = r));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Confirm change'));
      await tester.pumpAndSettle();

      expect(captured, isNotNull);
      expect(captured!.confirmed, true);
      expect(captured!.previousMeterValue, isNull);
    });

    testWidgets('confirm with value returns parsed previousMeterValue',
        (tester) async {
      MeterResetResult? captured;
      await tester.pumpWidget(buildHost(onResult: (r) => captured = r));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField), '4500');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm change'));
      await tester.pumpAndSettle();

      expect(captured, isNotNull);
      expect(captured!.previousMeterValue, 4500.0);
    });

    testWidgets('value below previous shows validation error and disables save',
        (tester) async {
      MeterResetResult? captured;
      await tester.pumpWidget(buildHost(onResult: (r) => captured = r));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      // 4000 < 4419 → invalid old final value.
      await tester.enterText(find.byType(TextFormField), '4000');
      await tester.pumpAndSettle();

      expect(find.textContaining('Must be >='), findsOneWidget);

      // Save is disabled → tapping does nothing, dialog stays open.
      await tester.tap(find.text('Confirm change'));
      await tester.pumpAndSettle();
      expect(captured, isNull);
      expect(find.text('Meter changed?'), findsOneWidget);
    });

    testWidgets('cancel returns null', (tester) async {
      MeterResetResult? captured;
      var called = false;
      await tester.pumpWidget(buildHost(onResult: (r) {
        captured = r;
        called = true;
      }));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(called, true);
      expect(captured, isNull);
    });
  });
}

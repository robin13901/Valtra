import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../l10n/app_localizations.dart';

/// Result of the [MeterResetDialog].
class MeterResetResult {
  /// Whether the user confirmed the reset.
  final bool confirmed;

  /// The final value of the old meter, if the user provided it.
  /// Null means "unknown" — the crossing period will be shown as a gap.
  final double? previousMeterValue;

  const MeterResetResult({
    required this.confirmed,
    this.previousMeterValue,
  });
}

/// Confirmation dialog shown when a new reading value is lower than the
/// previous one — asking whether the meter was changed/reset.
///
/// Offers an OPTIONAL field for the final value of the old meter: if filled,
/// consumption is bridged continuously across the reset; if left empty, the
/// crossing period is left as a gap.
class MeterResetDialog extends StatefulWidget {
  /// The value the user just entered (the new, lower reading).
  final double newValue;

  /// The last reading of the old meter (the previous, higher value).
  final double previousValue;

  /// Unit label to display (e.g. kWh, m³).
  final String unit;

  const MeterResetDialog({
    super.key,
    required this.newValue,
    required this.previousValue,
    required this.unit,
  });

  /// Shows the dialog. Returns the result if confirmed, or null if cancelled.
  static Future<MeterResetResult?> show(
    BuildContext context, {
    required double newValue,
    required double previousValue,
    required String unit,
  }) {
    return showDialog<MeterResetResult>(
      context: context,
      builder: (context) => MeterResetDialog(
        newValue: newValue,
        previousValue: previousValue,
        unit: unit,
      ),
    );
  }

  @override
  State<MeterResetDialog> createState() => _MeterResetDialogState();
}

class _MeterResetDialogState extends State<MeterResetDialog> {
  late final TextEditingController _oldFinalController;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    _oldFinalController = TextEditingController();
    _oldFinalController.addListener(_onValueChanged);
  }

  @override
  void dispose() {
    _oldFinalController.removeListener(_onValueChanged);
    _oldFinalController.dispose();
    super.dispose();
  }

  void _onValueChanged() {
    final text = _oldFinalController.text.trim();
    if (text.isEmpty) {
      setState(() => _validationError = null);
      return;
    }
    final parsed = double.tryParse(text);
    if (parsed == null) return;

    final l10n = AppLocalizations.of(context)!;
    // A plausible old final value must be >= the last old reading.
    if (parsed < widget.previousValue) {
      setState(() => _validationError = l10n.oldMeterFinalValueTooLow(
          '${widget.previousValue} ${widget.unit}'));
    } else {
      setState(() => _validationError = null);
    }
  }

  bool get _hasValidationError => _validationError != null;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return AlertDialog(
      title: Text(l10n.meterResetTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.meterResetMessage(
              '${widget.previousValue} ${widget.unit}')),
          const SizedBox(height: 16),
          TextFormField(
            controller: _oldFinalController,
            decoration: InputDecoration(
              labelText: l10n.oldMeterFinalValue,
              helperText: l10n.oldMeterFinalValueHelper,
              helperMaxLines: 3,
              suffixText: widget.unit,
              errorText: _validationError,
            ),
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: _hasValidationError ? null : _onConfirm,
          child: Text(l10n.confirmReset),
        ),
      ],
    );
  }

  void _onConfirm() {
    final text = _oldFinalController.text.trim();
    final previousMeterValue = text.isEmpty ? null : double.tryParse(text);
    Navigator.of(context).pop(MeterResetResult(
      confirmed: true,
      previousMeterValue: previousMeterValue,
    ));
  }
}

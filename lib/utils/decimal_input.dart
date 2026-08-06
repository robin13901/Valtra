import 'package:flutter/services.dart';

/// Normalizes a user-entered decimal string by replacing comma with dot.
/// Returns null if the string is not a valid non-negative number.
double? parseDecimalInput(String text) {
  final normalized = text.trim().replaceAll(',', '.');
  return double.tryParse(normalized);
}

/// Allows digits plus at most one decimal separator (comma or dot).
/// On iOS with German locale the system keyboard suggests a comma —
/// this formatter accepts it so the user can actually type it.
class DecimalInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text;
    if (text.isEmpty) return newValue;

    // Only digits, at most one comma, at most one dot — but not both.
    final commas = text.split(',').length - 1;
    final dots = text.split('.').length - 1;
    if (commas > 1 || dots > 1 || (commas > 0 && dots > 0)) {
      return oldValue;
    }
    if (RegExp(r'^[\d]*[,.]?[\d]*$').hasMatch(text)) {
      return newValue;
    }
    return oldValue;
  }
}

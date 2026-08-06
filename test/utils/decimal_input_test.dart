import 'package:flutter_test/flutter_test.dart';
import 'package:valtra/utils/decimal_input.dart';

void main() {
  group('parseDecimalInput', () {
    test('parses integer', () => expect(parseDecimalInput('123'), 123.0));
    test('parses dot decimal', () => expect(parseDecimalInput('12.34'), 12.34));
    test('parses comma decimal', () => expect(parseDecimalInput('12,34'), 12.34));
    test('parses zero', () => expect(parseDecimalInput('0'), 0.0));
    test('trims whitespace', () => expect(parseDecimalInput('  5,5  '), 5.5));
    test('returns null for empty', () => expect(parseDecimalInput(''), isNull));
    test('returns null for letters', () => expect(parseDecimalInput('abc'), isNull));
    test('returns null for double separator', () => expect(parseDecimalInput('1.2,3'), isNull));
  });

  group('DecimalInputFormatter', () {
    late DecimalInputFormatter formatter;

    setUp(() => formatter = DecimalInputFormatter());

    TextEditingValue fmt(String text) => formatter.formatEditUpdate(
          TextEditingValue.empty,
          TextEditingValue(text: text),
        );

    test('allows digits only', () => expect(fmt('123').text, '123'));
    test('allows dot separator', () => expect(fmt('12.3').text, '12.3'));
    test('allows comma separator', () => expect(fmt('12,3').text, '12,3'));
    test('allows leading dot', () => expect(fmt('.5').text, '.5'));
    test('allows leading comma', () => expect(fmt(',5').text, ',5'));
    test('rejects two dots', () {
      final result = formatter.formatEditUpdate(
        const TextEditingValue(text: '1.2'),
        const TextEditingValue(text: '1.2.3'),
      );
      expect(result.text, '1.2');
    });
    test('rejects two commas', () {
      final result = formatter.formatEditUpdate(
        const TextEditingValue(text: '1,2'),
        const TextEditingValue(text: '1,2,3'),
      );
      expect(result.text, '1,2');
    });
    test('rejects mixed dot and comma', () {
      final result = formatter.formatEditUpdate(
        const TextEditingValue(text: '1.2'),
        const TextEditingValue(text: '1.2,3'),
      );
      expect(result.text, '1.2');
    });
    test('rejects letters', () {
      final result = formatter.formatEditUpdate(
        const TextEditingValue(text: '1'),
        const TextEditingValue(text: '1a'),
      );
      expect(result.text, '1');
    });
    test('allows empty string', () => expect(fmt('').text, ''));
  });
}

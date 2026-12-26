import 'package:flutter_test/flutter_test.dart';
import 'package:resthouse_app/utils/money.dart';
import 'package:resthouse_app/utils/money_input.dart';

void main() {
  test('parses Western, Arabic-Indic, and Eastern digits into minor units', () {
    expect(MoneyInput.parse('300').minor, 30000);
    expect(MoneyInput.parse('٣٠٠').minor, 30000);
    expect(MoneyInput.parse('٣٠٠').riyals, 300);
    expect(MoneyInput.parse('۰۵۰۰').minor, 50000);
    expect(MoneyInput.parse('۰۵۰۰').riyals, 500);
    expect(MoneyInput.parse('١٬٥٠٠٫٥٠').minor, 150050);
    expect(MoneyInput.parse('1,500.50').minor, 150050);
    expect(MoneyInput.parse('  1,500  ').minor, 150000);
    expect(MoneyInput.parse('300 ر.س').minor, 30000);
    expect(MoneyInput.parse('300 ريال').minor, 30000);
    expect(MoneyInput.parse('1,500').riyals, 1500);
  });

  test('accepts Arabic comma, riyal signs, paste marks, and mixed digits', () {
    expect(MoneyInput.parse('١،٥٠٠').minor, 150000);
    expect(MoneyInput.parse('١،٥٠٠').riyals, 1500);
    expect(MoneyInput.parse('1٢3.٤٥').minor, 12345);
    expect(MoneyInput.parse('1٢3.٤٥').riyals, 123.45);
    expect(MoneyInput.parse('300 ﷼').minor, 30000);
    expect(MoneyInput.parse('300 \u20C1').minor, 30000);
    expect(MoneyInput.parse('\u200F1,500\u200E').minor, 150000);
    expect(MoneyInput.parse('\u00A01\u202A,500\u202C').minor, 150000);
    expect(MoneyInput.parse('\u20661,500.50\u2069').minor, 150050);
  });

  test('rejects empty, letters, signs, grouping errors, and extra decimals', () {
    const invalid = <String>[
      'abc',
      '300abc',
      '-300',
      '+300',
      '1.2.3',
      '1,50,0',
      '12,34',
      '15,00',
      '1.',
      '.50',
      '1,500.505',
      '1e3',
      'NaN',
      '1.500,00',
      '١،٥٠،٠',
    ];
    for (final raw in invalid) {
      final parsed = MoneyInput.parse(raw);
      expect(parsed.isValid, isFalse, reason: raw);
      expect(parsed.minor, isNull, reason: raw);
      expect(parsed.error, MoneyInput.invalidMessage, reason: raw);
    }
  });

  test('uses distinct errors for empty, zero, thousands-dot, and the cap', () {
    expect(MoneyInput.parse('').error, MoneyInput.emptyRequiredMessage);
    expect(MoneyInput.parse('   ').error, MoneyInput.emptyRequiredMessage);
    expect(MoneyInput.parse('0').error, MoneyInput.zeroNotAllowedMessage);
    expect(MoneyInput.parse('٠').error, MoneyInput.zeroNotAllowedMessage);
    expect(MoneyInput.parse('1.500').error, MoneyInput.thousandsDotHintMessage);
    expect(MoneyInput.parse('١.٥٠٠').error, MoneyInput.thousandsDotHintMessage);
    expect(MoneyInput.parse('999,999,999.99').minor, MoneyInput.maxMinor);
    expect(
      MoneyInput.parse('1,000,000,000').error,
      MoneyInput.maxAmountMessage,
    );
    expect(
      MoneyInput.parse('999,999,999.999').error,
      MoneyInput.invalidMessage,
    );
  });

  test('allows explicit zero only when requested and never silently coerces', () {
    expect(MoneyInput.parse('', required: false, allowZero: true).minor, 0);
    expect(MoneyInput.parse('0', allowZero: true).minor, 0);
    expect(MoneyInput.parse('٠', allowZero: true).riyals, 0);
    expect(MoneyInput.parse('abc', required: false).isValid, isFalse);
    expect(MoneyInput.parse('abc', required: false).minor, isNull);
  });

  test('formats stored amounts with thousands separators', () {
    expect(MoneyInput.format(1500.5), '1,500.50');
    expect(MoneyInput.format(300, withCurrency: true), '300.00 ر.س');
    expect(MoneyInput.format(1000, withCurrency: true), '1,000.00 ر.س');
    expect(MoneyInput.formatForField('٣٠٠'), '300.00');
  });

  test('display amounts omit decimals for whole riyals and keep two otherwise', () {
    expect(Money.format(300), '300');
    expect(Money.format(1000), '1,000');
    expect(Money.format(1500.5), '1,500.50');
    expect(Money.format(80, withCurrency: true), '80 ر.س');
    expect(Money.format(220.5, withCurrency: true), '220.50 ر.س');
    expect(Money.format(-1250, withCurrency: true), '-1,250 ر.س');
  });

  test('display to parse round-trip keeps the same minor units', () {
    const samples = <num>[0, 300, 1500.5, 123.45, 999999999.99];
    for (final value in samples) {
      final displayed = MoneyInput.format(value);
      final parsed = MoneyInput.parse(
        displayed,
        allowZero: true,
        required: value != 0,
      );
      expect(parsed.isValid, isTrue, reason: '$value -> $displayed');
      expect(parsed.minor, Money.toMinor(value), reason: '$value -> $displayed');
      final reformatted = MoneyInput.formatForField(displayed);
      expect(reformatted, isNotNull, reason: '$value -> $displayed');
      expect(reformatted, displayed, reason: '$value -> $displayed');
      expect(
        MoneyInput.parse(reformatted!, allowZero: true).minor,
        Money.toMinor(value),
        reason: '$value -> $displayed',
      );
    }
  });
}

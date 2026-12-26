/// Money is calculated in integer halalas. The existing database and JSON
/// format retain riyal values so older installations and backups stay readable.
class Money {
  const Money._();

  /// Display currency label used across the app.
  static const currencyLabel = 'ر.س';

  static int toMinor(num value) {
    if (!value.isFinite || value.abs() > 9000000000000) {
      throw ArgumentError('قيمة المبلغ غير صالحة.');
    }
    return (value * 100).round();
  }

  static double fromMinor(int value) => value / 100;

  static double normalize(num value) => fromMinor(toMinor(value));

  static int sumMinor(Iterable<Map<String, dynamic>> rows, String field) =>
      rows.fold<int>(0, (sum, row) => sum + toMinor((row[field] as num?) ?? 0));

  /// Display rule: whole amounts omit decimals; fractional amounts always show
  /// exactly two decimals; thousands are grouped with commas.
  static String format(num value, {bool withCurrency = false}) {
    return formatMinor(toMinor(value), withCurrency: withCurrency);
  }

  static String formatMinor(int minor, {bool withCurrency = false}) {
    final negative = minor < 0;
    final abs = minor.abs();
    final whole = abs ~/ 100;
    final fraction = abs % 100;
    final grouped = _groupThousands(whole);
    final sign = negative ? '-' : '';
    final amount = fraction == 0
        ? '$sign$grouped'
        : '$sign$grouped.${fraction.toString().padLeft(2, '0')}';
    return withCurrency ? '$amount $currencyLabel' : amount;
  }

  static String _groupThousands(int value) {
    final digits = value.toString();
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      final remaining = digits.length - i;
      buffer.write(digits[i]);
      if (remaining > 1 && remaining % 3 == 1) buffer.write(',');
    }
    return buffer.toString();
  }
}

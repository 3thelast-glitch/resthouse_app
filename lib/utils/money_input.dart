import 'money.dart';

class MoneyParseResult {
  const MoneyParseResult._({this.minor, this.error});

  const MoneyParseResult.ok(int minor) : this._(minor: minor);

  const MoneyParseResult.invalid([String error = MoneyInput.invalidMessage])
    : this._(error: error);

  final int? minor;
  final String? error;

  bool get isValid => minor != null;

  double? get riyals => minor == null ? null : Money.fromMinor(minor!);
}

/// Parses user-entered money into integer halalas.
class MoneyInput {
  const MoneyInput._();

  static const invalidMessage = 'أدخل مبلغًا صحيحًا مثل 1,500 أو ٣٠٠';
  static const emptyRequiredMessage = 'أدخل المبلغ';
  static const zeroNotAllowedMessage = 'يجب أن يكون المبلغ أكبر من صفر';
  static const thousandsDotHintMessage = 'هل تقصد 1500؟ اكتبها بدون نقطة';
  static const maxAmountMessage = 'المبلغ أكبر من الحد المسموح';

  /// 999,999,999.99 riyals in halalas.
  static const maxMinor = 99999999999;

  static final _pasteNoise = RegExp(
    r'[\u00A0\u2007\u202F\u200E\u200F\u202A\u202B\u202C\u202D\u202E\u2066\u2067\u2068\u2069]',
  );
  static final _thousandsDotPattern = RegExp(r'^[0-9]+\.[0-9]{3}$');

  static MoneyParseResult parse(
    String? raw, {
    bool required = true,
    bool allowZero = false,
  }) {
    var text = _stripPasteNoise(raw ?? '').trim();
    if (text.isEmpty) {
      if (!required) return const MoneyParseResult.ok(0);
      return const MoneyParseResult.invalid(emptyRequiredMessage);
    }

    text = _stripCurrencyAffix(text).trim();
    if (text.isEmpty) return const MoneyParseResult.invalid();
    if (text.startsWith('-') || text.startsWith('−') || text.startsWith('+')) {
      return const MoneyParseResult.invalid();
    }

    text = _normalizeDigits(text);
    if (RegExp(r'[^0-9.,٬،٫]').hasMatch(text)) {
      return const MoneyParseResult.invalid();
    }

    if (_thousandsDotPattern.hasMatch(text)) {
      return const MoneyParseResult.invalid(thousandsDotHintMessage);
    }

    final decimalMatches = RegExp(r'[.٫]').allMatches(text).length;
    if (decimalMatches > 1) return const MoneyParseResult.invalid();

    String integerPart;
    String fractionPart = '';
    if (decimalMatches == 1) {
      final separatorIndex = text.contains('.')
          ? text.indexOf('.')
          : text.indexOf('٫');
      integerPart = text.substring(0, separatorIndex);
      fractionPart = text.substring(separatorIndex + 1);
      if (integerPart.isEmpty || fractionPart.isEmpty) {
        return const MoneyParseResult.invalid();
      }
      if (fractionPart.length > 2 || !RegExp(r'^[0-9]+$').hasMatch(fractionPart)) {
        return const MoneyParseResult.invalid();
      }
    } else {
      integerPart = text;
    }

    if (!_isValidIntegerPart(integerPart)) {
      return const MoneyParseResult.invalid();
    }

    final digits = integerPart.replaceAll(RegExp(r'[,٬،]'), '');
    if (digits.isEmpty) return const MoneyParseResult.invalid();
    final significant = digits.replaceFirst(RegExp(r'^0+'), '');
    if (significant.length > 9) {
      return const MoneyParseResult.invalid(maxAmountMessage);
    }
    final whole = int.tryParse(digits);
    if (whole == null) return const MoneyParseResult.invalid();
    final fraction = fractionPart.isEmpty
        ? 0
        : int.parse(fractionPart.padRight(2, '0'));
    final minor = whole * 100 + fraction;
    if (minor < 0) return const MoneyParseResult.invalid();
    if (minor > maxMinor) {
      return const MoneyParseResult.invalid(maxAmountMessage);
    }
    if (minor == 0 && !allowZero) {
      return const MoneyParseResult.invalid(zeroNotAllowedMessage);
    }
    return MoneyParseResult.ok(minor);
  }

  static String format(
    num value, {
    int fractionDigits = 2,
    bool withCurrency = false,
  }) {
    final minor = Money.toMinor(value);
    return formatMinor(
      minor,
      fractionDigits: fractionDigits,
      withCurrency: withCurrency,
    );
  }

  static String formatMinor(
    int minor, {
    int fractionDigits = 2,
    bool withCurrency = false,
  }) {
    final negative = minor < 0;
    final abs = minor.abs();
    final whole = abs ~/ 100;
    final fraction = abs % 100;
    final grouped = _groupThousands(whole);
    final sign = negative ? '-' : '';
    final amount = fractionDigits <= 0
        ? '$sign$grouped'
        : '$sign$grouped.${fraction.toString().padLeft(2, '0')}';
    return withCurrency ? '$amount ر.س' : amount;
  }

  /// Reformats a field value for display. Explicit zero such as `0.00` is a
  /// valid formatted amount here; save paths still call [parse] with the
  /// field's own allowZero rule.
  static String? formatForField(
    String raw, {
    bool allowZero = true,
    bool required = true,
  }) {
    final parsed = parse(
      raw,
      allowZero: allowZero,
      required: required && _stripPasteNoise(raw).trim().isNotEmpty,
    );
    if (!parsed.isValid) return null;
    if (_stripPasteNoise(raw).trim().isEmpty) return '';
    return formatMinor(parsed.minor!);
  }

  static bool _isValidIntegerPart(String integerPart) {
    if (integerPart.isEmpty) return false;
    final separators = <String>{
      if (integerPart.contains(',')) ',',
      if (integerPart.contains('٬')) '٬',
      if (integerPart.contains('،')) '،',
    };
    if (separators.isEmpty) return RegExp(r'^[0-9]+$').hasMatch(integerPart);
    if (separators.length > 1) return false;
    final separator = separators.single;
    final groups = integerPart.split(separator);
    if (groups.length < 2) return false;
    if (groups.first.isEmpty ||
        groups.first.length > 3 ||
        !RegExp(r'^[0-9]+$').hasMatch(groups.first)) {
      return false;
    }
    for (var i = 1; i < groups.length; i++) {
      if (groups[i].length != 3 || !RegExp(r'^[0-9]{3}$').hasMatch(groups[i])) {
        return false;
      }
    }
    return true;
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

  static String _stripPasteNoise(String text) => text.replaceAll(_pasteNoise, '');

  static String _stripCurrencyAffix(String text) {
    return text
        .replaceFirst(
          RegExp(r'^(ر\.?\s*س\.?|ريال|﷼|\u20C1|sar)\s*', caseSensitive: false),
          '',
        )
        .replaceFirst(
          RegExp(
            r'\s*(ر\.?\s*س\.?|ريال|﷼|\u20C1|sar)\s*$',
            caseSensitive: false,
          ),
          '',
        )
        .trim();
  }

  static String _normalizeDigits(String text) {
    final buffer = StringBuffer();
    for (final rune in text.runes) {
      if (rune >= 0x0660 && rune <= 0x0669) {
        buffer.write(rune - 0x0660);
      } else if (rune >= 0x06F0 && rune <= 0x06F9) {
        buffer.write(rune - 0x06F0);
      } else {
        buffer.writeCharCode(rune);
      }
    }
    return buffer.toString();
  }
}

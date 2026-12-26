class PhoneParseResult {
  const PhoneParseResult._({this.canonical, this.error});

  const PhoneParseResult.ok(String canonical) : this._(canonical: canonical);

  const PhoneParseResult.empty() : this._();

  const PhoneParseResult.invalid([String error = PhoneInput.invalidMessage])
    : this._(error: error);

  final String? canonical;
  final String? error;

  bool get isValid => canonical != null;
  bool get isEmpty => canonical == null && error == null;
}

class PhoneInput {
  const PhoneInput._();

  static const invalidMessage =
      'أدخل رقم جوال صحيح مثل 0501234567، وللرقم الدولي ابدأ بـ + ورمز الدولة';

  static final _pasteNoise = RegExp(
    r'[\u00A0\u2007\u202F\u200E\u200F\u202A\u202B\u202C\u202D\u202E\u2066\u2067\u2068\u2069]',
  );

  static PhoneParseResult parse(String? raw, {bool required = true}) {
    final original = _stripPasteNoise(raw ?? '');
    if (original.trim().isEmpty) {
      return required
          ? const PhoneParseResult.invalid()
          : const PhoneParseResult.empty();
    }

    var text = _normalizeDigits(original).trim();
    text = text.replaceAll(RegExp(r'[\s\-()]'), '');
    if (text.startsWith('00')) {
      text = '+${text.substring(2)}';
    }

    if (text.startsWith('+')) {
      final digits = text.substring(1);
      if (!RegExp(r'^[0-9]+$').hasMatch(digits)) {
        return const PhoneParseResult.invalid();
      }
      if (digits.startsWith('966')) {
        return _saudiFromInternational(digits);
      }
      if (digits.length < 8 || digits.length > 15) {
        return const PhoneParseResult.invalid();
      }
      return PhoneParseResult.ok('+$digits');
    }

    if (!RegExp(r'^[0-9]+$').hasMatch(text)) {
      return const PhoneParseResult.invalid();
    }
    if (text.startsWith('966')) {
      return _saudiFromInternational(text);
    }
    if (text.startsWith('05') && text.length == 10) {
      return PhoneParseResult.ok('+966${text.substring(1)}');
    }
    if (text.startsWith('5') && text.length == 9) {
      return PhoneParseResult.ok('+966$text');
    }
    return const PhoneParseResult.invalid();
  }

  /// Local grouped Saudi display. Storage stays canonical `+9665xxxxxxxx`.
  static String display(Object? raw) {
    final value = raw?.toString() ?? '';
    final parsed = parse(value, required: false);
    final canonical = parsed.canonical;
    if (canonical != null &&
        canonical.startsWith('+966') &&
        canonical.length == 13) {
      final local = '0${canonical.substring(4)}';
      return '${local.substring(0, 3)} ${local.substring(3, 6)} ${local.substring(6)}';
    }
    return canonical ?? value;
  }

  static bool sameNumber(Object? left, Object? right) {
    final leftParsed = parse(left?.toString(), required: false);
    final rightParsed = parse(right?.toString(), required: false);
    if (leftParsed.canonical != null && rightParsed.canonical != null) {
      return leftParsed.canonical == rightParsed.canonical;
    }
    return (left?.toString() ?? '') == (right?.toString() ?? '');
  }

  /// Canonical form when parseable, otherwise the trimmed stored text.
  static String comparisonKey(Object? raw) {
    final text = raw?.toString() ?? '';
    return parse(text, required: false).canonical ?? text.trim();
  }

  /// True when [field] still represents the stored phone, including a legacy
  /// or invalid stored value shown as-is. Name-only edits must not revalidate.
  static bool isUnchangedFromStored(String? field, Object? stored) {
    final fieldText = _stripPasteNoise(field ?? '').trim();
    final storedText = stored?.toString().trim() ?? '';
    if (fieldText == storedText) return true;
    if (fieldText == display(stored).trim()) return true;
    return sameNumber(fieldText, storedText);
  }

  static bool matchesQuery(Object? phone, String query) {
    final rawPhone = phone?.toString() ?? '';
    if (query.trim().isEmpty) return true;
    if (rawPhone.contains(query.trim())) return true;
    final phoneDigits = _digitsOnly(_normalizeDigits(rawPhone));
    final queryDigits = _digitsOnly(_normalizeDigits(query));
    if (queryDigits.isEmpty) {
      return rawPhone.toLowerCase().contains(query.trim().toLowerCase());
    }
    if (phoneDigits.contains(queryDigits)) return true;
    final parsedPhone = parse(rawPhone, required: false).canonical;
    final parsedQuery = parse(query, required: false).canonical;
    if (parsedPhone != null && parsedQuery != null) {
      return parsedPhone == parsedQuery;
    }
    if (parsedPhone != null && queryDigits.isNotEmpty) {
      return _digitsOnly(parsedPhone).contains(queryDigits);
    }
    return false;
  }

  static PhoneParseResult _saudiFromInternational(String digits) {
    var national = digits.startsWith('966') ? digits.substring(3) : digits;
    if (national.startsWith('0')) {
      national = national.substring(1);
    }
    if (national.length != 9 || !national.startsWith('5')) {
      return const PhoneParseResult.invalid();
    }
    return PhoneParseResult.ok('+966$national');
  }

  static String _stripPasteNoise(String text) => text.replaceAll(_pasteNoise, '');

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

  static String _digitsOnly(String text) => text.replaceAll(RegExp(r'[^0-9]'), '');
}

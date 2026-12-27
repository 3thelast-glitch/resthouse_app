import 'money.dart';

/// Converts a money amount into Arabic words for receipts (tafqeet).
///
/// Whole riyals omit the halala clause. A fractional amount appends the exact
/// halala wording, for example `وخمسون هللة`. The result always ends with
/// `فقط لا غير`.
class AmountWords {
  const AmountWords._();

  static const _ones = <String>[
    '',
    'واحد',
    'اثنان',
    'ثلاثة',
    'أربعة',
    'خمسة',
    'ستة',
    'سبعة',
    'ثمانية',
    'تسعة',
  ];

  static const _teens = <String>[
    'عشرة',
    'أحد عشر',
    'اثنا عشر',
    'ثلاثة عشر',
    'أربعة عشر',
    'خمسة عشر',
    'ستة عشر',
    'سبعة عشر',
    'ثمانية عشر',
    'تسعة عشر',
  ];

  static const _tens = <String>[
    '',
    'عشرة',
    'عشرون',
    'ثلاثون',
    'أربعون',
    'خمسون',
    'ستون',
    'سبعون',
    'ثمانون',
    'تسعون',
  ];

  static const _hundreds = <String>[
    '',
    'مائة',
    'مائتان',
    'ثلاثمائة',
    'أربعمائة',
    'خمسمائة',
    'ستمائة',
    'سبعمائة',
    'ثمانمائة',
    'تسعمائة',
  ];

  /// Arabic tafqeet for [amount] in Saudi riyals.
  static String tafqeet(num amount) {
    final minor = Money.toMinor(amount).abs();
    final riyals = minor ~/ 100;
    final halalas = minor % 100;
    final riyalPart = _riyalPhrase(riyals);
    if (halalas == 0) {
      return '$riyalPart فقط لا غير';
    }
    final halalaPart = _halalaPhrase(halalas);
    if (riyals == 0) {
      return '$halalaPart فقط لا غير';
    }
    return '$riyalPart و$halalaPart فقط لا غير';
  }

  static String integerToWords(int value) {
    if (value < 0) {
      throw ArgumentError.value(value, 'value', 'العدد يجب ألا يكون سالباً.');
    }
    if (value == 0) return 'صفر';
    if (value > 999999999) {
      throw ArgumentError.value(value, 'value', 'العدد أكبر من الحد المدعوم.');
    }

    final millions = value ~/ 1000000;
    final thousands = (value % 1000000) ~/ 1000;
    final rest = value % 1000;
    final parts = <String>[];
    if (millions > 0) parts.add(_scale(millions, 'مليون', 'مليونان', 'ملايين', 'مليون'));
    if (thousands > 0) {
      parts.add(_scale(thousands, 'ألف', 'ألفان', 'آلاف', 'ألف'));
    }
    if (rest > 0) parts.add(_underThousand(rest));
    return parts.join(' و');
  }

  static String _riyalPhrase(int riyals) {
    if (riyals == 0) return 'صفر ريال سعودي';
    if (riyals == 1) return 'ريال سعودي واحد';
    if (riyals == 2) return 'ريالان سعوديان';
    return '${integerToWords(riyals)} ريال سعودي';
  }

  static String _halalaPhrase(int halalas) {
    if (halalas == 1) return 'هللة واحدة';
    if (halalas == 2) return 'هللتان';
    if (halalas >= 3 && halalas <= 10) {
      return '${integerToWords(halalas)} هللات';
    }
    return '${integerToWords(halalas)} هللة';
  }

  static String _scale(
    int count,
    String one,
    String two,
    String few,
    String many,
  ) {
    if (count == 1) return one;
    if (count == 2) return two;
    if (count >= 3 && count <= 10) return '${_underThousand(count)} $few';
    return '${integerToWords(count)} $many';
  }

  static String _underThousand(int value) {
    final hundreds = value ~/ 100;
    final rest = value % 100;
    final parts = <String>[];
    if (hundreds > 0) parts.add(_hundreds[hundreds]);
    if (rest > 0) parts.add(_underHundred(rest));
    return parts.join(' و');
  }

  static String _underHundred(int value) {
    if (value < 10) return _ones[value];
    if (value < 20) return _teens[value - 10];
    final tens = value ~/ 10;
    final ones = value % 10;
    if (ones == 0) return _tens[tens];
    return '${_ones[ones]} و${_tens[tens]}';
  }
}

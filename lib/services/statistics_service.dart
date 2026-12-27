import '../database_helper.dart';
import '../utils/money.dart';
import '../utils/phone_input.dart';

const _monthNames = <String>[
  'يناير',
  'فبراير',
  'مارس',
  'أبريل',
  'مايو',
  'يونيو',
  'يوليو',
  'أغسطس',
  'سبتمبر',
  'أكتوبر',
  'نوفمبر',
  'ديسمبر',
];

const _categoryOrder = <String>[
  'راتب عامل',
  'فواتير كهرباء وماء',
  'صيانة',
  'مصاريف تشغيلية أخرى',
];

/// Finance-page period expressed as a calendar year plus selected months.
class StatisticsPeriod {
  StatisticsPeriod({required this.year, required Set<int> months})
    : months = (months.isEmpty
          ? <int>{1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12}
          : Set<int>.from(months)) {
    if (year < 1) {
      throw ArgumentError.value(year, 'year', 'سنة الفترة غير صالحة.');
    }
    for (final month in this.months) {
      if (month < 1 || month > 12) {
        throw ArgumentError.value(month, 'months', 'شهر الفترة غير صالح.');
      }
    }
  }

  final int year;
  final Set<int> months;

  List<int> get sortedMonths {
    final values = months.toList()..sort();
    return values;
  }

  DateTime get startDate => DateTime(year, sortedMonths.first, 1);

  DateTime get endDate {
    final lastMonth = sortedMonths.last;
    return DateTime(year, lastMonth + 1, 0);
  }

  /// Occupancy denominator: days that belong to the selected months only.
  int get periodDays {
    var days = 0;
    for (final month in months) {
      days += DateTime(year, month + 1, 0).day;
    }
    return days;
  }

  String get rangeStartLabel => _iso(startDate);

  String get rangeEndLabel => _iso(endDate);

  String get rangeLabel => '$rangeStartLabel — $rangeEndLabel';

  String get monthsLabel {
    if (months.length == 12) return 'السنة كاملة $year';
    final names = [for (final month in sortedMonths) _monthNames[month - 1]];
    if (names.length == 1) return '${names.first} $year';
    return '${names.join('، ')} $year';
  }

  /// Pill copy when the selected months match a named span.
  String? get presetLabel {
    final sorted = sortedMonths;
    if (sorted.length == 12) return 'سنة';
    if (!_isConsecutive(sorted)) return null;
    switch (sorted.length) {
      case 1:
        return 'شهر';
      case 3:
        return '3 أشهر';
      case 6:
        return '6 أشهر';
      default:
        return null;
    }
  }

  bool containsDate(DateTime date) {
    return date.year == year && months.contains(date.month);
  }

  bool containsRaw(Object? raw) {
    final parsed = DateTime.tryParse(raw?.toString() ?? '');
    if (parsed == null) return false;
    return containsDate(parsed);
  }

  static bool _isConsecutive(List<int> sorted) {
    for (var i = 1; i < sorted.length; i++) {
      if (sorted[i] != sorted[i - 1] + 1) return false;
    }
    return sorted.isNotEmpty;
  }

  static String _iso(DateTime date) {
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '${date.year}-$month-$day';
  }
}

class StatisticsMonthBucket {
  const StatisticsMonthBucket({
    required this.key,
    required this.label,
    required this.received,
  });

  final String key;
  final String label;
  final double received;
}

class StatisticsTopRenter {
  const StatisticsTopRenter({
    required this.name,
    required this.bookingCount,
    required this.nights,
    required this.totalRent,
    required this.share,
  });

  final String name;
  final int bookingCount;
  final int nights;
  final double totalRent;

  /// Share of active bookings as a 0–1 fraction. `0.25` renders as `25%`.
  final double share;
}

class StatisticsExpenseShare {
  const StatisticsExpenseShare({
    required this.category,
    required this.amount,
    required this.share,
  });

  final String category;
  final double amount;

  /// Category share of period expenses as a 0–1 fraction.
  final double share;
}

/// Period statistics computed from stored rows. Rent and deposits stay separate.
class StatisticsReportData {
  const StatisticsReportData({
    required this.period,
    required this.generatedOn,
    required this.activeBookings,
    required this.occupiedNights,
    required this.occupancyPercent,
    required this.averageBookingValue,
    required this.monthlyReceived,
    required this.cancelledCount,
    required this.cancellationRate,
    required this.lostValue,
    required this.topRenters,
    required this.expenseCategories,
    required this.expensesTotal,
    required this.depositsCollected,
    required this.depositsDeducted,
    required this.depositsRefunded,
    required this.depositsHeld,
    required this.insights,
    this.resthouseName = 'استراحة نوره',
  });

  final StatisticsPeriod period;
  final String generatedOn;
  final String resthouseName;
  final int activeBookings;
  final int occupiedNights;

  /// Occupancy as a 0–100 percent: clipped nights / period days × 100, capped at 100.
  final double occupancyPercent;
  final double averageBookingValue;
  final List<StatisticsMonthBucket> monthlyReceived;
  final int cancelledCount;

  /// Cancellation rate as a 0–1 fraction. `0.077` renders as `7.7%`.
  final double cancellationRate;
  final double lostValue;
  final List<StatisticsTopRenter> topRenters;
  final List<StatisticsExpenseShare> expenseCategories;
  final double expensesTotal;
  final double depositsCollected;
  final double depositsDeducted;
  final double depositsRefunded;
  final double depositsHeld;
  final List<String> insights;

  factory StatisticsReportData.fromPeriod({
    required Iterable<Map<String, dynamic>> bookings,
    required Iterable<Map<String, dynamic>> expenses,
    required Iterable<Map<String, dynamic>> payments,
    required Iterable<Map<String, dynamic>> refunds,
    required Iterable<Map<String, dynamic>> depositEvents,
    required Iterable<Map<String, dynamic>> renters,
    required int year,
    required Set<int> months,
    String? generatedOn,
    String resthouseName = 'استراحة نوره',
  }) {
    final period = StatisticsPeriod(year: year, months: months);
    final bookingRows = bookings.toList();
    final expenseRows = expenses.toList();
    final paymentRows = payments.toList();
    final refundRows = refunds.toList();
    final depositRows = depositEvents.toList();
    final renterRows = renters.toList();

    final overlappingActive = <Map<String, dynamic>>[];
    final overlappingCancelled = <Map<String, dynamic>>[];
    var occupiedNights = 0;

    for (final booking in bookingRows) {
      final clipped = clippedNights(booking, period);
      if (clipped <= 0) continue;
      if (booking['status'] == DatabaseHelper.statusCancelled) {
        overlappingCancelled.add(booking);
      } else {
        overlappingActive.add(booking);
        occupiedNights += clipped;
      }
    }

    final occupancy = period.periodDays == 0
        ? 0.0
        : (occupiedNights / period.periodDays) * 100;
    final occupancyPercent = occupancy > 100 ? 100.0 : occupancy;

    var rentMinor = 0;
    for (final booking in overlappingActive) {
      rentMinor += Money.toMinor((booking['total_price'] as num?) ?? 0);
    }
    final averageBookingValue = overlappingActive.isEmpty
        ? 0.0
        : Money.fromMinor(
            (rentMinor / overlappingActive.length).round(),
          );

    final monthlyReceived = _monthlyReceived(
      payments: paymentRows,
      refunds: refundRows,
      period: period,
    );

    final cancelledCount = overlappingCancelled.length;
    final cancellationDenom = overlappingActive.length + cancelledCount;
    final cancellationRate = cancellationDenom == 0
        ? 0.0
        : cancelledCount / cancellationDenom;
    var lostMinor = 0;
    for (final booking in overlappingCancelled) {
      lostMinor += Money.toMinor((booking['total_price'] as num?) ?? 0);
    }

    final topRenters = _topRenters(
      bookings: overlappingActive,
      renters: renterRows,
      period: period,
    );

    final expenseCategories = _expenseShares(expenseRows, period);
    var expensesMinor = 0;
    for (final row in expenseCategories) {
      expensesMinor += Money.toMinor(row.amount);
    }

    final deposits = _depositTotals(depositRows, bookingRows, period);

    final insights = _insights(
      occupancyPercent: occupancyPercent,
      occupiedNights: occupiedNights,
      periodDays: period.periodDays,
      averageBookingValue: averageBookingValue,
      activeBookings: overlappingActive.length,
      cancelledCount: cancelledCount,
      cancellationRate: cancellationRate,
      lostValue: Money.fromMinor(lostMinor),
      topRenters: topRenters,
      expenseCategories: expenseCategories,
      depositsHeld: deposits.held,
    );

    return StatisticsReportData(
      period: period,
      generatedOn: generatedOn ?? _todayLabel(),
      resthouseName: resthouseName,
      activeBookings: overlappingActive.length,
      occupiedNights: occupiedNights,
      occupancyPercent: occupancyPercent,
      averageBookingValue: averageBookingValue,
      monthlyReceived: monthlyReceived,
      cancelledCount: cancelledCount,
      cancellationRate: cancellationRate,
      lostValue: Money.fromMinor(lostMinor),
      topRenters: topRenters,
      expenseCategories: expenseCategories,
      expensesTotal: Money.fromMinor(expensesMinor),
      depositsCollected: deposits.collected,
      depositsDeducted: deposits.deducted,
      depositsRefunded: deposits.refunded,
      depositsHeld: deposits.held,
      insights: insights,
    );
  }

  /// Loads live tables, then computes the same snapshot as [fromPeriod].
  static Future<StatisticsReportData> fromDatabase({
    required int year,
    required Set<int> months,
    String? generatedOn,
  }) async {
    final helper = DatabaseHelper.instance;
    return StatisticsReportData.fromPeriod(
      bookings: await helper.queryAllBookings(),
      expenses: await helper.queryAllExpenses(),
      payments: await helper.queryAllPayments(),
      refunds: await helper.queryAllRefunds(),
      depositEvents: await helper.queryAllDepositEvents(),
      renters: await helper.queryAllRenters(),
      year: year,
      months: months,
      generatedOn: generatedOn,
    );
  }
}

/// Occupied nights of [booking] clipped to [period]. Cancelled stays still
/// report clipped nights so callers can decide whether to count them.
int clippedNights(Map<String, dynamic> booking, StatisticsPeriod period) {
  final start = DateTime.tryParse(booking['start_date']?.toString() ?? '');
  final end = DateTime.tryParse(booking['end_date']?.toString() ?? '');
  if (start == null || end == null) return 0;
  final startDay = DateTime(start.year, start.month, start.day);
  final endDay = DateTime(end.year, end.month, end.day);
  var nights = endDay.difference(startDay).inDays;
  if (nights < 1) {
    return period.containsDate(startDay) ? 1 : 0;
  }
  var count = 0;
  for (var i = 0; i < nights; i++) {
    final night = DateTime(startDay.year, startDay.month, startDay.day + i);
    if (period.containsDate(night)) count++;
  }
  return count;
}

List<StatisticsMonthBucket> _monthlyReceived({
  required List<Map<String, dynamic>> payments,
  required List<Map<String, dynamic>> refunds,
  required StatisticsPeriod period,
}) {
  final totals = <String, int>{};
  for (final month in period.sortedMonths) {
    final key = '${period.year}-${month.toString().padLeft(2, '0')}';
    totals[key] = 0;
  }
  for (final payment in payments) {
    if ((payment['status'] ?? 'confirmed') != 'confirmed') continue;
    final parsed = DateTime.tryParse(payment['paid_at']?.toString() ?? '');
    if (parsed == null || !period.containsDate(parsed)) continue;
    final key =
        '${parsed.year}-${parsed.month.toString().padLeft(2, '0')}';
    totals[key] =
        (totals[key] ?? 0) + Money.toMinor((payment['amount'] as num?) ?? 0);
  }
  for (final refund in refunds) {
    final parsed = DateTime.tryParse(refund['refunded_at']?.toString() ?? '');
    if (parsed == null || !period.containsDate(parsed)) continue;
    final key =
        '${parsed.year}-${parsed.month.toString().padLeft(2, '0')}';
    totals[key] =
        (totals[key] ?? 0) - Money.toMinor((refund['amount'] as num?) ?? 0);
  }

  var keys = totals.keys.toList()..sort();
  if (keys.length > 12) {
    keys = keys.sublist(keys.length - 12);
  }
  return [
    for (final key in keys)
      StatisticsMonthBucket(
        key: key,
        label: _monthLabel(key),
        received: Money.fromMinor(totals[key] ?? 0),
      ),
  ];
}

List<StatisticsTopRenter> _topRenters({
  required List<Map<String, dynamic>> bookings,
  required List<Map<String, dynamic>> renters,
  required StatisticsPeriod period,
}) {
  final grouped = <String, _RenterAgg>{};
  for (final booking in bookings) {
    final phone = PhoneInput.comparisonKey(booking['phone']);
    final agg = grouped.putIfAbsent(
      phone,
      () => _RenterAgg(name: _renterName(renters, booking['phone'])),
    );
    agg.bookingCount += 1;
    agg.nights += clippedNights(booking, period);
    agg.rentMinor += Money.toMinor((booking['total_price'] as num?) ?? 0);
  }
  final ranked = grouped.values.toList()
    ..sort((a, b) {
      final byCount = b.bookingCount.compareTo(a.bookingCount);
      if (byCount != 0) return byCount;
      return b.rentMinor.compareTo(a.rentMinor);
    });
  final top = ranked.take(5).toList();
  final activeCount = bookings.length;
  return [
    for (final agg in top)
      StatisticsTopRenter(
        name: agg.name,
        bookingCount: agg.bookingCount,
        nights: agg.nights,
        totalRent: Money.fromMinor(agg.rentMinor),
        share: activeCount == 0 ? 0 : agg.bookingCount / activeCount,
      ),
  ];
}

List<StatisticsExpenseShare> _expenseShares(
  List<Map<String, dynamic>> expenses,
  StatisticsPeriod period,
) {
  final totals = <String, int>{};
  for (final expense in expenses) {
    if (!period.containsRaw(expense['date'])) continue;
    final category = expense['category']?.toString().trim().isNotEmpty == true
        ? expense['category'].toString()
        : 'مصاريف تشغيلية أخرى';
    totals[category] =
        (totals[category] ?? 0) +
        Money.toMinor((expense['amount'] as num?) ?? 0);
  }
  var sum = 0;
  for (final value in totals.values) {
    sum += value;
  }
  final ordered = <String>[
    for (final category in _categoryOrder)
      if (totals.containsKey(category)) category,
    for (final category in totals.keys)
      if (!_categoryOrder.contains(category)) category,
  ];
  return [
    for (final category in ordered)
      StatisticsExpenseShare(
        category: category,
        amount: Money.fromMinor(totals[category]!),
        share: sum == 0 ? 0 : totals[category]! / sum,
      ),
  ];
}

({double collected, double deducted, double refunded, double held})
_depositTotals(
  List<Map<String, dynamic>> depositEvents,
  List<Map<String, dynamic>> bookings,
  StatisticsPeriod period,
) {
  final live = depositEvents
      .where((event) => (event['voided'] ?? 0) != 1)
      .toList();
  var collected = 0;
  var deducted = 0;
  var refunded = 0;
  if (live.isEmpty && depositEvents.isEmpty) {
    for (final booking in bookings) {
      if (booking['status'] == DatabaseHelper.statusCancelled) continue;
      if (!period.containsRaw(booking['start_date'])) continue;
      if (booking['deposit_status'] == DatabaseHelper.depositPending &&
          ((booking['security_deposit'] as num?)?.toDouble() ?? 0) > 0) {
        collected += Money.toMinor(booking['security_deposit'] as num);
      }
    }
  } else {
    for (final event in live) {
      if (!period.containsRaw(event['event_date'])) continue;
      final minor = Money.toMinor((event['amount'] as num?) ?? 0);
      if (event['type'] == DatabaseHelper.depositCollected) {
        collected += minor;
      } else if (event['type'] == DatabaseHelper.depositEventDeducted) {
        deducted += minor;
      } else if (event['type'] == DatabaseHelper.depositEventRefunded) {
        refunded += minor;
      }
    }
  }

  var held = 0;
  if (live.isEmpty && depositEvents.isEmpty) {
    for (final booking in bookings) {
      if (booking['status'] == DatabaseHelper.statusCancelled) continue;
      if (booking['deposit_status'] == DatabaseHelper.depositPending &&
          ((booking['security_deposit'] as num?)?.toDouble() ?? 0) > 0) {
        held += Money.toMinor(booking['security_deposit'] as num);
      }
    }
  } else {
    final collectedByBooking = <int, int>{};
    final settledByBooking = <int, int>{};
    for (final event in live) {
      final bookingId = event['booking_id'];
      if (bookingId is! int) continue;
      final minor = Money.toMinor((event['amount'] as num?) ?? 0);
      if (event['type'] == DatabaseHelper.depositCollected) {
        collectedByBooking[bookingId] =
            (collectedByBooking[bookingId] ?? 0) + minor;
      } else if (event['type'] == DatabaseHelper.depositEventDeducted ||
          event['type'] == DatabaseHelper.depositEventRefunded) {
        settledByBooking[bookingId] =
            (settledByBooking[bookingId] ?? 0) + minor;
      }
    }
    for (final bookingId in {
      ...collectedByBooking.keys,
      ...settledByBooking.keys,
    }) {
      final remaining =
          (collectedByBooking[bookingId] ?? 0) -
          (settledByBooking[bookingId] ?? 0);
      if (remaining > 0) held += remaining;
    }
  }

  return (
    collected: Money.fromMinor(collected),
    deducted: Money.fromMinor(deducted),
    refunded: Money.fromMinor(refunded),
    held: Money.fromMinor(held),
  );
}

List<String> _insights({
  required double occupancyPercent,
  required int occupiedNights,
  required int periodDays,
  required double averageBookingValue,
  required int activeBookings,
  required int cancelledCount,
  required double cancellationRate,
  required double lostValue,
  required List<StatisticsTopRenter> topRenters,
  required List<StatisticsExpenseShare> expenseCategories,
  required double depositsHeld,
}) {
  final bullets = <String>[
    'بلغت نسبة الإشغال ${_pct(occupancyPercent)} بعد احتساب $occupiedNights ليلة مشغولة من أصل $periodDays يوماً في الفترة.',
    if (activeBookings > 0)
      'متوسط قيمة الحجز، إيجاراً فقط، هو ${Money.format(averageBookingValue, withCurrency: true)} عبر $activeBookings حجوزات نشطة.'
    else
      'لا توجد حجوزات نشطة في هذه الفترة، لذلك متوسط قيمة الحجز صفر.',
  ];
  if (cancelledCount > 0) {
    bullets.add(
      'سُجّل $cancelledCount إلغاء بنسبة ${_pct(cancellationRate * 100)}، وقيمة الإيجار الفائتة ${Money.format(lostValue, withCurrency: true)}.',
    );
  } else {
    bullets.add('لم يُسجَّل أي إلغاء بين الحجوزات التي تداخلت مع هذه الفترة.');
  }
  if (topRenters.isNotEmpty) {
    final top = topRenters.first;
    bullets.add(
      'أكثر المستأجرين حجزاً هو ${top.name} بعدد ${top.bookingCount} حجوزات و${top.nights} ليالٍ.',
    );
  }
  if (expenseCategories.isNotEmpty) {
    final top = expenseCategories.reduce(
      (a, b) => a.amount >= b.amount ? a : b,
    );
    bullets.add(
      'أعلى تصنيف مصروف هو ${top.category} بنسبة ${_pct(top.share * 100)} من إجمالي المصروفات.',
    );
  } else if (depositsHeld > 0) {
    bullets.add(
      'التأمينات المحتجزة حالياً ${Money.format(depositsHeld, withCurrency: true)} وهي أمانة خارج الإيرادات.',
    );
  }
  if (bullets.length < 5 && depositsHeld > 0 && expenseCategories.isNotEmpty) {
    bullets.add(
      'التأمينات المحتجزة حالياً ${Money.format(depositsHeld, withCurrency: true)} وهي أمانة خارج الإيرادات.',
    );
  }
  if (bullets.length > 5) return bullets.sublist(0, 5);
  return bullets;
}

String _renterName(List<Map<String, dynamic>> renters, Object? phone) {
  for (final renter in renters) {
    if (renter['phone'] == phone) {
      return renter['full_name']?.toString() ?? 'مستأجر غير معروف';
    }
  }
  for (final renter in renters) {
    if (PhoneInput.sameNumber(renter['phone'], phone)) {
      return renter['full_name']?.toString() ?? 'مستأجر غير معروف';
    }
  }
  return 'مستأجر غير معروف';
}

String _monthLabel(String key) {
  if (key.length < 7) return key;
  final month = int.tryParse(key.substring(5, 7)) ?? 0;
  final year = key.substring(0, 4);
  if (month < 1 || month > 12) return key;
  return '${_monthNames[month - 1]} $year';
}

String _pct(double value) {
  final rounded = (value * 10).round() / 10;
  if (rounded == rounded.roundToDouble()) {
    return '${rounded.toStringAsFixed(0)}٪';
  }
  return '${rounded.toStringAsFixed(1)}٪';
}

String _todayLabel() {
  final now = DateTime.now();
  final month = now.month.toString().padLeft(2, '0');
  final day = now.day.toString().padLeft(2, '0');
  return '${now.year}-$month-$day';
}

class _RenterAgg {
  _RenterAgg({required this.name});

  final String name;
  int bookingCount = 0;
  int nights = 0;
  int rentMinor = 0;
}

// محرك مالي واحد للوحة والتقارير.
// قيمة الحجوزات: الحجوزات غير الملغاة.
// المقبوض الإجمالي: الدفعات المؤكدة فقط، بما فيها دفعات الحجوزات الملغاة.
// المسترد: الاستردادات حسب تاريخ الاسترداد. الإلغاء لا ينشئ استرداداً تلقائياً.
// صافي المقبوض = المقبوض الإجمالي - المسترد.
// المتبقي: لكل حجز غير ملغى، القيمة ناقص (الدفعات المؤكدة - الاستردادات) مع حد أدنى صفر.
// خصومات التأمين دخل حسب تاريخ الخصم، ولا تُحسب ضمن المقبوض أو المتبقي.
// التأمينات المحتجزة التزام قائم وليست إيراداً.
// الصافي بعد المصروفات = صافي المقبوض + خصومات التأمين - المصروفات.
// إجمالي النقد لديك = الصافي بعد المصروفات + تأمينات العملاء المحتجزة.
//
// الفترة:
// - قيمة الحجوزات والمتبقي تتبع تاريخ بداية الحجز.
// - المقبوض يتبع تاريخ الدفعة paid_at.
// - المسترد يتبع تاريخ الاسترداد refunded_at.
// - خصم التأمين يتبع تاريخ حركة الخصم.
// - المصروفات تتبع تاريخ المصروف.
// المتبقي لفترة معيّنة يخص حجوزات تلك الفترة، ويُطرح منه صافي مدفوعاتها بغض النظر عن تاريخ الدفعة أو الاسترداد.
import '../database_helper.dart';
import '../utils/money.dart';

class FinancialSummary {
  const FinancialSummary({
    required this.bookingsValue,
    required this.pendingBookingsValue,
    required this.receivedPayments,
    required this.grossReceived,
    required this.refundsTotal,
    required this.netReceived,
    required this.outstandingBalance,
    required this.pendingOutstanding,
    required this.outstandingAllPeriods,
    required this.pendingDeposits,
    required this.heldDeposits,
    required this.deductedDeposits,
    required this.expenses,
    required this.netCash,
    required this.totalCashOnHand,
    required this.activeBookings,
    required this.monthlyBookingsValue,
    required this.monthlyReceived,
    required this.monthlyRefunds,
    required this.monthlyNetReceived,
    required this.monthlyExpenses,
  });

  final double bookingsValue;
  final double pendingBookingsValue;
  final double receivedPayments;
  final double grossReceived;
  final double refundsTotal;
  final double netReceived;
  final double outstandingBalance;
  final double pendingOutstanding;
  final double outstandingAllPeriods;
  final double pendingDeposits;
  final double heldDeposits;
  final double deductedDeposits;
  final double expenses;
  final double netCash;
  final double totalCashOnHand;
  final int activeBookings;
  final Map<String, double> monthlyBookingsValue;
  final Map<String, double> monthlyReceived;
  final Map<String, double> monthlyRefunds;
  final Map<String, double> monthlyNetReceived;
  final Map<String, double> monthlyExpenses;

  /// توافق مع الاستدعاءات السابقة: كانت تعرض قيمة الحجوزات تحت اسم الإيراد.
  double get bookingRevenue => bookingsValue;
  int get confirmedBookings => activeBookings;
  Map<String, double> get monthlyRevenue => monthlyBookingsValue;
}

class FinancialSummaryService {
  const FinancialSummaryService._();

  static FinancialSummary calculate({
    required Iterable<Map<String, dynamic>> bookings,
    required Iterable<Map<String, dynamic>> expenses,
    required Iterable<Map<String, dynamic>> payments,
    Iterable<Map<String, dynamic>> refunds = const [],
    Iterable<Map<String, dynamic>> depositEvents = const [],
    int? year,
    Set<int>? months,
  }) {
    final bookingRows = bookings.toList();
    final paymentRows = payments.toList();
    final expenseRows = expenses.toList();
    final refundRows = refunds.toList();
    final depositRows = depositEvents.toList();

    final activeBookings = bookingRows
        .where((booking) => booking['status'] != DatabaseHelper.statusCancelled)
        .where((booking) => _inPeriod(booking['start_date'], year, months))
        .toList();
    final pendingBookings = activeBookings
        .where((booking) => booking['status'] == DatabaseHelper.statusPending)
        .toList();

    final confirmedPayments = paymentRows
        .where((payment) => (payment['status'] ?? 'confirmed') == 'confirmed')
        .toList();
    final receivedPayments = confirmedPayments
        .where((payment) => _inPeriod(payment['paid_at'], year, months))
        .toList();
    final periodRefunds = refundRows
        .where((refund) => _inPeriod(refund['refunded_at'], year, months))
        .toList();
    final periodExpenses = expenseRows
        .where((expense) => _inPeriod(expense['date'], year, months))
        .toList();

    final paidByBooking = <int, int>{};
    for (final payment in confirmedPayments) {
      final bookingId = payment['booking_id'];
      if (bookingId is! int) continue;
      paidByBooking[bookingId] =
          (paidByBooking[bookingId] ?? 0) +
          Money.toMinor((payment['amount'] as num?) ?? 0);
    }
    final refundedByBooking = <int, int>{};
    for (final refund in refundRows) {
      final bookingId = refund['booking_id'];
      if (bookingId is! int) continue;
      refundedByBooking[bookingId] =
          (refundedByBooking[bookingId] ?? 0) +
          Money.toMinor((refund['amount'] as num?) ?? 0);
    }

    int outstandingFor(Iterable<Map<String, dynamic>> rows) {
      var total = 0;
      for (final booking in rows) {
        final bookingId = booking['id'];
        final value = Money.toMinor((booking['total_price'] as num?) ?? 0);
        final paid = bookingId is int ? (paidByBooking[bookingId] ?? 0) : 0;
        final refunded = bookingId is int
            ? (refundedByBooking[bookingId] ?? 0)
            : 0;
        final remaining = value - (paid - refunded);
        if (remaining > 0) total += remaining;
      }
      return total;
    }

    final allActiveBookings = bookingRows
        .where((booking) => booking['status'] != DatabaseHelper.statusCancelled)
        .toList();

    final bookingsValue = Money.sumMinor(activeBookings, 'total_price');
    final pendingBookingsValue = Money.sumMinor(pendingBookings, 'total_price');
    final gross = Money.sumMinor(receivedPayments, 'amount');
    final refunded = Money.sumMinor(periodRefunds, 'amount');
    final netReceived = gross - refunded;
    final expenseTotal = Money.sumMinor(periodExpenses, 'amount');

    final liveDepositEvents = depositRows
        .where((event) => (event['voided'] ?? 0) != 1)
        .toList();
    late final int heldDeposits;
    late final int deductedDeposits;
    if (liveDepositEvents.isEmpty && depositRows.isEmpty) {
      heldDeposits = Money.sumMinor(
        activeBookings.where(
          (booking) =>
              booking['deposit_status'] == DatabaseHelper.depositPending &&
              ((booking['security_deposit'] as num?)?.toDouble() ?? 0) > 0,
        ),
        'security_deposit',
      );
      deductedDeposits = 0;
    } else {
      heldDeposits = _heldDepositsMinor(liveDepositEvents);
      deductedDeposits = Money.sumMinor(
        liveDepositEvents.where(
          (event) =>
              event['type'] == DatabaseHelper.depositEventDeducted &&
              _inPeriod(event['event_date'], year, months),
        ),
        'amount',
      );
    }
    final netCashMinor = netReceived + deductedDeposits - expenseTotal;

    final monthlyReceived = _monthlyTotals(
      confirmedPayments,
      'paid_at',
      'amount',
    );
    final monthlyRefunds = _monthlyTotals(refundRows, 'refunded_at', 'amount');
    final monthlyNetReceived = <String, double>{};
    for (final key in {...monthlyReceived.keys, ...monthlyRefunds.keys}) {
      monthlyNetReceived[key] =
          (monthlyReceived[key] ?? 0) - (monthlyRefunds[key] ?? 0);
    }

    return FinancialSummary(
      bookingsValue: Money.fromMinor(bookingsValue),
      pendingBookingsValue: Money.fromMinor(pendingBookingsValue),
      receivedPayments: Money.fromMinor(gross),
      grossReceived: Money.fromMinor(gross),
      refundsTotal: Money.fromMinor(refunded),
      netReceived: Money.fromMinor(netReceived),
      outstandingBalance: Money.fromMinor(outstandingFor(activeBookings)),
      pendingOutstanding: Money.fromMinor(outstandingFor(pendingBookings)),
      outstandingAllPeriods: Money.fromMinor(outstandingFor(allActiveBookings)),
      pendingDeposits: Money.fromMinor(heldDeposits),
      heldDeposits: Money.fromMinor(heldDeposits),
      deductedDeposits: Money.fromMinor(deductedDeposits),
      expenses: Money.fromMinor(expenseTotal),
      netCash: Money.fromMinor(netCashMinor),
      totalCashOnHand: Money.fromMinor(netCashMinor + heldDeposits),
      activeBookings: activeBookings.length,
      monthlyBookingsValue: _monthlyTotals(
        bookingRows.where(
          (booking) => booking['status'] != DatabaseHelper.statusCancelled,
        ),
        'start_date',
        'total_price',
      ),
      monthlyReceived: monthlyReceived,
      monthlyRefunds: monthlyRefunds,
      monthlyNetReceived: monthlyNetReceived,
      monthlyExpenses: _monthlyTotals(expenseRows, 'date', 'amount'),
    );
  }

  static int _heldDepositsMinor(List<Map<String, dynamic>> events) {
    final collected = <int, int>{};
    final settled = <int, int>{};
    for (final event in events) {
      final bookingId = event['booking_id'];
      if (bookingId is! int) continue;
      final minor = Money.toMinor((event['amount'] as num?) ?? 0);
      if (event['type'] == DatabaseHelper.depositCollected) {
        collected[bookingId] = (collected[bookingId] ?? 0) + minor;
      } else if (event['type'] == DatabaseHelper.depositEventDeducted ||
          event['type'] == DatabaseHelper.depositEventRefunded) {
        settled[bookingId] = (settled[bookingId] ?? 0) + minor;
      }
    }
    var held = 0;
    for (final bookingId in {...collected.keys, ...settled.keys}) {
      final remaining = (collected[bookingId] ?? 0) - (settled[bookingId] ?? 0);
      if (remaining > 0) held += remaining;
    }
    return held;
  }

  static bool _inPeriod(Object? rawDate, int? year, Set<int>? months) {
    if (year == null && (months == null || months.isEmpty)) return true;
    final parsed = DateTime.tryParse(rawDate?.toString() ?? '');
    if (parsed == null) return false;
    if (year != null && parsed.year != year) return false;
    if (months != null && months.isNotEmpty && !months.contains(parsed.month)) {
      return false;
    }
    return true;
  }

  static Map<String, double> _monthlyTotals(
    Iterable<Map<String, dynamic>> rows,
    String dateField,
    String amountField,
  ) {
    final totals = <String, int>{};
    for (final row in rows) {
      final date = row[dateField]?.toString() ?? '';
      if (date.length < 7) continue;
      final month = date.substring(0, 7);
      totals[month] =
          (totals[month] ?? 0) + Money.toMinor((row[amountField] as num?) ?? 0);
    }
    return totals.map((key, value) => MapEntry(key, Money.fromMinor(value)));
  }
}

import '../database_helper.dart';
import '../utils/money.dart';

enum OperationsTaskType {
  pendingDeposit,
  outstandingBalance,
  arrivalToday,
  departureToday,
}

class OperationsTask {
  const OperationsTask({
    required this.id,
    required this.type,
    required this.bookingId,
    required this.title,
    required this.amount,
  });

  final String id;
  final OperationsTaskType type;
  final int bookingId;
  final String title;
  final double amount;
}

class OperationsTaskService {
  const OperationsTaskService._();

  static List<OperationsTask> calculate({
    required Iterable<Map<String, dynamic>> bookings,
    required Iterable<Map<String, dynamic>> payments,
    Iterable<Map<String, dynamic>> refunds = const [],
    Iterable<Map<String, dynamic>> depositEvents = const [],
    DateTime? now,
  }) {
    final referenceDate = now ?? DateTime.now();
    final today = _dateKey(referenceDate);
    final paymentsByBooking = <int, int>{};
    for (final payment in payments) {
      final bookingId = payment['booking_id'];
      if (bookingId is! int ||
          (payment['status'] ?? 'confirmed') != 'confirmed') {
        continue;
      }
      paymentsByBooking[bookingId] =
          (paymentsByBooking[bookingId] ?? 0) +
          Money.toMinor((payment['amount'] as num?) ?? 0);
    }
    final refundsByBooking = <int, int>{};
    for (final refund in refunds) {
      final bookingId = refund['booking_id'];
      if (bookingId is! int) continue;
      refundsByBooking[bookingId] =
          (refundsByBooking[bookingId] ?? 0) +
          Money.toMinor((refund['amount'] as num?) ?? 0);
    }

    final tasks = <OperationsTask>[];
    for (final booking in bookings) {
      if (booking['status'] == DatabaseHelper.statusCancelled) continue;
      final bookingId = booking['id'];
      if (bookingId is! int) continue;
      final total = Money.toMinor((booking['total_price'] as num?) ?? 0);
      final paid =
          (paymentsByBooking[bookingId] ?? 0) -
          (refundsByBooking[bookingId] ?? 0);
      final remaining = total - paid;
      final endDate = booking['end_date']?.toString() ?? '';
      final startDate = booking['start_date']?.toString() ?? '';
      final deposit = _heldDeposit(
        booking,
        depositEvents,
      );

      if (remaining > 0) {
        tasks.add(
          OperationsTask(
            id: 'balance-$bookingId',
            type: OperationsTaskType.outstandingBalance,
            bookingId: bookingId,
            title: 'رصيد مستحق للحجز #$bookingId',
            amount: Money.fromMinor(remaining),
          ),
        );
      }
      if (booking['status'] == DatabaseHelper.statusConfirmed &&
          endDate.compareTo(today) < 0 &&
          deposit > 0) {
        tasks.add(
          OperationsTask(
            id: 'deposit-$bookingId',
            type: OperationsTaskType.pendingDeposit,
            bookingId: bookingId,
            title: 'تأمين بانتظار التسوية للحجز #$bookingId',
            amount: deposit,
          ),
        );
      }
      if (booking['status'] == DatabaseHelper.statusConfirmed &&
          startDate == today) {
        tasks.add(
          OperationsTask(
            id: 'arrival-$bookingId',
            type: OperationsTaskType.arrivalToday,
            bookingId: bookingId,
            title: 'حجز يبدأ اليوم #$bookingId',
            amount: 0,
          ),
        );
      }
      final isDemo = booking['is_demo'] == 1 || booking['is_demo'] == true;
      if (booking['status'] != DatabaseHelper.statusCancelled &&
          !isDemo &&
          endDate == today) {
        tasks.add(
          OperationsTask(
            id: 'departure-$bookingId',
            type: OperationsTaskType.departureToday,
            bookingId: bookingId,
            title: 'حجز ينتهي اليوم #$bookingId',
            amount: 0,
          ),
        );
      }
    }

    return tasks;
  }

  /// Days after checkout. Zero means checkout is today or still in the future.
  static int daysPastCheckout(Object? endDate, {DateTime? now}) {
    final parsed = DateTime.tryParse(endDate?.toString() ?? '');
    if (parsed == null) return 0;
    final today = now ?? DateTime.now();
    final checkout = DateTime(parsed.year, parsed.month, parsed.day);
    final current = DateTime(today.year, today.month, today.day);
    final days = current.difference(checkout).inDays;
    return days > 0 ? days : 0;
  }

  static bool isCheckoutOverdue(Object? endDate, {DateTime? now}) =>
      daysPastCheckout(endDate, now: now) >= 1;

  static String overdueChipLabel(int days) {
    if (days <= 1) return days == 1 ? 'متأخر يوم' : 'متأخر';
    if (days == 2) return 'متأخر يومين';
    if (days <= 10) return 'متأخر $days أيام';
    return 'متأخر $days يوماً';
  }

  /// Remaining balances whose checkout date has already passed.
  static double overdueOutstandingAmount({
    required Iterable<Map<String, dynamic>> bookings,
    required Iterable<Map<String, dynamic>> payments,
    Iterable<Map<String, dynamic>> refunds = const [],
    DateTime? now,
  }) {
    final paymentsByBooking = <int, int>{};
    for (final payment in payments) {
      final bookingId = payment['booking_id'];
      if (bookingId is! int ||
          (payment['status'] ?? 'confirmed') != 'confirmed') {
        continue;
      }
      paymentsByBooking[bookingId] =
          (paymentsByBooking[bookingId] ?? 0) +
          Money.toMinor((payment['amount'] as num?) ?? 0);
    }
    final refundsByBooking = <int, int>{};
    for (final refund in refunds) {
      final bookingId = refund['booking_id'];
      if (bookingId is! int) continue;
      refundsByBooking[bookingId] =
          (refundsByBooking[bookingId] ?? 0) +
          Money.toMinor((refund['amount'] as num?) ?? 0);
    }

    var overdue = 0;
    for (final booking in bookings) {
      if (booking['status'] == DatabaseHelper.statusCancelled) continue;
      final bookingId = booking['id'];
      if (bookingId is! int) continue;
      if (!isCheckoutOverdue(booking['end_date'], now: now)) continue;
      final total = Money.toMinor((booking['total_price'] as num?) ?? 0);
      final paid =
          (paymentsByBooking[bookingId] ?? 0) -
          (refundsByBooking[bookingId] ?? 0);
      final remaining = total - paid;
      if (remaining > 0) overdue += remaining;
    }
    return Money.fromMinor(overdue);
  }

  static String _dateKey(DateTime date) {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  static double _heldDeposit(
    Map<String, dynamic> booking,
    Iterable<Map<String, dynamic>> depositEvents,
  ) {
    final bookingId = booking['id'];
    final events = depositEvents
        .where(
          (event) =>
              event['booking_id'] == bookingId && (event['voided'] ?? 0) != 1,
        )
        .toList();
    if (events.isEmpty) {
      if (booking['deposit_status'] != DatabaseHelper.depositPending) {
        return 0;
      }
      return (booking['security_deposit'] as num?)?.toDouble() ?? 0;
    }
    var collected = 0;
    var settled = 0;
    for (final event in events) {
      final minor = Money.toMinor((event['amount'] as num?) ?? 0);
      if (event['type'] == DatabaseHelper.depositCollected) {
        collected += minor;
      } else {
        settled += minor;
      }
    }
    final held = collected - settled;
    return Money.fromMinor(held > 0 ? held : 0);
  }
}

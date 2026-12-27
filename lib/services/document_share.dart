import 'dart:io';

import 'package:hijri/hijri_calendar.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../database_helper.dart';
import '../utils/money.dart';
import '../utils/phone_input.dart';
import 'document_service.dart';
import 'statistics_service.dart';

/// Loads booking data, writes a temp PDF, and opens the platform share sheet.
class DocumentShare {
  const DocumentShare._();

  static Future<void> shareBookingConfirmation({required int bookingId}) async {
    final data = await loadBookingConfirmation(bookingId);
    final bytes = await DocumentService.buildBookingConfirmation(data);
    await sharePdfBytes(
      bytes,
      filename: 'booking-confirmation-$bookingId.pdf',
      subject: 'تأكيد الحجز',
    );
  }

  static Future<void> sharePaymentReceipt({
    required int bookingId,
    required int paymentId,
  }) async {
    final data = await loadPaymentReceipt(
      bookingId: bookingId,
      paymentId: paymentId,
    );
    final bytes = await DocumentService.buildPaymentReceipt(data);
    await sharePdfBytes(
      bytes,
      filename: 'payment-receipt-$paymentId.pdf',
      subject: 'إيصال دفعة',
    );
  }

  static Future<void> shareFinancialReport({
    required FinancialReportData data,
    required String filename,
  }) async {
    final bytes = await buildFinancialReportPdf(data);
    await sharePdfBytes(
      bytes,
      filename: filename,
      subject: 'التقرير المالي',
    );
  }

  static Future<void> shareStatisticsReport({
    required StatisticsReportData data,
    required String filename,
  }) async {
    final bytes = await buildStatisticsReportPdf(data);
    await sharePdfBytes(
      bytes,
      filename: filename,
      subject: 'تقرير الإحصائيات',
    );
  }

  static Future<void> sharePdfBytes(
    List<int> bytes, {
    required String filename,
    String? subject,
  }) async {
    final directory = await getTemporaryDirectory();
    final file = File('${directory.path}/$filename');
    await file.writeAsBytes(bytes, flush: true);
    // Owner request: share_plus Share.shareXFiles.
    // ignore: deprecated_member_use
    await Share.shareXFiles(
      [XFile(file.path, mimeType: 'application/pdf')],
      subject: subject,
    );
  }

  static Future<BookingConfirmationData> loadBookingConfirmation(
    int bookingId,
  ) async {
    final helper = DatabaseHelper.instance;
    final bookings = await helper.queryAllBookings();
    final booking = bookings.cast<Map<String, dynamic>?>().firstWhere(
      (row) => row?['id'] == bookingId,
      orElse: () => null,
    );
    if (booking == null) {
      throw StateError('الحجز غير موجود.');
    }
    final renters = await helper.queryAllRenters();
    final renter = _renterFor(renters, booking['phone']);
    final payments = await helper.queryPaymentSummary(bookingId);
    final deposit = await helper.queryDepositSummary(bookingId);
    final start = DateTime.parse(booking['start_date'].toString());
    final end = DateTime.parse(booking['end_date'].toString());
    return BookingConfirmationData(
      renterName: renter['full_name']?.toString() ?? 'مستأجر غير معروف',
      renterPhone: PhoneInput.display(booking['phone']),
      checkInGregorian: booking['start_date'].toString(),
      checkInHijri: _hijriLabel(start),
      checkOutGregorian: booking['end_date'].toString(),
      checkOutHijri: _hijriLabel(end),
      nights: _nights(start, end),
      total: payments['total'] ?? 0,
      paid: payments['paid'] ?? 0,
      remaining: payments['remaining'] ?? 0,
      depositHeld: deposit['held'] ?? 0,
      depositStatus: _depositStatusLabel(
        held: deposit['held'] ?? 0,
        refunded: deposit['refunded'] ?? 0,
        deducted: deposit['deducted'] ?? 0,
        securityDeposit: (booking['security_deposit'] as num?) ?? 0,
      ),
      bookingStatus: _bookingStatusLabel(booking['status']?.toString()),
      bookingReference: bookingId.toString(),
      createdOn: await _bookingCreatedOn(bookingId),
    );
  }

  static Future<PaymentReceiptData> loadPaymentReceipt({
    required int bookingId,
    required int paymentId,
  }) async {
    final helper = DatabaseHelper.instance;
    final bookings = await helper.queryAllBookings();
    final booking = bookings.cast<Map<String, dynamic>?>().firstWhere(
      (row) => row?['id'] == bookingId,
      orElse: () => null,
    );
    if (booking == null) {
      throw StateError('الحجز غير موجود.');
    }
    final payments = await helper.queryPaymentsForBooking(
      bookingId,
      includeVoided: true,
    );
    final payment = payments.cast<Map<String, dynamic>?>().firstWhere(
      (row) => row?['id'] == paymentId,
      orElse: () => null,
    );
    if (payment == null) {
      throw StateError('الدفعة غير موجودة.');
    }
    final refunds = await helper.queryRefundsForBooking(bookingId);
    final renters = await helper.queryAllRenters();
    final renter = _renterFor(renters, booking['phone']);
    final rentTotal = (booking['total_price'] as num?) ?? 0;
    final remaining = remainingAfterPayment(
      total: rentTotal,
      payments: payments,
      refunds: refunds,
      payment: payment,
    );
    final method = payment['method']?.toString().trim();
    final paidToDate = Money.fromMinor(
      Money.toMinor(rentTotal) - Money.toMinor(remaining),
    );
    return PaymentReceiptData(
      amount: (payment['amount'] as num?) ?? 0,
      date: payment['paid_at']?.toString() ?? '',
      renterName: renter['full_name']?.toString() ?? 'مستأجر غير معروف',
      checkInGregorian: booking['start_date'].toString(),
      checkOutGregorian: booking['end_date'].toString(),
      remainingAfter: remaining,
      bookingReference: bookingId.toString(),
      paymentReference: paymentId.toString(),
      paymentMethod: (method == null || method.isEmpty) ? null : method,
      renterPhone: PhoneInput.display(booking['phone']),
      rentTotal: rentTotal,
      paidToDate: paidToDate < 0 ? 0 : paidToDate,
    );
  }

  static double remainingAfterPayment({
    required num total,
    required List<Map<String, dynamic>> payments,
    required List<Map<String, dynamic>> refunds,
    required Map<String, dynamic> payment,
  }) {
    final paidAt = payment['paid_at']?.toString() ?? '';
    final paymentId = payment['id'];
    var paidMinor = 0;
    for (final row in payments) {
      if ((row['status'] ?? 'confirmed') != 'confirmed') continue;
      final rowDate = row['paid_at']?.toString() ?? '';
      final rowId = row['id'];
      final before = rowDate.compareTo(paidAt) < 0;
      final sameDayEarlier =
          rowDate == paidAt &&
          rowId is int &&
          paymentId is int &&
          rowId <= paymentId;
      if (before || sameDayEarlier) {
        paidMinor += Money.toMinor((row['amount'] as num?) ?? 0);
      }
    }
    var refundedMinor = 0;
    for (final refund in refunds) {
      final refundDate = refund['refunded_at']?.toString() ?? '';
      if (refundDate.compareTo(paidAt) <= 0) {
        refundedMinor += Money.toMinor((refund['amount'] as num?) ?? 0);
      }
    }
    final remaining = Money.toMinor(total) - (paidMinor - refundedMinor);
    return Money.fromMinor(remaining > 0 ? remaining : 0);
  }

  /// Booking rows have no created_at column. The creation timestamp lives on
  /// the matching audit event when that event still exists.
  static Future<String?> _bookingCreatedOn(int bookingId) async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.query(
      DatabaseHelper.tableAuditEvents,
      columns: ['created_at'],
      where: 'entity_type = ? AND entity_id = ? AND action = ?',
      whereArgs: ['booking', bookingId.toString(), 'created'],
      orderBy: 'created_at ASC, id ASC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final raw = rows.first['created_at']?.toString() ?? '';
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) {
      return raw.trim().isEmpty ? null : raw;
    }
    final local = parsed.toLocal();
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    return '${local.year}-$month-$day';
  }

  static Map<String, dynamic> _renterFor(
    List<Map<String, dynamic>> renters,
    Object? phone,
  ) {
    for (final renter in renters) {
      if (renter['phone'] == phone) return renter;
    }
    for (final renter in renters) {
      if (PhoneInput.sameNumber(renter['phone'], phone)) return renter;
    }
    return {'full_name': 'مستأجر غير معروف'};
  }

  static String _hijriLabel(DateTime date) {
    final hijri = HijriCalendar.fromDate(date);
    return '${_arabicDigits(hijri.hDay)} ${_hijriMonthName(hijri.hMonth)} ${_arabicDigits(hijri.hYear)}';
  }

  static String _arabicDigits(int number) {
    const digits = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
    return number.toString().split('').map((char) {
      final value = int.tryParse(char);
      return value != null ? digits[value] : char;
    }).join();
  }

  static String _hijriMonthName(int month) {
    const months = [
      'محرم',
      'صفر',
      'ربيع الأول',
      'ربيع الآخر',
      'جمادى الأولى',
      'جمادى الآخرة',
      'رجب',
      'شعبان',
      'رمضان',
      'شوال',
      'ذو القعدة',
      'ذو الحجة',
    ];
    if (month >= 1 && month <= 12) return months[month - 1];
    return '';
  }

  static int _nights(DateTime start, DateTime end) {
    final days = DateTime(end.year, end.month, end.day)
        .difference(DateTime(start.year, start.month, start.day))
        .inDays;
    return days < 1 ? 1 : days;
  }

  static String _bookingStatusLabel(String? status) {
    switch (status) {
      case DatabaseHelper.statusPending:
        return 'قيد الانتظار';
      case DatabaseHelper.statusCancelled:
        return 'ملغي';
      default:
        return 'مؤكد';
    }
  }

  static String _depositStatusLabel({
    required num held,
    required num refunded,
    required num deducted,
    required num securityDeposit,
  }) {
    if (securityDeposit <= 0 && held <= 0) return 'لا يوجد تأمين';
    if (held > 0) return 'محتجز';
    if (deducted > 0 && refunded > 0) return 'خصم جزئي ورد الباقي';
    if (deducted > 0) return 'تم الخصم';
    if (refunded > 0) return 'تم الرد';
    return 'محتجز';
  }
}

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../database_helper.dart';
import '../utils/money.dart';
import '../utils/phone_input.dart';
import 'financial_summary_service.dart';

const resthouseDocumentName = 'استراحة نوره';
const financialReportEmptyNote = 'لا بيانات في هذه الفترة';

class BookingConfirmationData {
  const BookingConfirmationData({
    required this.renterName,
    required this.renterPhone,
    required this.checkInGregorian,
    required this.checkInHijri,
    required this.checkOutGregorian,
    required this.checkOutHijri,
    required this.nights,
    required this.total,
    required this.paid,
    required this.remaining,
    required this.depositHeld,
    required this.depositStatus,
    required this.bookingStatus,
    this.resthouseName = resthouseDocumentName,
  });

  final String resthouseName;
  final String renterName;
  final String renterPhone;
  final String checkInGregorian;
  final String checkInHijri;
  final String checkOutGregorian;
  final String checkOutHijri;
  final int nights;
  final num total;
  final num paid;
  final num remaining;
  final num depositHeld;
  final String depositStatus;
  final String bookingStatus;
}

class PaymentReceiptData {
  const PaymentReceiptData({
    required this.amount,
    required this.date,
    required this.renterName,
    required this.checkInGregorian,
    required this.checkOutGregorian,
    required this.remainingAfter,
    this.resthouseName = resthouseDocumentName,
  });

  final String resthouseName;
  final num amount;
  final String date;
  final String renterName;
  final String checkInGregorian;
  final String checkOutGregorian;
  final num remainingAfter;
}

class FinancialReportBookingRow {
  const FinancialReportBookingRow({
    required this.renterName,
    required this.checkIn,
    required this.checkOut,
    required this.total,
    required this.paid,
    required this.remaining,
    required this.status,
  });

  final String renterName;
  final String checkIn;
  final String checkOut;
  final num total;
  final num paid;
  final num remaining;
  final String status;
}

class FinancialReportCashRow {
  const FinancialReportCashRow({
    required this.date,
    required this.renterName,
    required this.amount,
    required this.type,
  });

  final String date;
  final String renterName;
  final num amount;
  final String type;
}

class FinancialReportExpenseRow {
  const FinancialReportExpenseRow({
    required this.category,
    required this.amount,
  });

  final String category;
  final num amount;
}

/// Period snapshot used by [buildFinancialReportPdf]. Figures come from
/// [FinancialSummaryService] plus list rows already stored by the app.
class FinancialReportData {
  const FinancialReportData({
    required this.periodLabel,
    required this.generatedOn,
    required this.bookingsValue,
    required this.totalReceived,
    required this.refunds,
    required this.netReceived,
    required this.expenses,
    required this.netCash,
    required this.depositsHeld,
    required this.bookings,
    required this.cashMovements,
    required this.expenseCategories,
    required this.depositsCollected,
    required this.depositsDeducted,
    required this.depositsRefunded,
    required this.depositsStillHeld,
    this.resthouseName = resthouseDocumentName,
  });

  final String resthouseName;
  final String periodLabel;
  final String generatedOn;
  final num bookingsValue;
  final num totalReceived;
  final num refunds;
  final num netReceived;
  final num expenses;
  final num netCash;
  final num depositsHeld;
  final List<FinancialReportBookingRow> bookings;
  final List<FinancialReportCashRow> cashMovements;
  final List<FinancialReportExpenseRow> expenseCategories;
  final num depositsCollected;
  final num depositsDeducted;
  final num depositsRefunded;
  final num depositsStillHeld;

  factory FinancialReportData.empty({
    required String periodLabel,
    required String generatedOn,
    String resthouseName = resthouseDocumentName,
  }) {
    return FinancialReportData(
      resthouseName: resthouseName,
      periodLabel: periodLabel,
      generatedOn: generatedOn,
      bookingsValue: 0,
      totalReceived: 0,
      refunds: 0,
      netReceived: 0,
      expenses: 0,
      netCash: 0,
      depositsHeld: 0,
      bookings: const [],
      cashMovements: const [],
      expenseCategories: const [],
      depositsCollected: 0,
      depositsDeducted: 0,
      depositsRefunded: 0,
      depositsStillHeld: 0,
    );
  }

  /// Builds a report for [year]/[months] from existing repository rows.
  /// Summary math stays in [FinancialSummaryService]; collected and refunded
  /// deposit totals are summed here because the summary does not expose them.
  factory FinancialReportData.fromPeriod({
    required Iterable<Map<String, dynamic>> bookings,
    required Iterable<Map<String, dynamic>> expenses,
    required Iterable<Map<String, dynamic>> payments,
    required Iterable<Map<String, dynamic>> refunds,
    required Iterable<Map<String, dynamic>> depositEvents,
    required Iterable<Map<String, dynamic>> renters,
    required int year,
    required Set<int> months,
    required String periodLabel,
    String? generatedOn,
    String resthouseName = resthouseDocumentName,
  }) {
    final bookingRows = bookings.toList();
    final expenseRows = expenses.toList();
    final paymentRows = payments.toList();
    final refundRows = refunds.toList();
    final depositRows = depositEvents.toList();
    final renterRows = renters.toList();

    final summary = FinancialSummaryService.calculate(
      bookings: bookingRows,
      expenses: expenseRows,
      payments: paymentRows,
      refunds: refundRows,
      depositEvents: depositRows,
      year: year,
      months: months,
    );

    final paidByBooking = <int, int>{};
    for (final payment in paymentRows) {
      if ((payment['status'] ?? 'confirmed') != 'confirmed') continue;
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

    final periodBookings = bookingRows.where((booking) {
      return booking['status'] != DatabaseHelper.statusCancelled &&
          _inPeriod(booking['start_date'], year, months);
    }).toList()
      ..sort((a, b) {
        final byDate = (a['start_date']?.toString() ?? '').compareTo(
          b['start_date']?.toString() ?? '',
        );
        if (byDate != 0) return byDate;
        return ((a['id'] as int?) ?? 0).compareTo((b['id'] as int?) ?? 0);
      });

    final bookingReportRows = [
      for (final booking in periodBookings)
        FinancialReportBookingRow(
          renterName: _renterName(renterRows, booking['phone']),
          checkIn: booking['start_date']?.toString() ?? '',
          checkOut: booking['end_date']?.toString() ?? '',
          total: (booking['total_price'] as num?) ?? 0,
          paid: _netPaid(
            bookingId: booking['id'],
            paidByBooking: paidByBooking,
            refundedByBooking: refundedByBooking,
          ),
          remaining: _remaining(
            total: (booking['total_price'] as num?) ?? 0,
            bookingId: booking['id'],
            paidByBooking: paidByBooking,
            refundedByBooking: refundedByBooking,
          ),
          status: _bookingStatusLabel(booking['status']?.toString()),
        ),
    ];

    final bookingsById = <int, Map<String, dynamic>>{
      for (final booking in bookingRows)
        if (booking['id'] is int) booking['id'] as int: booking,
    };

    final cashMovements = <FinancialReportCashRow>[
      for (final payment in paymentRows)
        if ((payment['status'] ?? 'confirmed') == 'confirmed' &&
            _inPeriod(payment['paid_at'], year, months))
          FinancialReportCashRow(
            date: payment['paid_at']?.toString() ?? '',
            renterName: _renterNameForBooking(
              renterRows,
              bookingsById,
              payment['booking_id'],
            ),
            amount: (payment['amount'] as num?) ?? 0,
            type: 'دفعة',
          ),
      for (final refund in refundRows)
        if (_inPeriod(refund['refunded_at'], year, months))
          FinancialReportCashRow(
            date: refund['refunded_at']?.toString() ?? '',
            renterName: _renterNameForBooking(
              renterRows,
              bookingsById,
              refund['booking_id'],
            ),
            amount: (refund['amount'] as num?) ?? 0,
            type: 'استرداد',
          ),
    ]..sort((a, b) {
        final byDate = a.date.compareTo(b.date);
        if (byDate != 0) return byDate;
        return a.type.compareTo(b.type);
      });

    final categoryTotals = <String, int>{};
    for (final expense in expenseRows) {
      if (!_inPeriod(expense['date'], year, months)) continue;
      final category =
          expense['category']?.toString().trim().isNotEmpty == true
          ? expense['category'].toString()
          : 'مصاريف تشغيلية أخرى';
      categoryTotals[category] =
          (categoryTotals[category] ?? 0) +
          Money.toMinor((expense['amount'] as num?) ?? 0);
    }
    const categoryOrder = [
      'راتب عامل',
      'فواتير كهرباء وماء',
      'صيانة',
      'مصاريف تشغيلية أخرى',
    ];
    final expenseCategories = [
      for (final category in categoryOrder)
        if (categoryTotals.containsKey(category))
          FinancialReportExpenseRow(
            category: category,
            amount: Money.fromMinor(categoryTotals[category]!),
          ),
      for (final entry in categoryTotals.entries)
        if (!categoryOrder.contains(entry.key))
          FinancialReportExpenseRow(
            category: entry.key,
            amount: Money.fromMinor(entry.value),
          ),
    ];

    final liveDepositEvents = depositRows
        .where((event) => (event['voided'] ?? 0) != 1)
        .toList();
    var collectedMinor = 0;
    var refundedDepositMinor = 0;
    if (liveDepositEvents.isEmpty && depositRows.isEmpty) {
      collectedMinor = Money.sumMinor(
        periodBookings.where(
          (booking) =>
              booking['deposit_status'] == DatabaseHelper.depositPending &&
              ((booking['security_deposit'] as num?)?.toDouble() ?? 0) > 0,
        ),
        'security_deposit',
      );
    } else {
      for (final event in liveDepositEvents) {
        if (!_inPeriod(event['event_date'], year, months)) continue;
        final minor = Money.toMinor((event['amount'] as num?) ?? 0);
        if (event['type'] == DatabaseHelper.depositCollected) {
          collectedMinor += minor;
        } else if (event['type'] == DatabaseHelper.depositEventRefunded) {
          refundedDepositMinor += minor;
        }
      }
    }

    return FinancialReportData(
      resthouseName: resthouseName,
      periodLabel: periodLabel,
      generatedOn: generatedOn ?? _todayLabel(),
      bookingsValue: summary.bookingsValue,
      totalReceived: summary.grossReceived,
      refunds: summary.refundsTotal,
      netReceived: summary.netReceived,
      expenses: summary.expenses,
      netCash: summary.netCash,
      depositsHeld: summary.heldDeposits,
      bookings: bookingReportRows,
      cashMovements: cashMovements,
      expenseCategories: expenseCategories,
      depositsCollected: Money.fromMinor(collectedMinor),
      depositsDeducted: summary.deductedDeposits,
      depositsRefunded: Money.fromMinor(refundedDepositMinor),
      depositsStillHeld: summary.heldDeposits,
    );
  }
}

/// Builds shareable Arabic PDF bytes. No UI, no filesystem writes.
class DocumentService {
  const DocumentService._();

  static const regularFontAsset = 'assets/fonts/IBMPlexSansArabic-Regular.ttf';
  static const boldFontAsset = 'assets/fonts/IBMPlexSansArabic-Bold.ttf';

  static Future<Uint8List> buildBookingConfirmation(
    BookingConfirmationData data, {
    ByteData? regularFont,
    ByteData? boldFont,
  }) async {
    final fonts = await _loadFonts(
      regularFont: regularFont,
      boldFont: boldFont,
    );
    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
    );
    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        textDirection: pw.TextDirection.rtl,
        theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
        build: (context) {
          return pw.Directionality(
            textDirection: pw.TextDirection.rtl,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                _title(fonts, 'تأكيد الحجز'),
                pw.SizedBox(height: 6),
                _body(fonts, data.resthouseName, bold: true, size: 16),
                pw.SizedBox(height: 16),
                _row(fonts, 'المستأجر', data.renterName),
                _row(fonts, 'الهاتف', data.renterPhone),
                _row(
                  fonts,
                  'تاريخ الوصول',
                  '${data.checkInGregorian}  |  ${data.checkInHijri}',
                ),
                _row(
                  fonts,
                  'تاريخ المغادرة',
                  '${data.checkOutGregorian}  |  ${data.checkOutHijri}',
                ),
                _row(fonts, 'عدد الليالي', '${data.nights}'),
                _row(fonts, 'الإجمالي', Money.format(data.total, withCurrency: true)),
                _row(fonts, 'المسدد', Money.format(data.paid, withCurrency: true)),
                _row(
                  fonts,
                  'المتبقي',
                  Money.format(data.remaining, withCurrency: true),
                ),
                _row(
                  fonts,
                  'التأمين المحتجز',
                  Money.format(data.depositHeld, withCurrency: true),
                ),
                _row(fonts, 'حالة التأمين', data.depositStatus),
                _row(fonts, 'حالة الحجز', data.bookingStatus),
              ],
            ),
          );
        },
      ),
    );
    return pdf.save();
  }

  static Future<Uint8List> buildPaymentReceipt(
    PaymentReceiptData data, {
    ByteData? regularFont,
    ByteData? boldFont,
  }) async {
    final fonts = await _loadFonts(
      regularFont: regularFont,
      boldFont: boldFont,
    );
    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
    );
    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        textDirection: pw.TextDirection.rtl,
        theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
        build: (context) {
          return pw.Directionality(
            textDirection: pw.TextDirection.rtl,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                _title(fonts, 'إيصال دفعة'),
                pw.SizedBox(height: 6),
                _body(fonts, data.resthouseName, bold: true, size: 16),
                pw.SizedBox(height: 16),
                _row(
                  fonts,
                  'المبلغ',
                  Money.format(data.amount, withCurrency: true),
                ),
                _row(fonts, 'التاريخ', data.date),
                _row(
                  fonts,
                  'مرجع الحجز',
                  '${data.renterName} — ${data.checkInGregorian} إلى ${data.checkOutGregorian}',
                ),
                _row(
                  fonts,
                  'المتبقي بعد هذه الدفعة',
                  Money.format(data.remainingAfter, withCurrency: true),
                ),
              ],
            ),
          );
        },
      ),
    );
    return pdf.save();
  }

  static Future<Uint8List> buildFinancialReportPdf(
    FinancialReportData data, {
    ByteData? regularFont,
    ByteData? boldFont,
  }) async {
    final fonts = await _loadFonts(
      regularFont: regularFont,
      boldFont: boldFont,
    );
    final theme = pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold);
    final pdf = pw.Document(theme: theme);
    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        textDirection: pw.TextDirection.rtl,
        theme: theme,
        margin: const pw.EdgeInsets.fromLTRB(28, 32, 28, 32),
        build: (context) {
          return [
            _title(fonts, data.resthouseName),
            pw.SizedBox(height: 4),
            _body(fonts, 'التقرير المالي', bold: true, size: 16),
            pw.SizedBox(height: 4),
            _body(fonts, data.periodLabel, size: 12),
            _body(
              fonts,
              'تاريخ الإصدار: ${data.generatedOn}',
              size: 11,
            ),
            pw.SizedBox(height: 16),
            _sectionTitle(fonts, 'الملخص'),
            pw.SizedBox(height: 6),
            _summaryTable(fonts, data),
            pw.SizedBox(height: 16),
            _sectionTitle(fonts, 'الحجوزات'),
            pw.SizedBox(height: 6),
            if (data.bookings.isEmpty)
              _emptyNote(fonts)
            else
              _bookingsTable(fonts, data.bookings),
            pw.SizedBox(height: 16),
            _sectionTitle(fonts, 'الدفعات والاستردادات'),
            pw.SizedBox(height: 6),
            if (data.cashMovements.isEmpty)
              _emptyNote(fonts)
            else
              _cashTable(fonts, data.cashMovements),
            pw.SizedBox(height: 16),
            _sectionTitle(fonts, 'المصروفات حسب التصنيف'),
            pw.SizedBox(height: 6),
            if (data.expenseCategories.isEmpty)
              _emptyNote(fonts)
            else
              _expensesTable(fonts, data),
            pw.SizedBox(height: 16),
            _sectionTitle(fonts, 'التأمينات'),
            pw.SizedBox(height: 6),
            _depositsTable(fonts, data),
            if (_depositsEmpty(data)) ...[
              pw.SizedBox(height: 6),
              _emptyNote(fonts),
            ],
          ];
        },
      ),
    );
    return pdf.save();
  }

  static pw.Widget _title(_PdfFonts fonts, String text) {
    return pw.Text(
      text,
      textDirection: pw.TextDirection.rtl,
      textAlign: pw.TextAlign.right,
      style: pw.TextStyle(
        font: fonts.bold,
        fontSize: 22,
        fontWeight: pw.FontWeight.bold,
      ),
    );
  }

  static pw.Widget _body(
    _PdfFonts fonts,
    String text, {
    bool bold = false,
    double size = 12,
  }) {
    return pw.Text(
      text,
      textDirection: pw.TextDirection.rtl,
      textAlign: pw.TextAlign.right,
      style: pw.TextStyle(
        font: bold ? fonts.bold : fonts.regular,
        fontSize: size,
        fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
      ),
    );
  }

  static pw.Widget _row(_PdfFonts fonts, String label, String value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 8),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Expanded(
            flex: 2,
            child: _body(fonts, label, bold: true),
          ),
          pw.SizedBox(width: 12),
          pw.Expanded(
            flex: 3,
            child: _body(fonts, value),
          ),
        ],
      ),
    );
  }

  static Future<_PdfFonts> _loadFonts({
    ByteData? regularFont,
    ByteData? boldFont,
  }) async {
    return _PdfFonts(
      regular: pw.Font.ttf(regularFont ?? await _loadFontBytes(regularFontAsset)),
      bold: pw.Font.ttf(boldFont ?? await _loadFontBytes(boldFontAsset)),
    );
  }

  static Future<ByteData> _loadFontBytes(String assetPath) async {
    try {
      return await rootBundle.load(assetPath);
    } catch (_) {
      final bytes = await File(assetPath).readAsBytes();
      return ByteData.sublistView(Uint8List.fromList(bytes));
    }
  }
}

class _PdfFonts {
  const _PdfFonts({required this.regular, required this.bold});

  final pw.Font regular;
  final pw.Font bold;
}

/// Pure PDF builder for a finance-period snapshot. No UI, no filesystem writes.
Future<Uint8List> buildFinancialReportPdf(
  FinancialReportData data, {
  ByteData? regularFont,
  ByteData? boldFont,
}) {
  return DocumentService.buildFinancialReportPdf(
    data,
    regularFont: regularFont,
    boldFont: boldFont,
  );
}

pw.Widget _sectionTitle(_PdfFonts fonts, String text) {
  return DocumentService._body(fonts, text, bold: true, size: 14);
}

pw.Widget _emptyNote(_PdfFonts fonts) {
  return DocumentService._body(fonts, financialReportEmptyNote, size: 11);
}

pw.Widget _summaryTable(_PdfFonts fonts, FinancialReportData data) {
  return _reportTable(
    fonts,
    headers: const ['البند', 'المبلغ'],
    columnWidths: const {
      0: pw.FlexColumnWidth(3.2),
      1: pw.FlexColumnWidth(1.6),
    },
    amountColumns: const {1},
    rows: [
      ['قيمة الحجوزات', Money.format(data.bookingsValue, withCurrency: true)],
      ['المقبوض الإجمالي', Money.format(data.totalReceived, withCurrency: true)],
      ['المسترد', Money.format(data.refunds, withCurrency: true)],
      ['صافي المقبوض', Money.format(data.netReceived, withCurrency: true)],
      ['المصروفات', Money.format(data.expenses, withCurrency: true)],
      ['صافي النقد', Money.format(data.netCash, withCurrency: true)],
    ],
  );
}

pw.Widget _bookingsTable(
  _PdfFonts fonts,
  List<FinancialReportBookingRow> bookings,
) {
  return _reportTable(
    fonts,
    headers: const [
      'المستأجر',
      'الوصول',
      'المغادرة',
      'الإجمالي',
      'المسدد',
      'المتبقي',
      'الحالة',
    ],
    columnWidths: const {
      0: pw.FlexColumnWidth(2.1),
      1: pw.FlexColumnWidth(1.35),
      2: pw.FlexColumnWidth(1.35),
      3: pw.FlexColumnWidth(1.25),
      4: pw.FlexColumnWidth(1.25),
      5: pw.FlexColumnWidth(1.25),
      6: pw.FlexColumnWidth(1.15),
    },
    amountColumns: const {3, 4, 5},
    rows: [
      for (final booking in bookings)
        [
          booking.renterName,
          booking.checkIn,
          booking.checkOut,
          Money.format(booking.total, withCurrency: true),
          Money.format(booking.paid, withCurrency: true),
          Money.format(booking.remaining, withCurrency: true),
          booking.status,
        ],
    ],
  );
}

pw.Widget _cashTable(_PdfFonts fonts, List<FinancialReportCashRow> rows) {
  return _reportTable(
    fonts,
    headers: const ['التاريخ', 'المستأجر', 'المبلغ', 'النوع'],
    columnWidths: const {
      0: pw.FlexColumnWidth(1.4),
      1: pw.FlexColumnWidth(2.4),
      2: pw.FlexColumnWidth(1.5),
      3: pw.FlexColumnWidth(1.1),
    },
    amountColumns: const {2},
    rows: [
      for (final row in rows)
        [
          row.date,
          row.renterName,
          Money.format(row.amount, withCurrency: true),
          row.type,
        ],
    ],
  );
}

pw.Widget _expensesTable(_PdfFonts fonts, FinancialReportData data) {
  return _reportTable(
    fonts,
    headers: const ['التصنيف', 'المبلغ'],
    columnWidths: const {
      0: pw.FlexColumnWidth(3.2),
      1: pw.FlexColumnWidth(1.6),
    },
    amountColumns: const {1},
    rows: [
      for (final row in data.expenseCategories)
        [row.category, Money.format(row.amount, withCurrency: true)],
      ['الإجمالي', Money.format(data.expenses, withCurrency: true)],
    ],
  );
}

pw.Widget _depositsTable(_PdfFonts fonts, FinancialReportData data) {
  return _reportTable(
    fonts,
    headers: const ['البند', 'المبلغ'],
    columnWidths: const {
      0: pw.FlexColumnWidth(3.2),
      1: pw.FlexColumnWidth(1.6),
    },
    amountColumns: const {1},
    rows: [
      [
        'المحصل',
        Money.format(data.depositsCollected, withCurrency: true),
      ],
      [
        'المخصوم',
        Money.format(data.depositsDeducted, withCurrency: true),
      ],
      [
        'المردود',
        Money.format(data.depositsRefunded, withCurrency: true),
      ],
      [
        'المحتجز حالياً (أمانة)',
        Money.format(data.depositsStillHeld, withCurrency: true),
      ],
    ],
  );
}

bool _depositsEmpty(FinancialReportData data) {
  return data.depositsCollected == 0 &&
      data.depositsDeducted == 0 &&
      data.depositsRefunded == 0 &&
      data.depositsStillHeld == 0;
}

pw.Widget _reportTable(
  _PdfFonts fonts, {
  required List<String> headers,
  required List<List<String>> rows,
  required Map<int, pw.TableColumnWidth> columnWidths,
  Set<int> amountColumns = const {},
}) {
  pw.Widget cell(String text, {required bool header, required bool amount}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: pw.Text(
        text,
        textDirection: pw.TextDirection.rtl,
        textAlign: amount ? pw.TextAlign.left : pw.TextAlign.right,
        style: pw.TextStyle(
          font: header || amount ? fonts.bold : fonts.regular,
          fontSize: header ? 9 : 8.5,
          fontWeight: header || amount ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      ),
    );
  }

  return pw.Table(
    columnWidths: columnWidths,
    border: pw.TableBorder.all(color: PdfColors.grey500, width: 0.4),
    defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
    children: [
      pw.TableRow(
        decoration: const pw.BoxDecoration(color: PdfColors.grey300),
        children: [
          for (var i = 0; i < headers.length; i++)
            cell(headers[i], header: true, amount: amountColumns.contains(i)),
        ],
      ),
      for (final row in rows)
        pw.TableRow(
          children: [
            for (var i = 0; i < row.length; i++)
              cell(row[i], header: false, amount: amountColumns.contains(i)),
          ],
        ),
    ],
  );
}

bool _inPeriod(Object? rawDate, int year, Set<int> months) {
  final parsed = DateTime.tryParse(rawDate?.toString() ?? '');
  if (parsed == null) return false;
  if (parsed.year != year) return false;
  if (months.isNotEmpty && !months.contains(parsed.month)) return false;
  return true;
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

String _renterNameForBooking(
  List<Map<String, dynamic>> renters,
  Map<int, Map<String, dynamic>> bookingsById,
  Object? bookingId,
) {
  if (bookingId is! int) return 'مستأجر غير معروف';
  final booking = bookingsById[bookingId];
  if (booking == null) return 'مستأجر غير معروف';
  return _renterName(renters, booking['phone']);
}

double _netPaid({
  required Object? bookingId,
  required Map<int, int> paidByBooking,
  required Map<int, int> refundedByBooking,
}) {
  if (bookingId is! int) return 0;
  final paid = (paidByBooking[bookingId] ?? 0) - (refundedByBooking[bookingId] ?? 0);
  return Money.fromMinor(paid > 0 ? paid : 0);
}

double _remaining({
  required num total,
  required Object? bookingId,
  required Map<int, int> paidByBooking,
  required Map<int, int> refundedByBooking,
}) {
  final paid = bookingId is int ? (paidByBooking[bookingId] ?? 0) : 0;
  final refunded = bookingId is int ? (refundedByBooking[bookingId] ?? 0) : 0;
  final remaining = Money.toMinor(total) - (paid - refunded);
  return Money.fromMinor(remaining > 0 ? remaining : 0);
}

String _bookingStatusLabel(String? status) {
  switch (status) {
    case DatabaseHelper.statusPending:
      return 'قيد الانتظار';
    case DatabaseHelper.statusCancelled:
      return 'ملغي';
    default:
      return 'مؤكد';
  }
}

String _todayLabel() {
  final now = DateTime.now();
  final month = now.month.toString().padLeft(2, '0');
  final day = now.day.toString().padLeft(2, '0');
  return '${now.year}-$month-$day';
}

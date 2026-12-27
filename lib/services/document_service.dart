import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../database_helper.dart';
import '../utils/amount_words.dart';
import '../utils/money.dart';
import '../utils/phone_input.dart';
import 'financial_summary_service.dart';
import 'statistics_service.dart';

const resthouseDocumentName = 'استراحة نوره';
const financialReportEmptyNote = 'لا بيانات في هذه الفترة';
const depositTrustTitle = 'التأمين المسترد (أمانة)';
const depositTrustBody =
    'ملاحظة: مبلغ التأمين يُحفظ كأمانة منفصلة تماماً عن قيمة الإيجار، ويُسترد بالكامل عند المغادرة بعد التأكد من سلامة المرافق وعدم وجود تلفيات.';
const depositTrustDisclaimer =
    'تنبيه محاسبي: مبالغ التأمين الموضحة أعلاه تُعد «أمانة» مستقلة تماماً، ولم يتم إدراجها ضمن إيرادات الإيجار أو المقبوض الإجمالي أو صافي النقد التشغيلي في هذا التقرير.';
const documentStoredDataDisclaimer =
    'هذا المستند يعرض بيانات الحجز المسجّلة في التطبيق فقط.';
const receiptRentOnlyNote =
    'هذه الدفعة مخصصة لقيمة الإيجار ولا تشمل مبلغ التأمين.';

/// Display percent for a 0–1 fraction from [StatisticsReportData.fromPeriod].
/// `0.077` → `7.7%`, `0.25` → `25%`.
String formatStatisticsFractionPercent(double fraction) {
  return _formatPercentPoints(fraction * 100);
}

/// Display percent for [StatisticsReportData.occupancyPercent], stored as 0–100.
String formatStatisticsOccupancyPercent(double occupancyPercent) {
  return _formatPercentPoints(occupancyPercent);
}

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
    this.bookingReference,
    this.createdOn,
    this.issueDate,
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
  final String? bookingReference;
  final String? createdOn;
  final String? issueDate;
}

class PaymentReceiptData {
  const PaymentReceiptData({
    required this.amount,
    required this.date,
    required this.renterName,
    required this.checkInGregorian,
    required this.checkOutGregorian,
    required this.remainingAfter,
    this.bookingReference,
    this.paymentReference,
    this.paymentMethod,
    this.renterPhone,
    this.rentTotal,
    this.paidToDate,
    this.resthouseName = resthouseDocumentName,
  });

  final String resthouseName;
  final num amount;
  final String date;
  final String renterName;
  final String checkInGregorian;
  final String checkOutGregorian;
  final num remainingAfter;
  final String? bookingReference;
  final String? paymentReference;
  final String? paymentMethod;
  final String? renterPhone;
  final num? rentTotal;
  final num? paidToDate;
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
    this.id,
  });

  final String? id;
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
          id: booking['id']?.toString(),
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
  static const mediumFontAsset = 'assets/fonts/IBMPlexSansArabic-Medium.ttf';
  static const semiBoldFontAsset = 'assets/fonts/IBMPlexSansArabic-SemiBold.ttf';
  static const boldFontAsset = 'assets/fonts/IBMPlexSansArabic-Bold.ttf';
  static const logoAsset = 'assets/icon/logo.png';

  static Future<Uint8List> buildBookingConfirmation(
    BookingConfirmationData data, {
    ByteData? regularFont,
    ByteData? boldFont,
    ByteData? logoBytes,
  }) async {
    final assets = await _loadAssets(
      regularFont: regularFont,
      boldFont: boldFont,
      logoBytes: logoBytes,
    );
    return _V2Doc(assets).buildConfirmation(data);
  }

  static Future<Uint8List> buildPaymentReceipt(
    PaymentReceiptData data, {
    ByteData? regularFont,
    ByteData? boldFont,
    ByteData? logoBytes,
  }) async {
    final assets = await _loadAssets(
      regularFont: regularFont,
      boldFont: boldFont,
      logoBytes: logoBytes,
    );
    return _V2Doc(assets).buildReceipt(data);
  }

  static Future<Uint8List> buildFinancialReportPdf(
    FinancialReportData data, {
    ByteData? regularFont,
    ByteData? boldFont,
    ByteData? logoBytes,
  }) async {
    final assets = await _loadAssets(
      regularFont: regularFont,
      boldFont: boldFont,
      logoBytes: logoBytes,
    );
    return _V2Doc(assets).buildFinancial(data);
  }

  static Future<Uint8List> buildStatisticsReportPdf(
    StatisticsReportData data, {
    ByteData? regularFont,
    ByteData? boldFont,
    ByteData? logoBytes,
  }) async {
    final assets = await _loadAssets(
      regularFont: regularFont,
      boldFont: boldFont,
      logoBytes: logoBytes,
    );
    return _V2Doc(assets).buildStatistics(data);
  }
}

/// Pure PDF builder for a finance-period snapshot. No UI, no filesystem writes.
Future<Uint8List> buildFinancialReportPdf(
  FinancialReportData data, {
  ByteData? regularFont,
  ByteData? boldFont,
  ByteData? logoBytes,
}) {
  return DocumentService.buildFinancialReportPdf(
    data,
    regularFont: regularFont,
    boldFont: boldFont,
    logoBytes: logoBytes,
  );
}

Future<Uint8List> buildStatisticsReportPdf(
  StatisticsReportData data, {
  ByteData? regularFont,
  ByteData? boldFont,
  ByteData? logoBytes,
}) {
  return DocumentService.buildStatisticsReportPdf(
    data,
    regularFont: regularFont,
    boldFont: boldFont,
    logoBytes: logoBytes,
  );
}

class _PdfAssets {
  const _PdfAssets({
    required this.regular,
    required this.medium,
    required this.semiBold,
    required this.bold,
    this.logo,
  });

  final pw.Font regular;
  final pw.Font medium;
  final pw.Font semiBold;
  final pw.Font bold;
  final pw.MemoryImage? logo;
}

Future<_PdfAssets> _loadAssets({
  ByteData? regularFont,
  ByteData? boldFont,
  ByteData? logoBytes,
}) async {
  final regular = pw.Font.ttf(
    regularFont ?? await _loadAssetBytes(DocumentService.regularFontAsset),
  );
  final bold = pw.Font.ttf(
    boldFont ?? await _loadAssetBytes(DocumentService.boldFontAsset),
  );
  pw.Font medium = regular;
  pw.Font semiBold = bold;
  try {
    medium = pw.Font.ttf(
      await _loadAssetBytes(DocumentService.mediumFontAsset),
    );
  } catch (_) {}
  try {
    semiBold = pw.Font.ttf(
      await _loadAssetBytes(DocumentService.semiBoldFontAsset),
    );
  } catch (_) {}
  pw.MemoryImage? logo;
  try {
    final bytes =
        logoBytes ?? await _loadAssetBytes(DocumentService.logoAsset);
    logo = pw.MemoryImage(
      bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
    );
  } catch (_) {
    logo = null;
  }
  return _PdfAssets(
    regular: regular,
    medium: medium,
    semiBold: semiBold,
    bold: bold,
    logo: logo,
  );
}

Future<ByteData> _loadAssetBytes(String assetPath) async {
  try {
    return await rootBundle.load(assetPath);
  } catch (_) {
    final bytes = await File(assetPath).readAsBytes();
    return ByteData.sublistView(Uint8List.fromList(bytes));
  }
}

class _DocColors {
  static const teal = PdfColor.fromInt(0xFF0F766E);
  static const emerald = PdfColor.fromInt(0xFF0D6E62);
  static const tint = PdfColor.fromInt(0xFFF0FDFA);
  static const amber = PdfColor.fromInt(0xFFF59E0B);
  static const depositBg = PdfColor.fromInt(0xFFFFFBEB);
  static const depositBorder = PdfColor.fromInt(0xFFFDE68A);
  static const depositInk = PdfColor.fromInt(0xFF92400E);
  static const ink = PdfColor.fromInt(0xFF0F172A);
  static const muted = PdfColor.fromInt(0xFF64748B);
  static const card = PdfColor.fromInt(0xFFF8FAFC);
  static const border = PdfColor.fromInt(0xFFE2E8F0);
  static const successBg = PdfColor.fromInt(0xFFDCFCE7);
  static const successInk = PdfColor.fromInt(0xFF166534);
  static const dangerBg = PdfColor.fromInt(0xFFFEE2E2);
  static const dangerInk = PdfColor.fromInt(0xFFB91C1C);
  static const pill = PdfColor.fromInt(0xFFF1F5F9);
  static const heroSub = PdfColor.fromInt(0xFFCCFBF1);
}

class _TableCell {
  const _TableCell._({
    required this.text,
    this.ltr = false,
    this.chipLabel,
    this.chipSuccess = true,
  });

  factory _TableCell.text(String text, {bool ltr = false}) =>
      _TableCell._(text: text, ltr: ltr);

  factory _TableCell.money(num amount) =>
      _TableCell._(text: _money(amount), ltr: true);

  factory _TableCell.chip(String label, {required bool success}) =>
      _TableCell._(text: label, chipLabel: label, chipSuccess: success);

  final String text;
  final bool ltr;
  final String? chipLabel;
  final bool chipSuccess;
}

/// Production port of the owner-approved DocumentSamplesV2 layout.
class _V2Doc {
  const _V2Doc(this.assets);

  final _PdfAssets assets;

  Future<Uint8List> buildConfirmation(BookingConfirmationData data) {
    final bookingNo = data.bookingReference?.trim() ?? '';
    final created = data.createdOn?.trim() ?? '';
    final issueDate = (data.issueDate?.trim().isNotEmpty == true)
        ? data.issueDate!.trim()
        : _todayLabel();
    final confirmed = data.bookingStatus == 'مؤكد';
    return _buildDoc(
      resthouseName: data.resthouseName,
      title: 'تأكيد الحجز',
      subtitle: bookingNo.isEmpty ? 'تأكيد الحجز' : 'المرجع: حجز رقم $bookingNo',
      issueDate: issueDate,
      sections: [
        _heroBanner(
          headline: confirmed
              ? 'تم تأكيد حجزكم بنجاح'
              : 'حالة الحجز: ${data.bookingStatus}',
          chip: data.bookingStatus,
          chipSuccess: confirmed,
          subLeft: bookingNo.isEmpty ? data.renterName : 'حجز رقم $bookingNo',
          subRight: created.isEmpty ? '' : 'تاريخ الإنشاء: $created',
        ),
        pw.SizedBox(height: 10),
        _stayStrip(data),
        pw.SizedBox(height: 10),
        _guestCard(data),
        pw.SizedBox(height: 10),
        _rentLedger(data),
        pw.SizedBox(height: 10),
        _depositTrustBox(
          title: depositTrustTitle,
          amount: data.depositHeld,
          chip: data.depositStatus.trim().isEmpty
              ? 'محتجز (أمانة)'
              : '${data.depositStatus} (أمانة)',
          note: depositTrustBody,
        ),
        pw.SizedBox(height: 10),
        _termsCard(const [
          documentStoredDataDisclaimer,
          depositTrustDisclaimer,
        ]),
        pw.SizedBox(height: 10),
        _signatureBlock(
          leftLabel: 'توقيع المستأجر',
          rightLabel: 'ختم / توقيع الإدارة',
          contact: documentStoredDataDisclaimer,
        ),
      ],
    );
  }

  Future<Uint8List> buildReceipt(PaymentReceiptData data) {
    final voucherNo = data.paymentReference?.trim() ?? '';
    final bookingNo = data.bookingReference?.trim() ?? '';
    final method = data.paymentMethod?.trim();
    final methodLabel = (method == null || method.isEmpty)
        ? null
        : _paymentMethodLabel(method);
    final rentTotal = data.rentTotal ?? (data.amount + data.remainingAfter);
    final paidToDate = data.paidToDate ?? data.amount;
    return _buildDoc(
      resthouseName: data.resthouseName,
      title: 'إيصال الدفع / سند قبض',
      subtitle: voucherNo.isEmpty ? 'سند قبض' : 'رقم السند: $voucherNo',
      issueDate: data.date,
      sections: [
        _receiptMetaAndSeal(data, bookingNo),
        pw.SizedBox(height: 10),
        _amountShowcase(data),
        pw.SizedBox(height: 10),
        _receiptDetailsGrid(
          data: data,
          bookingNo: bookingNo,
          methodLabel: methodLabel,
        ),
        pw.SizedBox(height: 8),
        _mutedLine(receiptRentOnlyNote),
        pw.SizedBox(height: 10),
        _balanceTiles(
          rentTotal: rentTotal,
          paidToDate: paidToDate,
          remainingAfter: data.remainingAfter,
        ),
        pw.SizedBox(height: 12),
        _signatureBlock(
          leftLabel: 'توقيع المستلم',
          rightLabel: 'توقيع الدافع',
          contact: documentStoredDataDisclaimer,
        ),
      ],
    );
  }

  Future<Uint8List> buildFinancial(FinancialReportData data) {
    return _buildDoc(
      resthouseName: data.resthouseName,
      title: 'التقرير المالي',
      subtitle: data.periodLabel,
      issueDate: data.generatedOn,
      sections: [
        _financialKpis(data),
        pw.SizedBox(height: 10),
        _sectionTitle('الحجوزات'),
        pw.SizedBox(height: 6),
        if (data.bookings.isEmpty) _emptyCard() else _bookingsTable(data),
        pw.SizedBox(height: 10),
        _sectionTitle('المقبوضات والمستردات'),
        pw.SizedBox(height: 6),
        if (data.cashMovements.isEmpty) _emptyCard() else _cashTable(data),
        pw.SizedBox(height: 10),
        _sectionTitle('المصروفات'),
        pw.SizedBox(height: 6),
        if (data.expenseCategories.isEmpty)
          _emptyCard()
        else
          _expenseShareCard(
            [
              for (final row in data.expenseCategories)
                (
                  category: row.category,
                  amount: row.amount,
                  percent: data.expenses == 0
                      ? 0.0
                      : (row.amount / data.expenses) * 100,
                ),
            ],
            data.expenses,
          ),
        pw.SizedBox(height: 10),
        _depositsSection(
          collected: data.depositsCollected,
          refunded: data.depositsRefunded,
          deducted: data.depositsDeducted,
          held: data.depositsStillHeld,
        ),
      ],
    );
  }

  Future<Uint8List> buildStatistics(StatisticsReportData data) {
    final occupancyLabel = formatStatisticsOccupancyPercent(
      data.occupancyPercent,
    ).replaceAll('%', '');
    return _buildDoc(
      resthouseName: data.resthouseName,
      title: 'تقرير الإحصائيات والأداء',
      subtitle: data.period.monthsLabel,
      issueDate: data.generatedOn,
      sections: [
        _periodStrip(data),
        pw.SizedBox(height: 10),
        _statsKpis(data, occupancyLabel),
        pw.SizedBox(height: 10),
        if (data.monthlyReceived.isEmpty)
          _emptyCard()
        else
          _monthlyChart(data),
        pw.SizedBox(height: 10),
        _cancellationsCard(data),
        pw.SizedBox(height: 10),
        _sectionTitle('أعلى المستأجرين'),
        pw.SizedBox(height: 6),
        if (data.topRenters.isEmpty)
          _emptyCard()
        else
          _topRentersTable(data),
        pw.SizedBox(height: 10),
        _sectionTitle('توزيع المصروفات'),
        pw.SizedBox(height: 6),
        if (data.expenseCategories.isEmpty)
          _emptyCard()
        else
          _expenseShareCard(
            [
              for (final row in data.expenseCategories)
                (
                  category: row.category,
                  amount: row.amount,
                  percent: row.share * 100,
                ),
            ],
            data.expensesTotal,
          ),
        pw.SizedBox(height: 10),
        _depositsSection(
          collected: data.depositsCollected,
          refunded: data.depositsRefunded,
          deducted: data.depositsDeducted,
          held: data.depositsHeld,
        ),
        pw.SizedBox(height: 10),
        _insightsBox(data.insights),
      ],
    );
  }

  Future<Uint8List> _buildDoc({
    required String resthouseName,
    required String title,
    required String subtitle,
    required String issueDate,
    required List<pw.Widget> sections,
  }) async {
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(28, 24, 28, 24),
        textDirection: pw.TextDirection.rtl,
        maxPages: 40,
        theme: pw.ThemeData.withFont(
          base: assets.regular,
          bold: assets.bold,
        ).copyWith(
          defaultTextStyle: pw.TextStyle(
            font: assets.regular,
            fontSize: 9.5,
            color: _DocColors.ink,
            height: 1.35,
          ),
        ),
        header: (context) => _header(
          resthouseName: resthouseName,
          title: title,
          subtitle: subtitle,
          issueDate: issueDate,
        ),
        footer: (context) => _footer(context, issueDate),
        build: (context) => sections,
      ),
    );
    return doc.save();
  }

  pw.Widget _header({
    required String resthouseName,
    required String title,
    required String subtitle,
    required String issueDate,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 10),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    if (assets.logo != null) ...[
                      pw.Image(assets.logo!, width: 38, height: 38),
                      pw.SizedBox(width: 8),
                    ],
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          resthouseName,
                          style: pw.TextStyle(
                            font: assets.bold,
                            fontSize: 15,
                            color: _DocColors.teal,
                          ),
                        ),
                        pw.Text(
                          'للضيافة والإقامة الخاصة',
                          style: pw.TextStyle(
                            font: assets.regular,
                            fontSize: 8.5,
                            color: _DocColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    title,
                    style: pw.TextStyle(
                      font: assets.bold,
                      fontSize: 18,
                      color: _DocColors.ink,
                    ),
                  ),
                  pw.SizedBox(height: 2),
                  _mixedLine(
                    subtitle,
                    pw.TextStyle(
                      font: assets.semiBold,
                      fontSize: 10,
                      color: _DocColors.teal,
                    ),
                  ),
                  pw.SizedBox(height: 2),
                  pw.Row(
                    mainAxisSize: pw.MainAxisSize.min,
                    children: [
                      pw.Text(
                        'تاريخ الإصدار: ',
                        style: pw.TextStyle(
                          font: assets.regular,
                          fontSize: 8,
                          color: _DocColors.muted,
                        ),
                      ),
                      _ltr(
                        issueDate,
                        pw.TextStyle(
                          font: assets.medium,
                          fontSize: 8,
                          color: _DocColors.muted,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 8),
          pw.Row(
            children: [
              pw.Container(width: 84, height: 2.5, color: _DocColors.amber),
              pw.Expanded(
                child: pw.Container(height: 2.5, color: _DocColors.teal),
              ),
            ],
          ),
        ],
      ),
    );
  }

  pw.Widget _footer(pw.Context context, String issueDate) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(top: 8),
      child: pw.Column(
        children: [
          pw.Container(height: 0.75, color: _DocColors.border),
          pw.SizedBox(height: 6),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Row(
                children: [
                  pw.Text(
                    'صدر إلكترونياً بتاريخ ',
                    style: pw.TextStyle(
                      font: assets.regular,
                      fontSize: 8,
                      color: _DocColors.muted,
                    ),
                  ),
                  _ltr(
                    issueDate,
                    pw.TextStyle(
                      font: assets.medium,
                      fontSize: 8,
                      color: _DocColors.muted,
                    ),
                  ),
                ],
              ),
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 3,
                ),
                decoration: pw.BoxDecoration(
                  color: _DocColors.pill,
                  borderRadius: pw.BorderRadius.circular(10),
                ),
                child: pw.Row(
                  mainAxisSize: pw.MainAxisSize.min,
                  children: [
                    pw.Text(
                      'صفحة ',
                      style: pw.TextStyle(
                        font: assets.medium,
                        fontSize: 8,
                        color: _DocColors.ink,
                      ),
                    ),
                    _ltr(
                      '${context.pageNumber}',
                      pw.TextStyle(
                        font: assets.semiBold,
                        fontSize: 8,
                        color: _DocColors.ink,
                      ),
                    ),
                    pw.Text(
                      ' من ',
                      style: pw.TextStyle(
                        font: assets.medium,
                        fontSize: 8,
                        color: _DocColors.ink,
                      ),
                    ),
                    _ltr(
                      '${context.pagesCount}',
                      pw.TextStyle(
                        font: assets.semiBold,
                        fontSize: 8,
                        color: _DocColors.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  pw.Widget _heroBanner({
    required String headline,
    required String chip,
    required String subLeft,
    required String subRight,
    bool chipSuccess = true,
  }) {
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(14),
      decoration: pw.BoxDecoration(
        color: _DocColors.teal,
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Row(
            children: [
              pw.Expanded(
                child: pw.Text(
                  headline,
                  style: pw.TextStyle(
                    font: assets.bold,
                    fontSize: 13,
                    color: PdfColors.white,
                  ),
                ),
              ),
              _chip(
                chip,
                bg: chipSuccess ? _DocColors.successBg : _DocColors.dangerBg,
                fg: chipSuccess ? _DocColors.successInk : _DocColors.dangerInk,
              ),
            ],
          ),
          pw.SizedBox(height: 6),
          pw.Row(
            children: [
              _mixedLine(
                subLeft,
                pw.TextStyle(
                  font: assets.medium,
                  fontSize: 9,
                  color: _DocColors.heroSub,
                ),
              ),
              if (subRight.trim().isNotEmpty) ...[
                pw.SizedBox(width: 12),
                _mixedLine(
                  subRight,
                  pw.TextStyle(
                    font: assets.medium,
                    fontSize: 9,
                    color: _DocColors.heroSub,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  pw.Widget _stayStrip(BookingConfirmationData data) {
    return _card(
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Expanded(
            child: _stayCol('الوصول', data.checkInGregorian, data.checkInHijri),
          ),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: pw.BoxDecoration(
              color: _DocColors.tint,
              borderRadius: pw.BorderRadius.circular(12),
            ),
            child: _mixedLine(
              'مدة الإقامة: ${_nightsLabel(data.nights)}',
              pw.TextStyle(
                font: assets.semiBold,
                fontSize: 9,
                color: _DocColors.teal,
              ),
            ),
          ),
          pw.Expanded(
            child: _stayCol(
              'المغادرة',
              data.checkOutGregorian,
              data.checkOutHijri,
              alignEnd: true,
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _stayCol(
    String label,
    String date,
    String hijri, {
    bool alignEnd = false,
  }) {
    final align = alignEnd
        ? pw.CrossAxisAlignment.end
        : pw.CrossAxisAlignment.start;
    return pw.Column(
      crossAxisAlignment: align,
      children: [
        pw.Text(
          label,
          style: pw.TextStyle(
            font: assets.medium,
            fontSize: 8,
            color: _DocColors.muted,
          ),
        ),
        pw.SizedBox(height: 2),
        _ltr(
          date,
          pw.TextStyle(font: assets.bold, fontSize: 11, color: _DocColors.ink),
        ),
        pw.Text(
          hijri,
          style: pw.TextStyle(
            font: assets.regular,
            fontSize: 8,
            color: _DocColors.muted,
          ),
        ),
      ],
    );
  }

  pw.Widget _guestCard(BookingConfirmationData data) {
    return _titledCard(
      'بيانات المستأجر والحجز',
      pw.Column(
        children: [
          _kvRow('اسم المستأجر', data.renterName),
          _kvRow('رقم الجوال', data.renterPhone, ltrValue: true),
          _kvRow('عدد الليالي', _nightsLabel(data.nights)),
          _kvRow('حالة الحجز', data.bookingStatus),
        ],
      ),
    );
  }

  pw.Widget _rentLedger(BookingConfirmationData data) {
    return _titledCard(
      'ملخص الإيجار والسداد',
      pw.Column(
        children: [
          _ledgerRow('قيمة الإيجار', data.total, _DocColors.ink),
          pw.SizedBox(height: 6),
          _ledgerRow('المسدد', data.paid, _DocColors.successInk),
          pw.SizedBox(height: 6),
          pw.Container(height: 1.25, color: _DocColors.teal),
          pw.SizedBox(height: 6),
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            color: _DocColors.tint,
            child: _ledgerRow(
              'المتبقي من الإيجار',
              data.remaining,
              _DocColors.dangerInk,
              bold: true,
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _ledgerRow(
    String label,
    num amount,
    PdfColor color, {
    bool bold = false,
  }) {
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(
          label,
          style: pw.TextStyle(
            font: bold ? assets.bold : assets.medium,
            fontSize: 10,
            color: _DocColors.ink,
          ),
        ),
        _moneyText(amount, color: color, bold: true, size: 10.5),
      ],
    );
  }

  pw.Widget _depositTrustBox({
    required String title,
    required num amount,
    required String chip,
    required String note,
  }) {
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        color: _DocColors.depositBg,
        borderRadius: pw.BorderRadius.circular(8),
        border: pw.Border.all(color: _DocColors.depositBorder, width: 0.9),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Row(
            children: [
              pw.Expanded(
                child: pw.Text(
                  title,
                  style: pw.TextStyle(
                    font: assets.bold,
                    fontSize: 11,
                    color: _DocColors.depositInk,
                  ),
                ),
              ),
              _chip(chip, bg: PdfColors.white, fg: _DocColors.depositInk),
            ],
          ),
          pw.SizedBox(height: 6),
          _moneyText(
            amount,
            color: _DocColors.depositInk,
            bold: true,
            size: 16,
          ),
          pw.SizedBox(height: 6),
          pw.Text(
            note,
            style: pw.TextStyle(
              font: assets.regular,
              fontSize: 8,
              color: _DocColors.depositInk,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _termsCard(List<String> terms) {
    return _titledCard(
      'الشروط والأحكام',
      pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          for (final term in terms)
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 4),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Container(
                    width: 5,
                    height: 5,
                    margin: const pw.EdgeInsets.only(top: 4, left: 6),
                    decoration: const pw.BoxDecoration(
                      color: _DocColors.teal,
                      shape: pw.BoxShape.circle,
                    ),
                  ),
                  pw.Expanded(
                    child: pw.Text(
                      term,
                      style: pw.TextStyle(
                        font: assets.regular,
                        fontSize: 8.5,
                        color: _DocColors.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  pw.Widget _signatureBlock({
    required String leftLabel,
    required String rightLabel,
    required String contact,
  }) {
    return _card(
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Row(
            children: [
              pw.Expanded(child: _signSlot(rightLabel)),
              pw.SizedBox(width: 16),
              pw.Expanded(child: _signSlot(leftLabel)),
            ],
          ),
          pw.SizedBox(height: 8),
          pw.Text(
            contact,
            style: pw.TextStyle(
              font: assets.regular,
              fontSize: 8,
              color: _DocColors.muted,
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _signSlot(String label) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Text(
          label,
          style: pw.TextStyle(
            font: assets.medium,
            fontSize: 8.5,
            color: _DocColors.muted,
          ),
        ),
        pw.SizedBox(height: 16),
        pw.Container(height: 0.75, color: _DocColors.border),
      ],
    );
  }

  pw.Widget _receiptMetaAndSeal(PaymentReceiptData data, String bookingNo) {
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(
          child: _card(
            child: pw.Column(
              children: [
                _kvRow('تاريخ السند', data.date, ltrValue: true),
                if (bookingNo.isNotEmpty)
                  _kvRow('مرجع الحجز', 'حجز رقم $bookingNo'),
                _kvRow('المستأجر', data.renterName),
                if (data.renterPhone != null &&
                    data.renterPhone!.trim().isNotEmpty)
                  _kvRow('رقم الجوال', data.renterPhone!, ltrValue: true),
              ],
            ),
          ),
        ),
        pw.SizedBox(width: 10),
        pw.Container(
          padding: const pw.EdgeInsets.all(3),
          decoration: pw.BoxDecoration(
            borderRadius: pw.BorderRadius.circular(6),
            border: pw.Border.all(color: _DocColors.successInk, width: 1.4),
          ),
          child: pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: pw.BoxDecoration(
              color: _DocColors.successBg,
              borderRadius: pw.BorderRadius.circular(4),
              border: pw.Border.all(color: _DocColors.successInk, width: 0.8),
            ),
            child: pw.Column(
              children: [
                pw.Text(
                  'مدفوع • PAID',
                  style: pw.TextStyle(
                    font: assets.bold,
                    fontSize: 11,
                    color: _DocColors.successInk,
                  ),
                ),
                pw.SizedBox(height: 4),
                _ltr(
                  data.date,
                  pw.TextStyle(
                    font: assets.medium,
                    fontSize: 8,
                    color: _DocColors.successInk,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  pw.Widget _amountShowcase(PaymentReceiptData data) {
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(14),
      decoration: pw.BoxDecoration(
        color: _DocColors.tint,
        borderRadius: pw.BorderRadius.circular(8),
        border: pw.Border.all(color: _DocColors.border, width: 0.75),
      ),
      child: pw.Column(
        children: [
          pw.Text(
            'استلمنا مبلغاً وقدره',
            style: pw.TextStyle(
              font: assets.medium,
              fontSize: 10,
              color: _DocColors.muted,
            ),
          ),
          pw.SizedBox(height: 4),
          _moneyText(data.amount, color: _DocColors.teal, bold: true, size: 20),
          pw.SizedBox(height: 6),
          pw.Text(
            'المبلغ كتابةً: ${AmountWords.tafqeet(data.amount)}',
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(
              font: assets.semiBold,
              fontSize: 10,
              color: _DocColors.ink,
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _receiptDetailsGrid({
    required PaymentReceiptData data,
    required String bookingNo,
    required String? methodLabel,
  }) {
    return _card(
      child: pw.Column(
        children: [
          pw.Row(
            children: [
              pw.Expanded(child: _kvRow('استُلم من', data.renterName)),
              pw.SizedBox(width: 10),
              pw.Expanded(
                child: methodLabel == null
                    ? _kvRow(
                        'فترة الحجز',
                        '${data.checkInGregorian} — ${data.checkOutGregorian}',
                        ltrValue: true,
                      )
                    : _kvRow('طريقة الدفع', methodLabel),
              ),
            ],
          ),
          pw.SizedBox(height: 6),
          pw.Row(
            children: [
              pw.Expanded(child: _kvRow('وذلك عن', 'قيمة الإيجار')),
              pw.SizedBox(width: 10),
              pw.Expanded(
                child: bookingNo.isEmpty
                    ? _kvRow(
                        'فترة الحجز',
                        '${data.checkInGregorian} — ${data.checkOutGregorian}',
                        ltrValue: true,
                      )
                    : _kvRow('مرجع الحجز', 'حجز رقم $bookingNo'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  pw.Widget _balanceTiles({
    required num rentTotal,
    required num paidToDate,
    required num remainingAfter,
  }) {
    return pw.Row(
      children: [
        pw.Expanded(
          child: _kpiTile(
            label: 'إجمالي الإيجار',
            value: _money(rentTotal),
            unit: '',
            dot: _DocColors.teal,
          ),
        ),
        pw.SizedBox(width: 8),
        pw.Expanded(
          child: _kpiTile(
            label: 'المسدد حتى تاريخه',
            value: _money(paidToDate),
            unit: '',
            dot: _DocColors.emerald,
          ),
        ),
        pw.SizedBox(width: 8),
        pw.Expanded(
          child: _kpiTile(
            label: 'المتبقي بعد هذه الدفعة',
            value: _money(remainingAfter),
            unit: '',
            dot: _DocColors.dangerInk,
          ),
        ),
      ],
    );
  }

  pw.Widget _financialKpis(FinancialReportData data) {
    return pw.Column(
      children: [
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.all(14),
          decoration: pw.BoxDecoration(
            color: _DocColors.teal,
            borderRadius: pw.BorderRadius.circular(8),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'صافي النقد التشغيلي',
                style: pw.TextStyle(
                  font: assets.medium,
                  fontSize: 9,
                  color: _DocColors.heroSub,
                ),
              ),
              pw.SizedBox(height: 4),
              _moneyText(
                data.netCash,
                color: PdfColors.white,
                bold: true,
                size: 20,
              ),
              pw.SizedBox(height: 4),
              pw.Text(
                'صافي المقبوض ناقص المصروفات. التأمين المحتجز خارج هذا الصافي.',
                style: pw.TextStyle(
                  font: assets.regular,
                  fontSize: 8,
                  color: _DocColors.heroSub,
                ),
              ),
            ],
          ),
        ),
        pw.SizedBox(height: 8),
        pw.Row(
          children: [
            pw.Expanded(
              child: _kpiTile(
                label: 'قيمة الحجوزات',
                value: _money(data.bookingsValue),
                unit: '',
                dot: _DocColors.teal,
              ),
            ),
            pw.SizedBox(width: 6),
            pw.Expanded(
              child: _kpiTile(
                label: 'المقبوض',
                value: _money(data.totalReceived),
                unit: '',
                dot: _DocColors.emerald,
              ),
            ),
            pw.SizedBox(width: 6),
            pw.Expanded(
              child: _kpiTile(
                label: 'المسترد',
                value: _money(data.refunds),
                unit: '',
                dot: _DocColors.dangerInk,
              ),
            ),
            pw.SizedBox(width: 6),
            pw.Expanded(
              child: _kpiTile(
                label: 'المصروفات',
                value: _money(data.expenses),
                unit: '',
                dot: _DocColors.amber,
              ),
            ),
          ],
        ),
        pw.SizedBox(height: 6),
        pw.Row(
          children: [
            pw.Text(
              'صافي المقبوض: ',
              style: pw.TextStyle(
                font: assets.medium,
                fontSize: 8.5,
                color: _DocColors.muted,
              ),
            ),
            _moneyText(
              data.netReceived,
              color: _DocColors.ink,
              bold: true,
              size: 8.5,
            ),
          ],
        ),
      ],
    );
  }

  pw.Widget _bookingsTable(FinancialReportData data) {
    return _dataTable(
      headers: const [
        'الحجز',
        'المستأجر',
        'البداية',
        'القيمة',
        'المسدد',
        'المتبقي',
      ],
      rows: [
        for (final row in data.bookings)
          [
            _TableCell.text(row.id ?? '', ltr: true),
            _TableCell.text(row.renterName),
            _TableCell.text(row.checkIn, ltr: true),
            _TableCell.money(row.total),
            _TableCell.money(row.paid),
            _TableCell.money(row.remaining),
          ],
      ],
      totals: [
        _TableCell.text('الإجمالي'),
        _TableCell.text(''),
        _TableCell.text(''),
        _TableCell.money(data.bookingsValue),
        _TableCell.money(data.totalReceived),
        _TableCell.money(
          data.bookings.fold<double>(0, (s, r) => s + r.remaining),
        ),
      ],
    );
  }

  pw.Widget _cashTable(FinancialReportData data) {
    return _dataTable(
      headers: const ['التاريخ', 'النوع', 'البيان', 'المبلغ'],
      rows: [
        for (final row in data.cashMovements)
          [
            _TableCell.text(row.date, ltr: true),
            _TableCell.chip(row.type, success: row.type == 'دفعة'),
            _TableCell.text(row.renterName),
            _TableCell.money(row.amount),
          ],
      ],
      totals: [
        _TableCell.text('صافي المقبوض'),
        _TableCell.text(''),
        _TableCell.text(''),
        _TableCell.money(data.netReceived),
      ],
    );
  }

  pw.Widget _expenseShareCard(
    List<({String category, num amount, double percent})> expenses,
    num total,
  ) {
    return _card(
      child: pw.Column(
        children: [
          for (var i = 0; i < expenses.length; i++) ...[
            if (i > 0) pw.SizedBox(height: 8),
            _shareRow(
              label: expenses[i].category,
              amount: expenses[i].amount,
              percent: expenses[i].percent,
              color: i.isEven ? _DocColors.teal : _DocColors.amber,
            ),
          ],
          pw.SizedBox(height: 8),
          pw.Container(height: 1.25, color: _DocColors.teal),
          pw.SizedBox(height: 6),
          pw.Container(
            width: double.infinity,
            color: _DocColors.tint,
            padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'إجمالي المصروفات',
                  style: pw.TextStyle(
                    font: assets.bold,
                    fontSize: 9.5,
                    color: _DocColors.ink,
                  ),
                ),
                _moneyText(total, color: _DocColors.teal, bold: true, size: 10),
              ],
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _shareRow({
    required String label,
    required num amount,
    required double percent,
    required PdfColor color,
  }) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Row(
          children: [
            pw.Expanded(
              child: pw.Text(
                label,
                style: pw.TextStyle(
                  font: assets.medium,
                  fontSize: 9,
                  color: _DocColors.ink,
                ),
              ),
            ),
            _moneyText(amount, color: _DocColors.ink, bold: true, size: 9),
            pw.SizedBox(width: 8),
            _ltr(
              _formatPercentPoints(percent),
              pw.TextStyle(
                font: assets.semiBold,
                fontSize: 8.5,
                color: _DocColors.muted,
              ),
            ),
          ],
        ),
        pw.SizedBox(height: 4),
        _bar(percent / 100, color),
      ],
    );
  }

  pw.Widget _depositsSection({
    required num collected,
    required num refunded,
    required num deducted,
    required num held,
  }) {
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        color: _DocColors.depositBg,
        borderRadius: pw.BorderRadius.circular(8),
        border: pw.Border.all(color: _DocColors.depositBorder, width: 0.9),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Text(
            'التأمينات (أمانة)',
            style: pw.TextStyle(
              font: assets.bold,
              fontSize: 11,
              color: _DocColors.depositInk,
            ),
          ),
          pw.SizedBox(height: 8),
          pw.Row(
            children: [
              pw.Expanded(child: _depositStat('المحصّل', collected)),
              pw.Expanded(child: _depositStat('المردود', refunded)),
              pw.Expanded(child: _depositStat('المخصوم', deducted)),
              pw.Expanded(child: _depositStat('المحتجز', held)),
            ],
          ),
          pw.SizedBox(height: 8),
          pw.Text(
            depositTrustDisclaimer,
            style: pw.TextStyle(
              font: assets.medium,
              fontSize: 8,
              color: _DocColors.depositInk,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _depositStat(String label, num amount) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          label,
          style: pw.TextStyle(
            font: assets.medium,
            fontSize: 8,
            color: _DocColors.depositInk,
          ),
        ),
        pw.SizedBox(height: 2),
        _moneyText(
          amount,
          color: _DocColors.depositInk,
          bold: true,
          size: 10.5,
        ),
      ],
    );
  }

  pw.Widget _periodStrip(StatisticsReportData data) {
    const presets = ['شهر', '3 أشهر', '6 أشهر', 'سنة'];
    final active = data.period.presetLabel;
    return _card(
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          _mixedLine(
            active == null
                ? '${data.period.monthsLabel}  ${data.period.rangeLabel}'
                : data.period.monthsLabel,
            pw.TextStyle(
              font: assets.semiBold,
              fontSize: 9.5,
              color: _DocColors.ink,
            ),
          ),
          pw.SizedBox(height: 8),
          pw.Row(
            children: [
              for (final preset in presets) ...[
                _presetPill(preset, active: preset == active),
                pw.SizedBox(width: 6),
              ],
            ],
          ),
        ],
      ),
    );
  }

  pw.Widget _presetPill(String label, {required bool active}) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: pw.BoxDecoration(
        color: active ? _DocColors.teal : _DocColors.card,
        borderRadius: pw.BorderRadius.circular(10),
        border: pw.Border.all(
          color: active ? _DocColors.teal : _DocColors.border,
          width: 0.75,
        ),
      ),
      child: pw.Text(
        label,
        style: pw.TextStyle(
          font: assets.semiBold,
          fontSize: 8,
          color: active ? PdfColors.white : _DocColors.muted,
        ),
      ),
    );
  }

  pw.Widget _statsKpis(StatisticsReportData data, String occupancyLabel) {
    final occupancyFraction = (data.occupancyPercent / 100).clamp(0.0, 1.0);
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(
          child: _kpiTile(
            label: 'عدد الحجوزات',
            value: '${data.activeBookings}',
            unit: 'حجز',
            dot: _DocColors.teal,
            ltrValue: true,
          ),
        ),
        pw.SizedBox(width: 6),
        pw.Expanded(
          child: _kpiTile(
            label: 'الليالي المحجوزة',
            value: '${data.occupiedNights}',
            unit: 'ليلة',
            dot: _DocColors.emerald,
            ltrValue: true,
          ),
        ),
        pw.SizedBox(width: 6),
        pw.Expanded(
          child: _kpiTile(
            label: 'نسبة الإشغال',
            value: occupancyLabel,
            unit: '%',
            dot: _DocColors.amber,
            ltrValue: true,
            footer: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                pw.SizedBox(height: 4),
                pw.LinearProgressIndicator(
                  value: occupancyFraction,
                  minHeight: 4,
                  backgroundColor: _DocColors.border,
                  valueColor: _DocColors.teal,
                ),
                pw.SizedBox(height: 3),
                _mixedLine(
                  '${data.occupiedNights} ليلة من ${data.period.periodDays} يوماً',
                  pw.TextStyle(
                    font: assets.regular,
                    fontSize: 7,
                    color: _DocColors.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
        pw.SizedBox(width: 6),
        pw.Expanded(
          child: _kpiTile(
            label: 'متوسط قيمة الحجز',
            value: _money(data.averageBookingValue),
            unit: '',
            dot: _DocColors.teal,
          ),
        ),
      ],
    );
  }

  pw.Widget _monthlyChart(StatisticsReportData data) {
    final maxValue = data.monthlyReceived
        .map((m) => m.received)
        .fold<double>(0, (a, b) => a > b ? a : b);
    const chartHeight = 108.0;
    StatisticsMonthBucket? peak;
    for (final month in data.monthlyReceived) {
      if (peak == null || month.received > peak.received) peak = month;
    }
    return _titledCard(
      'المقبوض الشهري',
      pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.SizedBox(
            height: chartHeight + 28,
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                for (final month in data.monthlyReceived)
                  pw.Expanded(
                    child: pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 4),
                      child: pw.Column(
                        mainAxisAlignment: pw.MainAxisAlignment.end,
                        children: [
                          _ltr(
                            _money(month.received, withCurrency: false),
                            pw.TextStyle(
                              font: assets.semiBold,
                              fontSize: 7,
                              color: _DocColors.ink,
                            ),
                          ),
                          pw.SizedBox(height: 3),
                          pw.Container(
                            height: maxValue <= 0
                                ? 4
                                : (chartHeight * (month.received / maxValue))
                                    .clamp(4, chartHeight),
                            decoration: pw.BoxDecoration(
                              color: month.received == maxValue
                                  ? _DocColors.teal
                                  : _DocColors.emerald,
                              borderRadius: const pw.BorderRadius.vertical(
                                top: pw.Radius.circular(3),
                              ),
                            ),
                          ),
                          pw.SizedBox(height: 4),
                          pw.Text(
                            _shortMonthLabel(month),
                            style: pw.TextStyle(
                              font: assets.medium,
                              fontSize: 7.5,
                              color: _DocColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          pw.SizedBox(height: 6),
          if (peak != null)
            _mixedLine(
              'أعلى مقبوض في ${peak.label}: ${_money(peak.received)}',
              pw.TextStyle(
                font: assets.medium,
                fontSize: 8,
                color: _DocColors.teal,
              ),
            ),
        ],
      ),
    );
  }

  pw.Widget _cancellationsCard(StatisticsReportData data) {
    final rate = formatStatisticsFractionPercent(data.cancellationRate);
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        color: _DocColors.depositBg,
        borderRadius: pw.BorderRadius.circular(8),
        border: pw.Border.all(color: _DocColors.depositBorder, width: 0.9),
      ),
      child: _mixedLine(
        'عدد الإلغاءات: ${data.cancelledCount} حجز | نسبة الإلغاء: $rate | القيمة المفقودة التقديرية: ${_money(data.lostValue)}',
        pw.TextStyle(
          font: assets.semiBold,
          fontSize: 9,
          color: _DocColors.depositInk,
        ),
      ),
    );
  }

  pw.Widget _topRentersTable(StatisticsReportData data) {
    final maxAmount = data.topRenters
        .map((r) => r.totalRent)
        .fold<double>(0, (a, b) => a > b ? a : b);
    return _card(
      child: pw.Column(
        children: [
          for (var i = 0; i < data.topRenters.length; i++) ...[
            if (i > 0) pw.SizedBox(height: 8),
            _renterRow(data.topRenters[i], i + 1, maxAmount),
          ],
        ],
      ),
    );
  }

  pw.Widget _renterRow(
    StatisticsTopRenter renter,
    int rank,
    double maxAmount,
  ) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Row(
          children: [
            pw.Container(
              width: 18,
              height: 18,
              alignment: pw.Alignment.center,
              decoration: pw.BoxDecoration(
                color: _DocColors.tint,
                borderRadius: pw.BorderRadius.circular(9),
              ),
              child: _ltr(
                '$rank',
                pw.TextStyle(
                  font: assets.bold,
                  fontSize: 8,
                  color: _DocColors.teal,
                ),
              ),
            ),
            pw.SizedBox(width: 8),
            pw.Expanded(
              child: pw.Text(
                renter.name,
                style: pw.TextStyle(
                  font: assets.semiBold,
                  fontSize: 9.5,
                  color: _DocColors.ink,
                ),
              ),
            ),
            _mixedLine(
              '${renter.bookingCount} حجوزات',
              pw.TextStyle(
                font: assets.medium,
                fontSize: 8,
                color: _DocColors.muted,
              ),
            ),
            pw.SizedBox(width: 8),
            _mixedLine(
              '${renter.nights} ليلة',
              pw.TextStyle(
                font: assets.medium,
                fontSize: 8,
                color: _DocColors.muted,
              ),
            ),
            pw.SizedBox(width: 8),
            _ltr(
              formatStatisticsFractionPercent(renter.share),
              pw.TextStyle(
                font: assets.semiBold,
                fontSize: 8,
                color: _DocColors.muted,
              ),
            ),
            pw.SizedBox(width: 8),
            _moneyText(
              renter.totalRent,
              color: _DocColors.ink,
              bold: true,
              size: 9,
            ),
          ],
        ),
        pw.SizedBox(height: 4),
        _bar(maxAmount <= 0 ? 0 : renter.totalRent / maxAmount, _DocColors.teal),
      ],
    );
  }

  pw.Widget _insightsBox(List<String> insights) {
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        color: _DocColors.tint,
        borderRadius: pw.BorderRadius.circular(8),
        border: pw.Border.all(color: _DocColors.border, width: 0.75),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Text(
            'ملاحظات الأداء',
            style: pw.TextStyle(
              font: assets.bold,
              fontSize: 11,
              color: _DocColors.teal,
            ),
          ),
          pw.SizedBox(height: 6),
          for (final insight in insights)
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 4),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Container(
                    width: 5,
                    height: 5,
                    margin: const pw.EdgeInsets.only(top: 4, left: 6),
                    decoration: const pw.BoxDecoration(
                      color: _DocColors.amber,
                      shape: pw.BoxShape.circle,
                    ),
                  ),
                  pw.Expanded(
                    child: _mixedLine(
                      insight,
                      pw.TextStyle(
                        font: assets.regular,
                        fontSize: 8.5,
                        color: _DocColors.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  pw.Widget _dataTable({
    required List<String> headers,
    required List<List<_TableCell>> rows,
    required List<_TableCell> totals,
  }) {
    pw.Widget cell(
      _TableCell data, {
      required bool header,
      required bool total,
      required PdfColor bg,
    }) {
      final style = pw.TextStyle(
        font: header || total ? assets.bold : assets.medium,
        fontSize: 8.5,
        color: header ? PdfColors.white : _DocColors.ink,
      );
      pw.Widget child;
      if (data.chipLabel != null) {
        child = _chip(
          data.chipLabel!,
          bg: data.chipSuccess ? _DocColors.successBg : _DocColors.dangerBg,
          fg: data.chipSuccess ? _DocColors.successInk : _DocColors.dangerInk,
        );
      } else if (data.ltr) {
        child = _ltr(data.text, style);
      } else {
        child = pw.Text(data.text, style: style);
      }
      return pw.Container(
        color: bg,
        padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
        alignment: pw.Alignment.centerRight,
        child: child,
      );
    }

    return pw.Table(
      border: const pw.TableBorder(
        horizontalInside: pw.BorderSide(color: _DocColors.border, width: 0.5),
        bottom: pw.BorderSide(color: _DocColors.border, width: 0.5),
      ),
      children: [
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: _DocColors.teal),
          children: [
            for (final header in headers)
              cell(
                _TableCell.text(header),
                header: true,
                total: false,
                bg: _DocColors.teal,
              ),
          ],
        ),
        for (var i = 0; i < rows.length; i++)
          pw.TableRow(
            children: [
              for (final item in rows[i])
                cell(
                  item,
                  header: false,
                  total: false,
                  bg: i.isOdd ? _DocColors.card : PdfColors.white,
                ),
            ],
          ),
        pw.TableRow(
          decoration: const pw.BoxDecoration(
            color: _DocColors.tint,
            border: pw.Border(
              top: pw.BorderSide(color: _DocColors.teal, width: 1.25),
            ),
          ),
          children: [
            for (final item in totals)
              cell(item, header: false, total: true, bg: _DocColors.tint),
          ],
        ),
      ],
    );
  }

  pw.Widget _kpiTile({
    required String label,
    required String value,
    required String unit,
    required PdfColor dot,
    bool ltrValue = true,
    pw.Widget? footer,
  }) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        borderRadius: pw.BorderRadius.circular(6),
        border: pw.Border.all(color: _DocColors.border, width: 0.75),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            children: [
              pw.Container(
                width: 5,
                height: 5,
                decoration: pw.BoxDecoration(
                  color: dot,
                  shape: pw.BoxShape.circle,
                ),
              ),
              pw.SizedBox(width: 4),
              pw.Expanded(
                child: pw.Text(
                  label,
                  style: pw.TextStyle(
                    font: assets.medium,
                    fontSize: 8,
                    color: _DocColors.muted,
                  ),
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 4),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              if (ltrValue)
                _ltr(
                  value,
                  pw.TextStyle(
                    font: assets.bold,
                    fontSize: 13.5,
                    color: _DocColors.ink,
                  ),
                )
              else
                pw.Text(
                  value,
                  style: pw.TextStyle(
                    font: assets.bold,
                    fontSize: 13.5,
                    color: _DocColors.ink,
                  ),
                ),
              if (unit.isNotEmpty) ...[
                pw.SizedBox(width: 3),
                pw.Text(
                  unit,
                  style: pw.TextStyle(
                    font: assets.medium,
                    fontSize: 8,
                    color: _DocColors.muted,
                  ),
                ),
              ],
            ],
          ),
          if (footer != null) footer,
        ],
      ),
    );
  }

  pw.Widget _card({required pw.Widget child}) {
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        borderRadius: pw.BorderRadius.circular(8),
        border: pw.Border.all(color: _DocColors.border, width: 0.75),
      ),
      child: child,
    );
  }

  pw.Widget _titledCard(String title, pw.Widget child) {
    return _card(
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Text(
            title,
            style: pw.TextStyle(
              font: assets.bold,
              fontSize: 11,
              color: _DocColors.teal,
            ),
          ),
          pw.SizedBox(height: 8),
          child,
        ],
      ),
    );
  }

  pw.Widget _sectionTitle(String title) {
    return pw.Text(
      title,
      style: pw.TextStyle(
        font: assets.bold,
        fontSize: 12,
        color: _DocColors.ink,
      ),
    );
  }

  pw.Widget _kvRow(String label, String value, {bool ltrValue = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 3),
      child: pw.Row(
        children: [
          pw.SizedBox(
            width: 92,
            child: pw.Text(
              label,
              style: pw.TextStyle(
                font: assets.medium,
                fontSize: 8.5,
                color: _DocColors.muted,
              ),
            ),
          ),
          pw.Expanded(
            child: ltrValue
                ? _ltr(
                    value,
                    pw.TextStyle(
                      font: assets.semiBold,
                      fontSize: 9.5,
                      color: _DocColors.ink,
                    ),
                  )
                : _mixedLine(
                    value,
                    pw.TextStyle(
                      font: assets.semiBold,
                      fontSize: 9.5,
                      color: _DocColors.ink,
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  pw.Widget _chip(String text, {required PdfColor bg, required PdfColor fg}) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: pw.BoxDecoration(
        color: bg,
        borderRadius: pw.BorderRadius.circular(10),
      ),
      child: pw.Text(
        text,
        style: pw.TextStyle(font: assets.semiBold, fontSize: 8, color: fg),
      ),
    );
  }

  pw.Widget _mutedLine(String text) {
    return pw.Text(
      text,
      style: pw.TextStyle(
        font: assets.regular,
        fontSize: 8.5,
        color: _DocColors.muted,
      ),
    );
  }

  pw.Widget _emptyCard() {
    return _card(child: _mutedLine(financialReportEmptyNote));
  }

  /// Horizontal fill using flex containers only. No transforms.
  pw.Widget _bar(double fraction, PdfColor color) {
    final filled = (fraction.clamp(0.0, 1.0) * 1000).round().clamp(0, 1000);
    final rest = 1000 - filled;
    return pw.Container(
      height: 6,
      decoration: pw.BoxDecoration(
        color: _DocColors.card,
        borderRadius: pw.BorderRadius.circular(3),
      ),
      child: pw.Row(
        children: [
          if (filled > 0)
            pw.Expanded(
              flex: filled,
              child: pw.Container(
                decoration: pw.BoxDecoration(
                  color: color,
                  borderRadius: pw.BorderRadius.circular(3),
                ),
              ),
            ),
          if (rest > 0) pw.Expanded(flex: rest, child: pw.SizedBox()),
        ],
      ),
    );
  }

  pw.Widget _moneyText(
    num amount, {
    required PdfColor color,
    required bool bold,
    required double size,
  }) {
    return _ltr(
      _money(amount),
      pw.TextStyle(
        font: bold ? assets.bold : assets.medium,
        fontSize: size,
        color: color,
      ),
    );
  }

  pw.Widget _ltr(String text, pw.TextStyle style) {
    return pw.Directionality(
      textDirection: pw.TextDirection.ltr,
      child: pw.Text(text, style: style),
    );
  }

  /// Keeps digit runs LTR while leaving Arabic in the surrounding RTL flow.
  pw.Widget _mixedLine(String text, pw.TextStyle style) {
    final matches = RegExp(r'[0-9][0-9,.\-/%]*').allMatches(text).toList();
    if (matches.isEmpty) {
      return pw.Text(text, style: style);
    }
    final children = <pw.Widget>[];
    var cursor = 0;
    for (final match in matches) {
      if (match.start > cursor) {
        children.add(pw.Text(text.substring(cursor, match.start), style: style));
      }
      children.add(_ltr(match.group(0)!, style));
      cursor = match.end;
    }
    if (cursor < text.length) {
      children.add(pw.Text(text.substring(cursor), style: style));
    }
    return pw.Wrap(
      crossAxisAlignment: pw.WrapCrossAlignment.center,
      children: children,
    );
  }
}

String _money(num value, {bool withCurrency = true}) {
  return Money.format(value, withCurrency: withCurrency);
}

String _nightsLabel(int nights) {
  if (nights == 1) return 'ليلة واحدة';
  if (nights == 2) return 'ليلتان';
  return '$nights ليالٍ';
}

String _shortMonthLabel(StatisticsMonthBucket month) {
  final label = month.label.trim();
  final space = label.indexOf(' ');
  if (space <= 0) return label;
  return label.substring(0, space);
}

String _formatPercentPoints(double value) {
  final rounded = (value * 10).round() / 10;
  if (rounded == rounded.roundToDouble()) {
    return '${rounded.toStringAsFixed(0)}%';
  }
  return '${rounded.toStringAsFixed(1)}%';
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

String _paymentMethodLabel(String method) {
  switch (method) {
    case 'cash':
      return 'نقدي';
    case 'transfer':
      return 'تحويل بنكي';
    case 'card':
      return 'بطاقة';
    default:
      return method;
  }
}

String _todayLabel() {
  final now = DateTime.now();
  final month = now.month.toString().padLeft(2, '0');
  final day = now.day.toString().padLeft(2, '0');
  return '${now.year}-$month-$day';
}

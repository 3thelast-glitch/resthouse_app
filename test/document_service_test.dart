import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resthouse_app/services/document_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<ByteData> font(String path) async {
    final bytes = await File(path).readAsBytes();
    return ByteData.sublistView(Uint8List.fromList(bytes));
  }

  test('booking confirmation PDF starts with %PDF and is larger than 5KB', () async {
    final bytes = await DocumentService.buildBookingConfirmation(
      const BookingConfirmationData(
        renterName: 'نورة القحطاني',
        renterPhone: '050 123 4567',
        checkInGregorian: '2026-06-13',
        checkInHijri: '٢٧ ذو الحجة ١٤٤٧',
        checkOutGregorian: '2026-06-15',
        checkOutHijri: '٢٩ ذو الحجة ١٤٤٧',
        nights: 2,
        total: 1500,
        paid: 500,
        remaining: 1000,
        depositHeld: 300,
        depositStatus: 'محتجز',
        bookingStatus: 'مؤكد',
      ),
      regularFont: await font('assets/fonts/IBMPlexSansArabic-Regular.ttf'),
      boldFont: await font('assets/fonts/IBMPlexSansArabic-Bold.ttf'),
    );
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    expect(bytes.length, greaterThan(5 * 1024));
  });

  test('payment receipt PDF starts with %PDF and is larger than 5KB', () async {
    final bytes = await DocumentService.buildPaymentReceipt(
      const PaymentReceiptData(
        amount: 500,
        date: '2026-06-13',
        renterName: 'نورة القحطاني',
        checkInGregorian: '2026-06-13',
        checkOutGregorian: '2026-06-15',
        remainingAfter: 1000,
      ),
      regularFont: await font('assets/fonts/IBMPlexSansArabic-Regular.ttf'),
      boldFont: await font('assets/fonts/IBMPlexSansArabic-Bold.ttf'),
    );
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    expect(bytes.length, greaterThan(5 * 1024));
  });

  test('financial report PDF is valid for a seeded period', () async {
    final data = FinancialReportData.fromPeriod(
      bookings: [
        {
          'id': 1,
          'phone': '0500000001',
          'status': 'confirmed',
          'start_date': '2026-06-10',
          'end_date': '2026-06-12',
          'total_price': 1500,
          'security_deposit': 300,
          'deposit_status': 'pending',
        },
        {
          'id': 2,
          'phone': '0500000002',
          'status': 'pending',
          'start_date': '2026-06-20',
          'end_date': '2026-06-21',
          'total_price': 800,
          'security_deposit': 0,
          'deposit_status': 'pending',
        },
      ],
      expenses: [
        {
          'amount': 120,
          'date': '2026-06-11',
          'category': 'صيانة',
        },
        {
          'amount': 80,
          'date': '2026-06-18',
          'category': 'فواتير كهرباء وماء',
        },
      ],
      payments: [
        {
          'booking_id': 1,
          'amount': 500,
          'paid_at': '2026-06-10',
          'status': 'confirmed',
        },
        {
          'booking_id': 2,
          'amount': 200,
          'paid_at': '2026-06-20',
          'status': 'confirmed',
        },
      ],
      refunds: [
        {
          'booking_id': 1,
          'amount': 50,
          'refunded_at': '2026-06-13',
        },
      ],
      depositEvents: [
        {
          'booking_id': 1,
          'type': 'collected',
          'amount': 300,
          'event_date': '2026-06-10',
          'voided': 0,
        },
        {
          'booking_id': 1,
          'type': 'deducted',
          'amount': 40,
          'event_date': '2026-06-12',
          'voided': 0,
        },
      ],
      renters: [
        {'phone': '0500000001', 'full_name': 'نورة القحطاني'},
        {'phone': '0500000002', 'full_name': 'سارة العتيبي'},
      ],
      year: 2026,
      months: {6},
      periodLabel: 'يونيو 2026',
      generatedOn: '2026-06-27',
    );

    expect(data.bookings, hasLength(2));
    expect(data.cashMovements, hasLength(3));
    expect(data.expenseCategories, hasLength(2));
    expect(data.bookingsValue, 2300);
    expect(data.totalReceived, 700);
    expect(data.refunds, 50);
    expect(data.netReceived, 650);
    expect(data.expenses, 200);
    expect(data.netCash, 450);
    expect(data.depositsCollected, 300);
    expect(data.depositsDeducted, 40);
    expect(data.depositsStillHeld, 260);
    expect(data.depositsHeld, 260);

    final bytes = await buildFinancialReportPdf(
      data,
      regularFont: await font('assets/fonts/IBMPlexSansArabic-Regular.ttf'),
      boldFont: await font('assets/fonts/IBMPlexSansArabic-Bold.ttf'),
    );
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    expect(bytes.length, greaterThan(8 * 1024));
  });

  test('financial report PDF is valid for an empty period', () async {
    final data = FinancialReportData.fromPeriod(
      bookings: const [],
      expenses: const [],
      payments: const [],
      refunds: const [],
      depositEvents: const [],
      renters: const [],
      year: 2026,
      months: {1},
      periodLabel: 'يناير 2026',
      generatedOn: '2026-06-27',
    );
    expect(data.bookingsValue, 0);
    expect(data.totalReceived, 0);
    expect(data.refunds, 0);
    expect(data.netReceived, 0);
    expect(data.expenses, 0);
    expect(data.netCash, 0);
    expect(data.depositsHeld, 0);
    expect(data.bookings, isEmpty);
    expect(data.cashMovements, isEmpty);
    expect(data.expenseCategories, isEmpty);

    final bytes = await buildFinancialReportPdf(
      data,
      regularFont: await font('assets/fonts/IBMPlexSansArabic-Regular.ttf'),
      boldFont: await font('assets/fonts/IBMPlexSansArabic-Bold.ttf'),
    );
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    expect(bytes.length, greaterThan(8 * 1024));
  });
}

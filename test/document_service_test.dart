import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resthouse_app/services/document_service.dart';
import 'package:resthouse_app/services/statistics_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<ByteData> font(String path) async {
    final bytes = await File(path).readAsBytes();
    return ByteData.sublistView(Uint8List.fromList(bytes));
  }

  Future<ByteData> logo() => font('assets/icon/logo.png');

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
        bookingReference: '12',
        createdOn: '2026-06-01',
      ),
      regularFont: await font('assets/fonts/IBMPlexSansArabic-Regular.ttf'),
      boldFont: await font('assets/fonts/IBMPlexSansArabic-Bold.ttf'),
      logoBytes: await logo(),
    );
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    expect(bytes.length, greaterThan(5 * 1024));
  });

  test('payment receipt PDF starts with %PDF and is larger than 5KB', () async {
    final bytes = await DocumentService.buildPaymentReceipt(
      const PaymentReceiptData(
        amount: 1500,
        date: '2026-06-13',
        renterName: 'نورة القحطاني',
        checkInGregorian: '2026-06-13',
        checkOutGregorian: '2026-06-15',
        remainingAfter: 0,
        bookingReference: '12',
        paymentReference: '4',
        paymentMethod: 'cash',
        renterPhone: '050 123 4567',
      ),
      regularFont: await font('assets/fonts/IBMPlexSansArabic-Regular.ttf'),
      boldFont: await font('assets/fonts/IBMPlexSansArabic-Bold.ttf'),
      logoBytes: await logo(),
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
      logoBytes: await logo(),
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
      logoBytes: await logo(),
    );
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    expect(bytes.length, greaterThan(8 * 1024));
  });

  test('statistics report PDF is valid for a seeded period', () async {
    final data = StatisticsReportData.fromPeriod(
      bookings: [
        {
          'id': 1,
          'phone': '0500000001',
          'status': 'confirmed',
          'start_date': '2026-05-30',
          'end_date': '2026-06-03',
          'total_price': 2000,
        },
      ],
      expenses: [
        {'amount': 100, 'date': '2026-06-02', 'category': 'صيانة'},
      ],
      payments: [
        {
          'booking_id': 1,
          'amount': 800,
          'paid_at': '2026-06-01',
          'status': 'confirmed',
        },
      ],
      refunds: const [],
      depositEvents: [
        {
          'booking_id': 1,
          'type': 'collected',
          'amount': 300,
          'event_date': '2026-05-30',
          'voided': 0,
        },
      ],
      renters: [
        {'phone': '0500000001', 'full_name': 'نورة القحطاني'},
      ],
      year: 2026,
      months: {6},
      generatedOn: '2026-06-27',
    );
    final bytes = await buildStatisticsReportPdf(
      data,
      regularFont: await font('assets/fonts/IBMPlexSansArabic-Regular.ttf'),
      boldFont: await font('assets/fonts/IBMPlexSansArabic-Bold.ttf'),
      logoBytes: await logo(),
    );
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    expect(bytes.length, greaterThan(8 * 1024));
  });

  test(
    'statistics PDF uses fromPeriod fraction rates and occupancy percent',
    () async {
      final bookings = <Map<String, dynamic>>[
        for (var i = 1; i <= 3; i++)
          {
            'id': i,
            'phone': '0500000001',
            'status': 'confirmed',
            'start_date': '2026-06-${i.toString().padLeft(2, '0')}',
            'end_date': '2026-06-${(i + 1).toString().padLeft(2, '0')}',
            'total_price': 1000,
          },
        for (var i = 4; i <= 12; i++)
          {
            'id': i,
            'phone': '05000000${i.toString().padLeft(2, '0')}',
            'status': 'confirmed',
            'start_date': '2026-06-${i.toString().padLeft(2, '0')}',
            'end_date': '2026-06-${(i + 1).toString().padLeft(2, '0')}',
            'total_price': 800,
          },
        {
          'id': 13,
          'phone': '0500000013',
          'status': 'cancelled',
          'start_date': '2026-06-20',
          'end_date': '2026-06-21',
          'total_price': 500,
        },
      ];
      final data = StatisticsReportData.fromPeriod(
        bookings: bookings,
        expenses: [
          {'amount': 100, 'date': '2026-06-02', 'category': 'صيانة'},
        ],
        payments: [
          {
            'booking_id': 1,
            'amount': 400,
            'paid_at': '2026-06-01',
            'status': 'confirmed',
          },
        ],
        refunds: const [],
        depositEvents: const [],
        renters: [
          {'phone': '0500000001', 'full_name': 'نورة القحطاني'},
          for (var i = 4; i <= 12; i++)
            {
              'phone': '05000000${i.toString().padLeft(2, '0')}',
              'full_name': 'مستأجر $i',
            },
          {'phone': '0500000013', 'full_name': 'هند الشمري'},
        ],
        year: 2026,
        months: {6},
        generatedOn: '2026-06-27',
      );

      // fromPeriod stores cancellation and top-renter share as 0–1 fractions.
      expect(data.activeBookings, 12);
      expect(data.cancelledCount, 1);
      expect(data.cancellationRate, closeTo(1 / 13, 0.0001));
      expect(data.cancellationRate, lessThan(1));
      expect(data.topRenters.first.share, closeTo(0.25, 0.0001));
      expect(data.topRenters.first.share, lessThanOrEqualTo(1));
      expect(data.occupancyPercent, closeTo(data.occupiedNights / 30 * 100, 0.001));
      // Layout occupancy bar is fed the fraction occupancyPercent / 100.
      expect(data.occupancyPercent / 100, closeTo(data.occupiedNights / 30, 0.0001));
      expect(data.occupancyPercent / 100, lessThanOrEqualTo(1));
      expect(
        formatStatisticsFractionPercent(data.cancellationRate),
        '7.7%',
      );
      expect(
        formatStatisticsFractionPercent(data.topRenters.first.share),
        '25%',
      );
      expect(
        formatStatisticsOccupancyPercent(data.occupancyPercent),
        formatStatisticsFractionPercent(data.occupancyPercent / 100),
      );

      final bytes = await buildStatisticsReportPdf(
        data,
        regularFont: await font('assets/fonts/IBMPlexSansArabic-Regular.ttf'),
        boldFont: await font('assets/fonts/IBMPlexSansArabic-Bold.ttf'),
        logoBytes: await logo(),
      );
      expect(String.fromCharCodes(bytes.take(4)), '%PDF');
      expect(bytes.length, greaterThan(8 * 1024));
    },
  );
}

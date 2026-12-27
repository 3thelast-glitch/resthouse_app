import 'package:flutter_test/flutter_test.dart';
import 'package:resthouse_app/services/statistics_service.dart';

void main() {
  test('clips occupied nights that cross the period boundary', () {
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
      expenses: const [],
      payments: const [],
      refunds: const [],
      depositEvents: const [],
      renters: [
        {'phone': '0500000001', 'full_name': 'نورة القحطاني'},
      ],
      year: 2026,
      months: {6},
      generatedOn: '2026-06-27',
    );

    // Stay nights: 30 May, 31 May, 1 Jun, 2 Jun. June clip keeps 1 and 2 Jun.
    expect(data.occupiedNights, 2);
    expect(data.period.periodDays, 30);
    expect(data.activeBookings, 1);
    expect(data.occupancyPercent, closeTo(2 / 30 * 100, 0.001));
    expect(data.period.presetLabel, 'شهر');
  });

  test('occupancy uses clipped nights over period days and caps at 100', () {
    final data = StatisticsReportData.fromPeriod(
      bookings: [
        {
          'id': 1,
          'phone': '0500000001',
          'status': 'confirmed',
          'start_date': '2026-06-01',
          'end_date': '2026-06-11',
          'total_price': 1000,
        },
      ],
      expenses: const [],
      payments: const [],
      refunds: const [],
      depositEvents: const [],
      renters: const [],
      year: 2026,
      months: {6},
    );
    expect(data.occupiedNights, 10);
    expect(data.occupancyPercent, closeTo(10 / 30 * 100, 0.001));
    expect(data.averageBookingValue, 1000);

    final capped = StatisticsReportData.fromPeriod(
      bookings: [
        {
          'id': 1,
          'phone': '0500000001',
          'status': 'confirmed',
          'start_date': '2026-02-01',
          'end_date': '2026-03-01',
          'total_price': 1000,
        },
        {
          'id': 2,
          'phone': '0500000002',
          'status': 'confirmed',
          'start_date': '2026-02-01',
          'end_date': '2026-03-01',
          'total_price': 1000,
        },
      ],
      expenses: const [],
      payments: const [],
      refunds: const [],
      depositEvents: const [],
      renters: const [],
      year: 2026,
      months: {2},
    );
    expect(capped.occupiedNights, 56);
    expect(capped.occupancyPercent, 100);
  });

  test('monthly received buckets subtract refunds and stay inside the period', () {
    final data = StatisticsReportData.fromPeriod(
      bookings: [
        {
          'id': 1,
          'phone': '0500000001',
          'status': 'confirmed',
          'start_date': '2026-06-10',
          'end_date': '2026-06-12',
          'total_price': 1500,
        },
      ],
      expenses: const [],
      payments: [
        {
          'booking_id': 1,
          'amount': 500,
          'paid_at': '2026-06-10',
          'status': 'confirmed',
        },
        {
          'booking_id': 1,
          'amount': 200,
          'paid_at': '2026-07-01',
          'status': 'confirmed',
        },
        {
          'booking_id': 1,
          'amount': 90,
          'paid_at': '2026-06-11',
          'status': 'voided',
        },
      ],
      refunds: [
        {
          'booking_id': 1,
          'amount': 50,
          'refunded_at': '2026-06-13',
        },
      ],
      depositEvents: const [],
      renters: const [],
      year: 2026,
      months: {6, 7},
    );

    expect(data.monthlyReceived, hasLength(2));
    expect(data.monthlyReceived[0].key, '2026-06');
    expect(data.monthlyReceived[0].received, 450);
    expect(data.monthlyReceived[1].key, '2026-07');
    expect(data.monthlyReceived[1].received, 200);
    expect(data.period.presetLabel, isNull);
  });

  test('top renters order by booking count then total rent', () {
    final data = StatisticsReportData.fromPeriod(
      bookings: [
        {
          'id': 1,
          'phone': '0500000001',
          'status': 'confirmed',
          'start_date': '2026-06-01',
          'end_date': '2026-06-02',
          'total_price': 400,
        },
        {
          'id': 2,
          'phone': '0500000001',
          'status': 'confirmed',
          'start_date': '2026-06-03',
          'end_date': '2026-06-04',
          'total_price': 400,
        },
        {
          'id': 3,
          'phone': '0500000002',
          'status': 'confirmed',
          'start_date': '2026-06-05',
          'end_date': '2026-06-07',
          'total_price': 900,
        },
        {
          'id': 4,
          'phone': '0500000003',
          'status': 'confirmed',
          'start_date': '2026-06-08',
          'end_date': '2026-06-09',
          'total_price': 700,
        },
        {
          'id': 5,
          'phone': '0500000002',
          'status': 'cancelled',
          'start_date': '2026-06-10',
          'end_date': '2026-06-11',
          'total_price': 300,
        },
      ],
      expenses: const [],
      payments: const [],
      refunds: const [],
      depositEvents: const [],
      renters: [
        {'phone': '0500000001', 'full_name': 'نورة'},
        {'phone': '0500000002', 'full_name': 'سارة'},
        {'phone': '0500000003', 'full_name': 'هند'},
      ],
      year: 2026,
      months: {6},
    );

    expect(data.activeBookings, 4);
    expect(data.topRenters, hasLength(3));
    expect(data.topRenters[0].name, 'نورة');
    expect(data.topRenters[0].bookingCount, 2);
    expect(data.topRenters[0].totalRent, 800);
    expect(data.topRenters[1].name, 'سارة');
    expect(data.topRenters[1].bookingCount, 1);
    expect(data.topRenters[1].totalRent, 900);
    expect(data.topRenters[2].name, 'هند');
    expect(data.cancelledCount, 1);
    expect(data.cancellationRate, closeTo(1 / 5, 0.0001));
    expect(data.lostValue, 300);
  });

  test('full-year preset is سنة and monthly buckets cap at the last 12', () {
    final period = StatisticsPeriod(
      year: 2026,
      months: {1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12},
    );
    expect(period.presetLabel, 'سنة');
    expect(period.periodDays, 365);

    final three = StatisticsPeriod(year: 2026, months: {4, 5, 6});
    expect(three.presetLabel, '3 أشهر');
    final six = StatisticsPeriod(year: 2026, months: {1, 2, 3, 4, 5, 6});
    expect(six.presetLabel, '6 أشهر');
  });
}

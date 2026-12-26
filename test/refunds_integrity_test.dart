import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:resthouse_app/database_helper.dart';
import 'package:resthouse_app/services/financial_summary_service.dart';

void main() {
  final helper = DatabaseHelper.instance;
  late Directory directory;
  late int bookingId;
  late int paymentId;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('resthouse_refunds_');
    await helper.configureDatabasePathForTesting(
      path.join(directory.path, 'test.db'),
    );
    await helper.insertRenter({
      'phone': '0500000000',
      'full_name': 'عميل اختبار',
    });
    bookingId = await helper.insertBooking({
      'phone': '0500000000',
      'start_date': '2026-09-10',
      'end_date': '2026-09-11',
      'total_price': 1000,
    });
    paymentId = await helper.insertPayment({
      'booking_id': bookingId,
      'amount': 800,
      'paid_at': '2026-09-10',
    });
  });

  tearDown(() async {
    await helper.clearTestingDatabase();
    await directory.delete(recursive: true);
  });

  Map<String, dynamic> clone(Map<String, dynamic> value) =>
      jsonDecode(jsonEncode(value)) as Map<String, dynamic>;

  test('partial and full refunds reduce net received and raise remaining', () async {
    await helper.insertRefund({
      'booking_id': bookingId,
      'payment_id': paymentId,
      'amount': 200,
      'refunded_at': '2026-09-11',
      'reason': 'تعديل جزئي',
    });
    var summary = await helper.queryPaymentSummary(bookingId);
    expect(summary['grossPaid'], 800);
    expect(summary['refunded'], 200);
    expect(summary['paid'], 600);
    expect(summary['remaining'], 400);

    await helper.insertRefund({
      'booking_id': bookingId,
      'amount': 600,
      'refunded_at': '2026-09-12',
      'reason': 'استرداد الباقي',
    });
    summary = await helper.queryPaymentSummary(bookingId);
    expect(summary['refunded'], 800);
    expect(summary['paid'], 0);
    expect(summary['remaining'], 1000);
    expect(await helper.queryRefundsForBooking(bookingId), hasLength(2));

    final events = await helper.queryRecentAuditEvents();
    expect(events.where((event) => event['entity_type'] == 'refund'), hasLength(2));
  });

  test('cumulative refunds cannot exceed confirmed payments', () async {
    await helper.insertRefund({
      'booking_id': bookingId,
      'amount': 500,
      'refunded_at': '2026-09-11',
      'reason': 'جزء',
    });
    await expectLater(
      helper.insertRefund({
        'booking_id': bookingId,
        'amount': 300.01,
        'refunded_at': '2026-09-11',
        'reason': 'زيادة',
      }),
      throwsArgumentError,
    );
    expect(await helper.queryAllRefunds(), hasLength(1));
  });

  test('refund in a later month splits received from the payment month', () async {
    await helper.insertRefund({
      'booking_id': bookingId,
      'amount': 150,
      'refunded_at': '2026-10-02',
      'reason': 'استرداد لاحق',
    });
    final bookings = await helper.queryAllBookings();
    final payments = await helper.queryAllPayments();
    final refunds = await helper.queryAllRefunds();

    final september = FinancialSummaryService.calculate(
      bookings: bookings,
      payments: payments,
      refunds: refunds,
      expenses: const [],
      year: 2026,
      months: {9},
    );
    expect(september.grossReceived, 800);
    expect(september.refundsTotal, 0);
    expect(september.netReceived, 800);

    final october = FinancialSummaryService.calculate(
      bookings: bookings,
      payments: payments,
      refunds: refunds,
      expenses: const [],
      year: 2026,
      months: {10},
    );
    expect(october.grossReceived, 0);
    expect(october.refundsTotal, 150);
    expect(october.netReceived, -150);
  });

  test('cancelling a booking does not create a refund; explicit refund lowers net', () async {
    final booking = Map<String, dynamic>.from(
      (await helper.queryAllBookings()).single,
    );
    await helper.updateBooking({
      ...booking,
      'status': DatabaseHelper.statusCancelled,
    });
    expect(await helper.queryAllRefunds(), isEmpty);

    var summary = FinancialSummaryService.calculate(
      bookings: await helper.queryAllBookings(),
      payments: await helper.queryAllPayments(),
      refunds: await helper.queryAllRefunds(),
      expenses: [
        {'amount': 50, 'date': '2026-09-10'},
      ],
    );
    expect(summary.netReceived, 800);
    expect(summary.netCash, 750);

    await helper.insertRefund({
      'booking_id': bookingId,
      'amount': 800,
      'refunded_at': '2026-09-12',
      'reason': 'إلغاء مع استرداد صريح',
    });
    summary = FinancialSummaryService.calculate(
      bookings: await helper.queryAllBookings(),
      payments: await helper.queryAllPayments(),
      refunds: await helper.queryAllRefunds(),
      expenses: [
        {'amount': 50, 'date': '2026-09-10'},
      ],
    );
    expect(summary.grossReceived, 800);
    expect(summary.refundsTotal, 800);
    expect(summary.netReceived, 0);
    expect(summary.netCash, -50);
    expect(summary.bookingsValue, 0);
  });

  test('refunds round-trip through current backup export and restore', () async {
    await helper.insertRefund({
      'booking_id': bookingId,
      'payment_id': paymentId,
      'amount': 125.50,
      'refunded_at': '2026-09-11',
      'reason': 'فرق سعر',
    });
    final backup = await helper.exportBackupData();
    expect(backup['schemaVersion'], 4);
    expect(
      (backup['data'] as Map)[DatabaseHelper.tableDepositEvents],
      isA<List>(),
    );
    expect((backup['data'] as Map)[DatabaseHelper.tableRefunds], hasLength(1));

    await helper.clearLocalData();
    expect(await helper.queryAllRefunds(), isEmpty);
    await helper.restoreBackupData(backup);
    final restored = await helper.queryAllRefunds();
    expect(restored, hasLength(1));
    expect(restored.single['amount'], 125.50);
    expect(restored.single['reason'], 'فرق سعر');
    expect(restored.single['payment_id'], paymentId);
  });

  test('v1 backup restores with zero refunds', () async {
    await helper.insertRefund({
      'booking_id': bookingId,
      'amount': 100,
      'refunded_at': '2026-09-11',
      'reason': 'سيُحذف عند استعادة v1',
    });
    final current = await helper.exportBackupData();
    final v1 = {
      'app': 'resthouse_app',
      'schemaVersion': DatabaseHelper.backupSchemaVersionV1,
      'data': {
        DatabaseHelper.tableRenters:
            (current['data'] as Map)[DatabaseHelper.tableRenters],
        DatabaseHelper.tableBookings:
            (current['data'] as Map)[DatabaseHelper.tableBookings],
        DatabaseHelper.tableExpenses:
            (current['data'] as Map)[DatabaseHelper.tableExpenses],
        DatabaseHelper.tablePayments:
            (current['data'] as Map)[DatabaseHelper.tablePayments],
      },
    };

    await helper.restoreBackupData(v1);
    expect(await helper.queryAllRefunds(), isEmpty);
    expect(await helper.queryAllPayments(), hasLength(1));
    expect(await helper.queryAllBookings(), hasLength(1));
  });

  test('v2 backup restores with zero refunds', () async {
    await helper.insertRefund({
      'booking_id': bookingId,
      'amount': 100,
      'refunded_at': '2026-09-11',
      'reason': 'سيُحذف عند استعادة v2',
    });
    final current = await helper.exportBackupData();
    final v2 = clone(current);
    v2['schemaVersion'] = DatabaseHelper.backupSchemaVersionV2;
    (v2['data'] as Map).remove(DatabaseHelper.tableRefunds);

    await helper.restoreBackupData(v2);
    expect(await helper.queryAllRefunds(), isEmpty);
    expect(await helper.queryAllPayments(), hasLength(1));
    expect(await helper.queryAllBookings(), hasLength(1));
  });

  test('v3 backup missing refunds section is rejected', () async {
    final original = await helper.exportBackupData();
    final incomplete = clone(original);
    (incomplete['data'] as Map).remove(DatabaseHelper.tableRefunds);
    await expectLater(
      helper.restoreBackupData(incomplete),
      throwsA(isA<FormatException>()),
    );
    expect(await helper.queryAllPayments(), hasLength(1));
  });

  test('schema v8 upgrades to v9 without dropping payments', () async {
    final databasePath = await helper.getDatabasePath();
    await helper.closeDatabase();
    await databaseFactory.deleteDatabase(databasePath);
    final legacy = await openDatabase(
      databasePath,
      version: 8,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE renters (
            phone TEXT PRIMARY KEY NOT NULL,
            full_name TEXT NOT NULL,
            notes TEXT,
            rating INTEGER NOT NULL DEFAULT 0,
            rental_count INTEGER NOT NULL DEFAULT 0,
            is_demo INTEGER NOT NULL DEFAULT 0
          )
        ''');
        await db.execute('''
          CREATE TABLE bookings (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            phone TEXT NOT NULL,
            start_date TEXT NOT NULL,
            end_date TEXT NOT NULL,
            total_price REAL NOT NULL,
            security_deposit REAL NOT NULL DEFAULT 0.0,
            status TEXT NOT NULL DEFAULT 'confirmed',
            deposit_status TEXT NOT NULL DEFAULT 'pending',
            is_demo INTEGER NOT NULL DEFAULT 0
          )
        ''');
        await db.execute('''
          CREATE TABLE expenses (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            description TEXT,
            amount REAL NOT NULL,
            date TEXT NOT NULL,
            category TEXT NOT NULL DEFAULT 'مصاريف تشغيلية أخرى',
            is_demo INTEGER NOT NULL DEFAULT 0
          )
        ''');
        await db.execute('''
          CREATE TABLE payments (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            booking_id INTEGER NOT NULL,
            amount REAL NOT NULL,
            paid_at TEXT NOT NULL,
            method TEXT NOT NULL DEFAULT 'cash',
            note TEXT,
            status TEXT NOT NULL DEFAULT 'confirmed',
            voided_at TEXT,
            void_reason TEXT,
            is_demo INTEGER NOT NULL DEFAULT 0
          )
        ''');
        await db.execute('''
          CREATE TABLE audit_events (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            entity_type TEXT NOT NULL,
            entity_id TEXT NOT NULL,
            action TEXT NOT NULL,
            details TEXT,
            created_at TEXT NOT NULL
          )
        ''');
      },
    );
    await legacy.insert('renters', {
      'phone': '0500000000',
      'full_name': 'عميل قديم',
    });
    await legacy.insert('bookings', {
      'phone': '0500000000',
      'start_date': '2026-09-10',
      'end_date': '2026-09-11',
      'total_price': 1000,
    });
    await legacy.insert('payments', {
      'booking_id': 1,
      'amount': 400,
      'paid_at': '2026-09-10',
    });
    await legacy.close();

    expect(await helper.queryAllPayments(), hasLength(1));
    expect(await helper.queryAllRefunds(), isEmpty);
    await helper.insertRefund({
      'booking_id': 1,
      'amount': 50,
      'refunded_at': '2026-09-11',
      'reason': 'بعد الترقية',
    });
    expect(await helper.queryAllRefunds(), hasLength(1));
  });

  test('future refund date and missing reason are rejected', () async {
    await expectLater(
      helper.insertRefund({
        'booking_id': bookingId,
        'amount': 50,
        'refunded_at': '2099-01-01',
        'reason': 'مستقبل',
      }),
      throwsArgumentError,
    );
    await expectLater(
      helper.insertRefund({
        'booking_id': bookingId,
        'amount': 50,
        'refunded_at': '2026-09-11',
        'reason': '  ',
      }),
      throwsArgumentError,
    );
    expect(await helper.queryAllRefunds(), isEmpty);
  });
}

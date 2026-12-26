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

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('resthouse_deposit_');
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
      'security_deposit': 300,
    });
  });

  tearDown(() async {
    await helper.clearTestingDatabase();
    await directory.delete(recursive: true);
  });

  Map<String, dynamic> clone(Map<String, dynamic> value) =>
      jsonDecode(jsonEncode(value)) as Map<String, dynamic>;

  Map<String, dynamic> withoutBackupCreated(Map<String, dynamic> backup) {
    final copy = clone(backup);
    final data = copy['data'] as Map<String, dynamic>;
    final audit = data['audit_events'];
    if (audit is List) {
      data['audit_events'] = [
        for (final row in audit)
          if (row is! Map || row['action'] != 'backup_created') row,
      ];
    }
    return copy;
  }

  test('partial deduction and refund of remainder settle the held deposit', () async {
    await helper.insertDepositEvent({
      'booking_id': bookingId,
      'type': DatabaseHelper.depositEventDeducted,
      'amount': 80,
      'event_date': '2026-09-12',
      'reason': 'تلف مفرش',
    });
    var summary = await helper.queryDepositSummary(bookingId);
    expect(summary['collected'], 300);
    expect(summary['deducted'], 80);
    expect(summary['held'], 220);

    await helper.insertDepositEvent({
      'booking_id': bookingId,
      'type': DatabaseHelper.depositEventRefunded,
      'amount': 220,
      'event_date': '2026-09-12',
      'reason': 'رد المتبقي من التأمين',
    });
    summary = await helper.queryDepositSummary(bookingId);
    expect(summary['refunded'], 220);
    expect(summary['held'], 0);
    final booking = (await helper.queryAllBookings()).single;
    expect(booking['deposit_status'], DatabaseHelper.depositDeducted);
  });

  test('deducted plus refunded cannot exceed collected', () async {
    await helper.insertDepositEvent({
      'booking_id': bookingId,
      'type': DatabaseHelper.depositEventDeducted,
      'amount': 200,
      'event_date': '2026-09-12',
      'reason': 'تنظيف',
    });
    await expectLater(
      helper.insertDepositEvent({
        'booking_id': bookingId,
        'type': DatabaseHelper.depositEventRefunded,
        'amount': 150,
        'event_date': '2026-09-12',
      }),
      throwsArgumentError,
    );
    expect((await helper.queryDepositSummary(bookingId))['held'], 100);
  });

  test('voiding a deduction restores the held amount', () async {
    final eventId = await helper.insertDepositEvent({
      'booking_id': bookingId,
      'type': DatabaseHelper.depositEventDeducted,
      'amount': 50,
      'event_date': '2026-09-12',
      'reason': 'خصم تجريبي',
    });
    expect((await helper.queryDepositSummary(bookingId))['held'], 250);
    await helper.voidDepositEvent(eventId, reason: 'تسجيل خاطئ');
    final summary = await helper.queryDepositSummary(bookingId);
    expect(summary['deducted'], 0);
    expect(summary['held'], 300);
  });

  test('deducted deposit enters net cash in its period and held stays out of received', () async {
    await helper.insertPayment({
      'booking_id': bookingId,
      'amount': 400,
      'paid_at': '2026-09-10',
    });
    await helper.insertDepositEvent({
      'booking_id': bookingId,
      'type': DatabaseHelper.depositEventDeducted,
      'amount': 70,
      'event_date': '2026-10-02',
      'reason': 'كسر زجاج',
    });
    final bookings = await helper.queryAllBookings();
    final payments = await helper.queryAllPayments();
    final events = await helper.queryAllDepositEvents();

    final september = FinancialSummaryService.calculate(
      bookings: bookings,
      payments: payments,
      expenses: const [],
      depositEvents: events,
      year: 2026,
      months: {9},
    );
    expect(september.netReceived, 400);
    expect(september.heldDeposits, 230);
    expect(september.deductedDeposits, 0);
    expect(september.netCash, 400);

    final october = FinancialSummaryService.calculate(
      bookings: bookings,
      payments: payments,
      expenses: [
        {'amount': 20, 'date': '2026-10-03'},
      ],
      depositEvents: events,
      year: 2026,
      months: {10},
    );
    expect(october.netReceived, 0);
    expect(october.deductedDeposits, 70);
    expect(october.netCash, 50);
    expect(october.totalCashOnHand, 50 + october.heldDeposits);
    expect(october.outstandingBalance, 0);
  });

  test('cross-month deposit keeps deduction income once and reconciles cash', () async {
    await helper.updateDepositStatus(
      bookingId,
      DatabaseHelper.depositReturned,
    );
    final januaryId = await helper.insertBooking({
      'phone': '0500000000',
      'start_date': '2026-01-10',
      'end_date': '2026-01-11',
      'total_price': 1000,
      'security_deposit': 1000,
    });
    await helper.insertDepositEvent({
      'booking_id': januaryId,
      'type': DatabaseHelper.depositEventDeducted,
      'amount': 300,
      'event_date': '2026-02-05',
      'reason': 'تلفيات',
    });
    var bookings = await helper.queryAllBookings();
    var payments = await helper.queryAllPayments();
    var events = await helper.queryAllDepositEvents();

    final february = FinancialSummaryService.calculate(
      bookings: bookings,
      payments: payments,
      expenses: const [],
      depositEvents: events,
      year: 2026,
      months: {2},
    );
    expect(february.deductedDeposits, 300);
    expect(february.netCash, 300);
    expect(february.heldDeposits, 700);
    expect(february.totalCashOnHand, february.netCash + february.heldDeposits);
    expect(february.receivedPayments, 0);

    await helper.insertDepositEvent({
      'booking_id': januaryId,
      'type': DatabaseHelper.depositEventRefunded,
      'amount': 700,
      'event_date': '2026-03-08',
      'reason': 'رد التأمين',
    });
    bookings = await helper.queryAllBookings();
    payments = await helper.queryAllPayments();
    events = await helper.queryAllDepositEvents();

    final march = FinancialSummaryService.calculate(
      bookings: bookings,
      payments: payments,
      expenses: const [],
      depositEvents: events,
      year: 2026,
      months: {3},
    );
    expect(march.heldDeposits, 0);
    expect(march.deductedDeposits, 0);
    expect(march.netCash, 0);
    expect(march.refundsTotal, 0);

    final all = FinancialSummaryService.calculate(
      bookings: bookings,
      payments: payments,
      expenses: const [],
      depositEvents: events,
    );
    expect(all.netCash, 300);
    expect(all.heldDeposits, 0);
    expect(all.totalCashOnHand, 300);
    expect(all.deductedDeposits, 300);
  });

  test('voiding collected is refused atomically when settlements remain', () async {
    await helper.insertDepositEvent({
      'booking_id': bookingId,
      'type': DatabaseHelper.depositEventDeducted,
      'amount': 200,
      'event_date': '2026-09-12',
      'reason': 'تنظيف إضافي',
    });
    final collected = (await helper.queryDepositEventsForBooking(bookingId))
        .firstWhere((event) => event['type'] == DatabaseHelper.depositCollected);
    await expectLater(
      helper.voidDepositEvent(collected['id'] as int, reason: 'تصحيح'),
      throwsArgumentError,
    );
    final events = await helper.queryDepositEventsForBooking(bookingId);
    expect(
      events.firstWhere((event) => event['id'] == collected['id'])['voided'],
      0,
    );
    expect((await helper.queryDepositSummary(bookingId))['held'], 100);
    expect((await helper.queryDepositSummary(bookingId))['collected'], 300);
  });

  test('zero or missing deduction reason is rejected', () async {
    await expectLater(
      helper.insertDepositEvent({
        'booking_id': bookingId,
        'type': DatabaseHelper.depositEventDeducted,
        'amount': 0,
        'event_date': '2026-09-12',
        'reason': 'سبب',
      }),
      throwsArgumentError,
    );
    await expectLater(
      helper.insertDepositEvent({
        'booking_id': bookingId,
        'type': DatabaseHelper.depositEventDeducted,
        'amount': 10,
        'event_date': '2026-09-12',
        'reason': '  ',
      }),
      throwsArgumentError,
    );
    expect((await helper.queryDepositSummary(bookingId))['held'], 300);
  });

  test('deposit events round-trip through current backup', () async {
    await helper.insertDepositEvent({
      'booking_id': bookingId,
      'type': DatabaseHelper.depositEventDeducted,
      'amount': 40,
      'event_date': '2026-09-12',
      'reason': 'فرق',
    });
    final backup = await helper.exportBackupData();
    expect(backup['schemaVersion'], 4);
    expect(
      (backup['data'] as Map)[DatabaseHelper.tableDepositEvents],
      hasLength(2),
    );

    await helper.clearLocalData();
    await helper.restoreBackupData(backup);
    final restored = await helper.queryDepositSummary(bookingId);
    expect(restored['deducted'], 40);
    expect(restored['held'], 260);
  });

  test('v3 backup synthesizes deposit events from booking fields', () async {
    await helper.updateDepositStatus(
      bookingId,
      DatabaseHelper.depositReturned,
    );
    final current = await helper.exportBackupData();
    final v3 = clone(current);
    v3['schemaVersion'] = DatabaseHelper.backupSchemaVersionV3;
    (v3['data'] as Map).remove(DatabaseHelper.tableDepositEvents);

    await helper.restoreBackupData(v3);
    final events = await helper.queryAllDepositEvents();
    expect(events.where((event) => event['type'] == 'collected'), hasLength(1));
    expect(events.where((event) => event['type'] == 'refunded'), hasLength(1));
    expect(
      events.firstWhere((event) => event['type'] == 'collected')['reason'],
      'ترحيل تأمين',
    );
    expect((await helper.queryDepositSummary(bookingId))['held'], 0);

    await helper.restoreBackupData(v3);
    final second = await helper.queryAllDepositEvents();
    expect(second, hasLength(events.length));
    expect(second.where((event) => event['type'] == 'collected'), hasLength(1));
  });

  test('restore rejects invalid deposit events before mutating live data', () async {
    final original = withoutBackupCreated(await helper.exportBackupData());
    Future<void> expectRejected(Map<String, dynamic> backup) async {
      await expectLater(
        helper.restoreBackupData(backup),
        throwsA(isA<FormatException>()),
      );
      expect(
        withoutBackupCreated(await helper.exportBackupData())['data'],
        original['data'],
      );
    }

    final duplicate = clone(original);
    final depositRows =
        (duplicate['data'] as Map)[DatabaseHelper.tableDepositEvents] as List;
    depositRows.add(Map<String, dynamic>.from(depositRows.first as Map));
    await expectRejected(duplicate);

    final badAmount = clone(original);
    ((badAmount['data'] as Map)[DatabaseHelper.tableDepositEvents] as List)
            .first['amount'] =
        0;
    await expectRejected(badAmount);

    final badType = clone(original);
    ((badType['data'] as Map)[DatabaseHelper.tableDepositEvents] as List)
            .first['type'] =
        'held';
    await expectRejected(badType);

    final badDate = clone(original);
    ((badDate['data'] as Map)[DatabaseHelper.tableDepositEvents] as List)
            .first['event_date'] =
        '12-09-2026';
    await expectRejected(badDate);

    await helper.insertDepositEvent({
      'booking_id': bookingId,
      'type': DatabaseHelper.depositEventDeducted,
      'amount': 50,
      'event_date': '2026-09-12',
      'reason': 'تلفيات',
    });
    final overSettled = clone(await helper.exportBackupData());
    final liveAfterDeduction = clone(overSettled);
    ((overSettled['data'] as Map)[DatabaseHelper.tableDepositEvents] as List)
        .add({
          'id': 99,
          'booking_id': bookingId,
          'type': DatabaseHelper.depositEventRefunded,
          'amount': 400,
          'event_date': '2026-09-12',
          'reason': 'رد زائد',
          'voided': 0,
          'is_demo': 0,
        });
    await expectLater(
      helper.restoreBackupData(overSettled),
      throwsA(isA<FormatException>()),
    );
    expect(
      withoutBackupCreated(await helper.exportBackupData())['data'],
      withoutBackupCreated(liveAfterDeduction)['data'],
    );
  });

  test('cancelled and completed bookings with held deposit stay in the settlement list', () async {
    final ended = DateTime.now().subtract(const Duration(days: 3));
    final endedDate =
        '${ended.year}-${ended.month.toString().padLeft(2, '0')}-${ended.day.toString().padLeft(2, '0')}';
    final completedId = await helper.insertBooking({
      'phone': '0500000000',
      'start_date': endedDate,
      'end_date': endedDate,
      'total_price': 800,
      'security_deposit': 250,
    });
    final cancelledId = await helper.insertBooking({
      'phone': '0500000000',
      'start_date': '2027-01-10',
      'end_date': '2027-01-11',
      'total_price': 800,
      'security_deposit': 180,
      'status': DatabaseHelper.statusCancelled,
    });
    final pending = await helper.queryEndedBookingsWithPendingDeposit();
    expect(pending.map((row) => row['id']), containsAll([completedId, cancelledId]));
  });

  test('locked deposit amount and delete with ledger are refused', () async {
    await helper.insertDepositEvent({
      'booking_id': bookingId,
      'type': DatabaseHelper.depositEventDeducted,
      'amount': 20,
      'event_date': '2026-09-12',
      'reason': 'مفقودات',
    });
    await expectLater(
      helper.updateBooking({
        'id': bookingId,
        'phone': '0500000000',
        'start_date': '2026-09-10',
        'end_date': '2026-09-11',
        'total_price': 1000,
        'security_deposit': 100,
        'status': DatabaseHelper.statusConfirmed,
      }),
      throwsA(
        isA<ArgumentError>().having(
          (error) => error.message,
          'message',
          contains('مقفل'),
        ),
      ),
    );
    await expectLater(
      helper.deleteBooking(bookingId),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('سجل تأمين'),
        ),
      ),
    );
  });

  test('v4 backup missing deposit_events is rejected', () async {
    final incomplete = clone(await helper.exportBackupData());
    (incomplete['data'] as Map).remove(DatabaseHelper.tableDepositEvents);
    await expectLater(
      helper.restoreBackupData(incomplete),
      throwsA(isA<FormatException>()),
    );
    expect(await helper.queryAllBookings(), hasLength(1));
  });

  test('schema v9 upgrades to v10 and keeps populated deposit rows', () async {
    final databasePath = await helper.getDatabasePath();
    await helper.closeDatabase();
    await databaseFactory.deleteDatabase(databasePath);
    final legacy = await openDatabase(
      databasePath,
      version: 9,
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
          CREATE TABLE refunds (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            booking_id INTEGER NOT NULL,
            payment_id INTEGER,
            amount REAL NOT NULL,
            refunded_at TEXT NOT NULL,
            reason TEXT NOT NULL,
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
      'start_date': '2026-09-01',
      'end_date': '2026-09-02',
      'total_price': 1000,
      'security_deposit': 300,
      'deposit_status': 'pending',
    });
    await legacy.insert('bookings', {
      'phone': '0500000000',
      'start_date': '2026-08-01',
      'end_date': '2026-08-02',
      'total_price': 800,
      'security_deposit': 200,
      'deposit_status': 'returned',
    });
    await legacy.insert('bookings', {
      'phone': '0500000000',
      'start_date': '2026-07-01',
      'end_date': '2026-07-02',
      'total_price': 700,
      'security_deposit': 150,
      'deposit_status': 'deducted',
    });
    await legacy.close();

    expect(await helper.queryAllBookings(), hasLength(3));
    final events = await helper.queryAllDepositEvents();
    expect(events.where((event) => event['type'] == 'collected'), hasLength(3));
    expect(events.where((event) => event['type'] == 'refunded'), hasLength(1));
    expect(events.where((event) => event['type'] == 'deducted'), hasLength(1));
    expect((await helper.queryDepositSummary(1))['held'], 300);
    expect((await helper.queryDepositSummary(2))['held'], 0);
    expect((await helper.queryDepositSummary(3))['deducted'], 150);
    final collected = events.where((event) => event['type'] == 'collected');
    expect(collected.every((event) => event['reason'] == 'ترحيل تأمين'), isTrue);
    expect(
      events.firstWhere((event) => event['booking_id'] == 1)['event_date'],
      '2026-09-02',
    );
    expect(
      events.firstWhere(
        (event) =>
            event['booking_id'] == 3 && event['type'] == 'deducted',
      )['event_date'],
      '2026-07-02',
    );
    expect(
      events.firstWhere(
        (event) =>
            event['booking_id'] == 3 && event['type'] == 'deducted',
      )['reason'],
      'ترحيل خصم التأمين',
    );
    expect(
      events.firstWhere(
        (event) =>
            event['booking_id'] == 2 && event['type'] == 'refunded',
      )['reason'],
      'ترحيل رد التأمين',
    );
  });
}

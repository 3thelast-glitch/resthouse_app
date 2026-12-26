import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:resthouse_app/database_helper.dart';

void main() {
  final helper = DatabaseHelper.instance;
  late Directory directory;
  late int bookingId;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('resthouse_backup_');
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
      'total_price': 1000.30,
    });
    await helper.insertPayment({
      'booking_id': bookingId,
      'amount': 250.10,
      'paid_at': '2026-09-10',
      'method': 'cash',
    });
    await helper.insertExpense({
      'description': 'صيانة',
      'amount': 80.20,
      'date': '2026-09-10',
      'category': 'صيانة',
    });
  });

  tearDown(() async {
    await helper.clearTestingDatabase();
    await directory.delete(recursive: true);
  });

  Map<String, dynamic> clone(Map<String, dynamic> value) =>
      jsonDecode(jsonEncode(value)) as Map<String, dynamic>;

  List<dynamic> rows(Map<String, dynamic> backup, String table) =>
      (backup['data'] as Map)[table] as List<dynamic>;

  Map<String, dynamic> withoutBackupCreated(Map<String, dynamic> backup) {
    final copy = clone(backup);
    final data = copy['data'] as Map<String, dynamic>;
    final audit = data[DatabaseHelper.tableAuditEvents];
    if (audit is List) {
      data[DatabaseHelper.tableAuditEvents] = [
        for (final row in audit)
          if (row is! Map || row['action'] != 'backup_created') row,
      ];
    }
    return copy;
  }

  Future<Map<String, dynamic>> liveSnapshot() async =>
      withoutBackupCreated(await helper.exportBackupData());

  test(
    'backup missing payments section is rejected and live data stays unchanged',
    () async {
      final original = await liveSnapshot();
      final incomplete = clone(original);
      (incomplete['data'] as Map).remove(DatabaseHelper.tablePayments);

      await expectLater(
        helper.restoreBackupData(incomplete),
        throwsA(isA<FormatException>()),
      );
      expect((await liveSnapshot())['data'], original['data']);
      expect(await helper.queryAllPayments(), hasLength(1));
    },
  );

  test('audit events round-trip through export and restore', () async {
    final exported = await helper.exportBackupData();
    final exportedAudit = rows(exported, DatabaseHelper.tableAuditEvents);
    expect(exported['schemaVersion'], DatabaseHelper.backupSchemaVersion);
    expect(exportedAudit, isNotEmpty);

    await helper.insertExpense({
      'description': 'كهرباء',
      'amount': 40.0,
      'date': '2026-09-12',
      'category': 'تشغيل',
    });
    await helper.restoreBackupData(exported);

    final restored = await helper.exportBackupData();
    final restoredAudit = rows(restored, DatabaseHelper.tableAuditEvents);
    expect(restoredAudit, hasLength(exportedAudit.length + 1));
    expect(restoredAudit.take(exportedAudit.length).toList(), exportedAudit);
    expect(restoredAudit.last['action'], 'restored');
    expect(restoredAudit.last['entity_type'], 'backup');
    expect(await helper.queryAllExpenses(), hasLength(1));
    expect(await helper.queryAllPayments(), hasLength(1));
  });

  test('preview counts and totals are correct and do not mutate data', () async {
    final original = await liveSnapshot();
    final preview = helper.previewBackupData(original);

    expect(preview.renterCount, 1);
    expect(preview.bookingCount, 1);
    expect(preview.paymentCount, 1);
    expect(preview.expenseCount, 1);
    expect(preview.auditEventCount, greaterThan(0));
    expect(preview.includesAuditHistory, isTrue);
    expect(preview.bookingsTotal, 1000.30);
    expect(preview.paymentsTotal, 250.10);
    expect(preview.expensesTotal, 80.20);
    expect((await liveSnapshot())['data'], original['data']);
  });

  test('dangling payment reference is rejected before replace', () async {
    final original = await liveSnapshot();
    final dangling = clone(original);
    (rows(dangling, DatabaseHelper.tablePayments).single as Map)['booking_id'] =
        bookingId + 99;

    await expectLater(
      helper.restoreBackupData(dangling),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          contains('دفعات غير مرتبطة بحجز'),
        ),
      ),
    );
    expect((await liveSnapshot())['data'], original['data']);
  });

  test('v1 backup with all core sections still restores', () async {
    final current = await helper.exportBackupData();
    final v1 = {
      'app': 'resthouse_app',
      'schemaVersion': DatabaseHelper.backupSchemaVersionV1,
      'data': {
        DatabaseHelper.tableRenters: rows(current, DatabaseHelper.tableRenters),
        DatabaseHelper.tableBookings: rows(
          current,
          DatabaseHelper.tableBookings,
        ),
        DatabaseHelper.tableExpenses: rows(
          current,
          DatabaseHelper.tableExpenses,
        ),
        DatabaseHelper.tablePayments: rows(
          current,
          DatabaseHelper.tablePayments,
        ),
      },
    };

    await helper.insertRefund({
      'booking_id': bookingId,
      'amount': 50,
      'refunded_at': '2026-09-11',
      'reason': 'استرداد قبل استعادة v1',
    });
    await helper.insertRenter({
      'phone': '0511111111',
      'full_name': 'سجل لاحق',
    });
    expect(await helper.queryAllRenters(), hasLength(2));
    expect(await helper.queryAllRefunds(), hasLength(1));
    final previousAudit = await helper.queryRecentAuditEvents();
    expect(previousAudit, isNotEmpty);

    await helper.restoreBackupData(v1);

    expect(await helper.queryAllRenters(), hasLength(1));
    expect(await helper.queryAllBookings(), hasLength(1));
    expect(await helper.queryAllPayments(), hasLength(1));
    expect(await helper.queryAllExpenses(), hasLength(1));
    expect(await helper.queryAllRefunds(), isEmpty);

    // v1 has no audit section: previous device audit must not remain mixed in.
    final restoredAudit = await helper.queryRecentAuditEvents();
    expect(restoredAudit, hasLength(1));
    expect(restoredAudit.single['entity_type'], 'backup');
    expect(restoredAudit.single['action'], 'restored');
    expect(restoredAudit.single['details'], contains('schemaVersion=1'));
    expect(
      restoredAudit.single['details'],
      isNot(contains(previousAudit.first['details'] ?? 'created')),
    );
  });

  test('each missing core section is rejected independently', () async {
    final original = await liveSnapshot();
    for (final table in DatabaseHelper.coreBackupTables) {
      final incomplete = clone(original);
      (incomplete['data'] as Map).remove(table);
      await expectLater(
        helper.restoreBackupData(incomplete),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains(BackupRestoreCopy.sectionLabel(table)),
          ),
        ),
      );
      expect((await liveSnapshot())['data'], original['data']);
    }
  });

  test('duplicate booking and payment IDs are rejected', () async {
    final original = await liveSnapshot();
    final duplicateBooking = clone(original);
    rows(duplicateBooking, DatabaseHelper.tableBookings).add(
      Map<String, dynamic>.from(
        rows(duplicateBooking, DatabaseHelper.tableBookings).single as Map,
      ),
    );
    final duplicatePayment = clone(original);
    rows(duplicatePayment, DatabaseHelper.tablePayments).add(
      Map<String, dynamic>.from(
        rows(duplicatePayment, DatabaseHelper.tablePayments).single as Map,
      ),
    );

    for (final backup in [duplicateBooking, duplicatePayment]) {
      await expectLater(
        helper.restoreBackupData(backup),
        throwsA(isA<FormatException>()),
      );
      expect((await liveSnapshot())['data'], original['data']);
    }
  });

  test('v2 backup missing audit_events is rejected', () async {
    final original = await liveSnapshot();
    final incomplete = clone(original);
    (incomplete['data'] as Map).remove(DatabaseHelper.tableAuditEvents);

    await expectLater(
      helper.restoreBackupData(incomplete),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          contains('سجل العمليات'),
        ),
      ),
    );
    expect((await liveSnapshot())['data'], original['data']);
  });

  test('canonical duplicate renter phones are rejected', () async {
    final original = await liveSnapshot();
    final duplicate = clone(original);
    final renters = rows(duplicate, DatabaseHelper.tableRenters);
    renters.add({
      'phone': '+966500000000',
      'full_name': 'نسخة مكررة',
      'notes': '',
      'rating': 0,
      'is_demo': 0,
    });

    await expectLater(
      helper.restoreBackupData(duplicate),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          'تحتوي النسخة الاحتياطية على رقم مستأجر مكرر.',
        ),
      ),
    );
    expect((await liveSnapshot())['data'], original['data']);
  });

  test('booking referencing a missing renter is rejected', () async {
    final original = await liveSnapshot();
    final dangling = clone(original);
    (rows(dangling, DatabaseHelper.tableBookings).single as Map)['phone'] =
        '0599999999';

    await expectLater(
      helper.restoreBackupData(dangling),
      throwsA(isA<FormatException>()),
    );
    expect((await liveSnapshot())['data'], original['data']);
  });

  test('empty backup preview is flagged as destructive', () async {
    final empty = {
      'app': 'resthouse_app',
      'schemaVersion': DatabaseHelper.backupSchemaVersion,
      'createdAt': '2026-09-10T00:00:00.000Z',
      'data': {
        DatabaseHelper.tableRenters: <Map<String, dynamic>>[],
        DatabaseHelper.tableBookings: <Map<String, dynamic>>[],
        DatabaseHelper.tableExpenses: <Map<String, dynamic>>[],
        DatabaseHelper.tablePayments: <Map<String, dynamic>>[],
        DatabaseHelper.tableRefunds: <Map<String, dynamic>>[],
        DatabaseHelper.tableDepositEvents: <Map<String, dynamic>>[],
        DatabaseHelper.tableAuditEvents: <Map<String, dynamic>>[],
      },
    };
    final preview = helper.previewBackupData(empty);
    expect(preview.isEmptyBackup, isTrue);
    expect(preview.createdAt, '2026-09-10T00:00:00.000Z');
    expect(await helper.queryAllBookings(), hasLength(1));
  });
}

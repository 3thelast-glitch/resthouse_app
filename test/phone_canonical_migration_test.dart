import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:resthouse_app/database_helper.dart';

void main() {
  final helper = DatabaseHelper.instance;
  late Directory directory;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    directory = await Directory.systemTemp.createTemp(
      'resthouse_phone_canonical_',
    );
    await helper.configureDatabasePathForTesting(
      path.join(directory.path, 'test.db'),
    );
  });

  tearDown(() async {
    await helper.clearTestingDatabase();
    await directory.delete(recursive: true);
  });

  test(
    'v11 migration merges a legacy 05 renter with the canonical duplicate and keeps bookings',
    () async {
      await helper.insertRenter({
        'phone': '0512345678',
        'full_name': 'المستأجر الأول',
      });
      await helper.insertBooking({
        'phone': '0512345678',
        'start_date': '2026-10-01',
        'end_date': '2026-10-02',
        'total_price': 1000,
        'security_deposit': 0,
      });

      final databasePath = await helper.getDatabasePath();
      await helper.closeDatabase();

      final legacy = await openDatabase(databasePath);
      await legacy.execute('PRAGMA foreign_keys = OFF');
      await legacy.insert('renters', {
        'phone': '+966512345678',
        'full_name': 'المستأجر المكرر',
        'notes': '',
        'rating': 0,
        'rental_count': 0,
        'is_demo': 0,
      });
      await legacy.insert('bookings', {
        'phone': '+966512345678',
        'start_date': '2026-11-01',
        'end_date': '2026-11-02',
        'total_price': 800,
        'security_deposit': 0,
        'status': 'confirmed',
        'deposit_status': 'pending',
        'is_demo': 0,
      });
      await legacy.execute('PRAGMA user_version = 10');
      await legacy.close();

      final renters = await helper.queryAllRenters();
      expect(renters, hasLength(1));
      expect(renters.single['phone'], '+966512345678');
      expect(renters.single['full_name'], 'المستأجر الأول');
      expect(renters.single['rental_count'], 2);

      final bookings = await helper.queryAllBookings();
      expect(bookings, hasLength(2));
      expect(
        bookings.map((booking) => booking['phone']).toSet(),
        {'+966512345678'},
      );
    },
  );
}

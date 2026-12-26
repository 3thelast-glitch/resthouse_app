import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:resthouse_app/database_helper.dart';
import 'package:resthouse_app/pages/ultimate_dashboard_page.dart';

void main() {
  final helper = DatabaseHelper.instance;
  late Directory directory;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('resthouse_backup_fresh_');
    await helper.configureDatabasePathForTesting(
      path.join(directory.path, 'test.db'),
    );
    await helper.insertRenter({
      'phone': '0500000000',
      'full_name': 'عميل النسخ',
    });
    await helper.insertBooking({
      'phone': '0500000000',
      'start_date': '2026-09-10',
      'end_date': '2026-09-11',
      'total_price': 1000,
    });
  });

  tearDown(() async {
    await helper.clearTestingDatabase();
    await directory.delete(recursive: true);
  });

  Future<void> waitForText(WidgetTester tester, String text) async {
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (find.text(text).evaluate().isEmpty &&
        DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await tester.pump();
    }
    expect(find.text(text), findsWidgets);
  }

  testWidgets(
    'backup freshness warning appears when no backup exists and hides after backup_created',
    (tester) async {
      const missingBanner =
          'لا توجد نسخة احتياطية بعد — صدّر نسخة من الإعدادات';

      await tester.runAsync(() async {
        await tester.pumpWidget(
          const MaterialApp(home: UltimateDashboardPage()),
        );
        await waitForText(tester, missingBanner);
        expect(find.text(missingBanner), findsOneWidget);

        await helper.exportBackupData();
        final freshness = await helper.backupFreshness();
        expect(freshness.lastBackupAt, isNotNull);
        expect(freshness.bookingsSinceBackup, 0);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        await tester.pumpWidget(
          const MaterialApp(home: UltimateDashboardPage()),
        );
        await waitForText(tester, 'مهام اليوم');
        expect(find.text(missingBanner), findsNothing);
        expect(
          find.text('النسخة الاحتياطية قديمة — صدّر نسخة جديدة من الإعدادات'),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    },
  );
}

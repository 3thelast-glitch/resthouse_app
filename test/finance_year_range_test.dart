import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:resthouse_app/database_helper.dart';
import 'package:resthouse_app/pages/finance_page.dart';

void main() {
  final helper = DatabaseHelper.instance;
  late Directory directory;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('resthouse_finance_years_');
    await helper.configureDatabasePathForTesting(
      path.join(directory.path, 'test.db'),
    );
    await helper.insertRenter({
      'phone': '0500000000',
      'full_name': 'عميل اختبار',
    });
    final today = DateTime.now();
    final date =
        '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    await helper.insertBooking({
      'phone': '0500000000',
      'start_date': date,
      'end_date': date,
      'total_price': 1000,
      'security_deposit': 0,
    });
  });

  tearDown(() async {
    await helper.clearTestingDatabase();
    await directory.delete(recursive: true);
  });

  testWidgets(
    'finance year options span through 2100 when data is only in the current year',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.runAsync(() async {
        await tester.pumpWidget(const MaterialApp(home: FinancePage()));
        final deadline = DateTime.now().add(const Duration(seconds: 5));
        while (find.byType(CircularProgressIndicator).evaluate().isNotEmpty &&
            DateTime.now().isBefore(deadline)) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
          await tester.pump();
        }
        expect(find.text('التقرير المالي للعمليات'), findsOneWidget);

        final currentYear = DateTime.now().year;
        final yearDropdown = tester.widget<DropdownButton<int>>(
          find.byType(DropdownButton<int>).first,
        );
        final years = yearDropdown.items!
            .map((item) => item.value)
            .whereType<int>()
            .toList();

        expect(years, contains(2100));
        expect(years, contains(currentYear));
        expect(years.toSet(), hasLength(years.length));
        expect(
          years,
          orderedEquals(years.toList()..sort((a, b) => b.compareTo(a))),
        );
        expect(years.first, 2100);
        expect(years.last, currentYear);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });
    },
  );
}

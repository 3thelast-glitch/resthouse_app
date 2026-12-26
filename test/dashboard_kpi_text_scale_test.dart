import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:resthouse_app/database_helper.dart';
import 'package:resthouse_app/pages/ultimate_dashboard_page.dart';
import 'package:resthouse_app/theme/app_theme.dart';

void main() {
  final helper = DatabaseHelper.instance;
  late Directory directory;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('resthouse_kpi_scale_');
    await helper.configureDatabasePathForTesting(
      path.join(directory.path, 'test.db'),
    );
    await helper.insertRenter({
      'phone': '0500000000',
      'full_name': 'عميل المؤشرات',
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

  Rect cardRect(WidgetTester tester, String title) {
    final titleFinder = find.text(title);
    expect(titleFinder, findsWidgets);
    final card = find.ancestor(
      of: titleFinder.first,
      matching: find.byType(Card),
    );
    expect(card, findsWidgets);
    return tester.getRect(card.first);
  }

  testWidgets(
    'dashboard KPI pairs stack at textScale 1.5 on a 390x844 phone',
    (tester) async {
      const size = Size(390, 844);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await tester.runAsync(() async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: const UltimateDashboardPage(),
          ),
        );
        await waitForText(tester, 'المقبوض');
        await tester.ensureVisible(find.text('المقبوض').first);
        await tester.pump(const Duration(milliseconds: 50));

        final received = cardRect(tester, 'المقبوض');
        final outstanding = cardRect(tester, 'المتبقي على المستأجرين');
        expect(outstanding.top, greaterThanOrEqualTo(received.bottom - 0.5));
        expect(received.width, greaterThan(size.width - 40));
        expect(outstanding.width, greaterThan(size.width - 40));

        await tester.ensureVisible(find.text('قيمة الحجوزات').first);
        await tester.pump(const Duration(milliseconds: 50));
        final bookings = cardRect(tester, 'قيمة الحجوزات');
        final expenses = cardRect(tester, 'المصروفات');
        expect(expenses.top, greaterThanOrEqualTo(bookings.bottom - 0.5));
        expect(bookings.width, greaterThan(size.width - 40));
        expect(expenses.width, greaterThan(size.width - 40));

        final overflow = <Object>[];
        Object? exception;
        while ((exception = tester.takeException()) != null) {
          overflow.add(exception!);
        }
        expect(
          overflow.where((error) => error.toString().contains('overflowed')),
          isEmpty,
        );
        expect(overflow, isEmpty);

        await tester.pumpWidget(const SizedBox.shrink());
      });
    },
  );
}

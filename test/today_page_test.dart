import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:resthouse_app/database_helper.dart';
import 'package:resthouse_app/pages/deposit_settlement_page.dart';
import 'package:resthouse_app/pages/today_page.dart';
import 'package:resthouse_app/theme/app_theme.dart';

void main() {
  final helper = DatabaseHelper.instance;
  late Directory directory;
  late int todayBookingId;
  late int endedBookingId;

  String iso(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('resthouse_today_');
    await helper.configureDatabasePathForTesting(
      path.join(directory.path, 'test.db'),
    );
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

  testWidgets('today page shows the empty state when there are no tasks', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(const MaterialApp(home: TodayPage()));
      await waitForText(tester, 'لا مهام لليوم');
      expect(find.text('اليوم'), findsOneWidget);
      expect(find.byIcon(Icons.wb_sunny_outlined), findsOneWidget);
      expect(find.text('وصول اليوم'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('seeded today tasks', () {
    setUp(() async {
      await helper.insertRenter({
        'phone': '0500000000',
        'full_name': 'عميل اليوم',
      });
      final today = DateTime.now();
      final todayKey = iso(today);
      final ended = today.subtract(const Duration(days: 3));
      final endedKey = iso(ended);

      todayBookingId = await helper.insertBooking({
        'phone': '0500000000',
        'start_date': todayKey,
        'end_date': todayKey,
        'total_price': 800,
        'security_deposit': 0,
      });
      endedBookingId = await helper.insertBooking({
        'phone': '0500000000',
        'start_date': endedKey,
        'end_date': endedKey,
        'total_price': 1000,
        'security_deposit': 300,
      });
      await helper.insertPayment({
        'booking_id': endedBookingId,
        'amount': 1000,
        'paid_at': endedKey,
      });
    });

    testWidgets('today page renders grouped tasks from seeded data', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await tester.pumpWidget(const MaterialApp(home: TodayPage()));
        await waitForText(tester, 'وصول اليوم');
        expect(find.text('مغادرة اليوم'), findsOneWidget);
        expect(find.text('أرصدة مستحقة'), findsOneWidget);
        expect(find.text('تأمينات بانتظار التسوية'), findsOneWidget);
        expect(find.text('عميل اليوم'), findsWidgets);
        expect(find.text('حجز يبدأ اليوم #$todayBookingId'), findsNothing);
        expect(find.text('حجز ينتهي اليوم #$todayBookingId'), findsNothing);
        expect(find.text('رصيد مستحق للحجز #$todayBookingId'), findsNothing);
        expect(
          find.text('تأمين بانتظار التسوية للحجز #$endedBookingId'),
          findsNothing,
        );
        expect(find.text('800 ر.س'), findsOneWidget);
        expect(find.text('300 ر.س'), findsOneWidget);
        expect(find.text('لا مهام لليوم'), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    });

    testWidgets('today rows show renter names instead of booking ids', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await tester.pumpWidget(
          MaterialApp(theme: AppTheme.light, home: const TodayPage()),
        );
        await waitForText(tester, 'عميل اليوم');
        expect(find.text('عميل اليوم'), findsWidgets);
        expect(find.textContaining('#$todayBookingId'), findsNothing);
        expect(find.textContaining('#$endedBookingId'), findsNothing);
        expect(find.text('فتح الحجز'), findsOneWidget);
        expect(find.text('تسوية التأمين'), findsWidgets);
        expect(find.text('تسجيل دفعة'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    });

    testWidgets('departure settle action opens the settlement page for that booking', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await tester.pumpWidget(
          MaterialApp(theme: AppTheme.light, home: const TodayPage()),
        );
        await waitForText(tester, 'مغادرة اليوم');
        final settle = find.byKey(
          ValueKey('todayAction-departure-$todayBookingId'),
        );
        await tester.ensureVisible(settle);
        await tester.tap(settle);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await waitForText(tester, 'تأمينات بانتظار التسوية');
        expect(find.byType(DepositSettlementsPage), findsOneWidget);
        final page = tester.widget<DepositSettlementsPage>(
          find.byType(DepositSettlementsPage),
        );
        expect(page.bookingId, todayBookingId);
        await waitForText(tester, 'عميل اليوم');
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    });
  });

  testWidgets('overdue outstanding row renders the red amount and late chip', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await helper.insertRenter({
        'phone': '0500000001',
        'full_name': 'عميل متأخر',
      });
      final ended = DateTime.now().subtract(const Duration(days: 4));
      final endedKey = iso(ended);
      final overdueId = await helper.insertBooking({
        'phone': '0500000001',
        'start_date': endedKey,
        'end_date': endedKey,
        'total_price': 900,
        'security_deposit': 0,
      });

      await tester.pumpWidget(
        MaterialApp(theme: AppTheme.light, home: const TodayPage()),
      );
      await waitForText(tester, 'عميل متأخر');
      expect(find.textContaining('متأخر'), findsWidgets);
      final amount = tester.widget<Text>(
        find.byKey(ValueKey('todayAmount-balance-$overdueId')),
      );
      expect(amount.style?.color, AppPalette.light.expensesTerracotta);
      expect(find.byKey(ValueKey('overdueChip-$overdueId')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}

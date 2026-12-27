import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:resthouse_app/database_helper.dart';
import 'package:resthouse_app/pages/finance_page.dart';
import 'package:resthouse_app/pages/ultimate_dashboard_page.dart';
import 'package:resthouse_app/utils/money.dart';

void main() {
  final helper = DatabaseHelper.instance;
  late Directory directory;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    FinancePage.resetRememberedYearsForTesting();
    directory = await Directory.systemTemp.createTemp(
      'resthouse_deposit_accounting_',
    );
    await helper.configureDatabasePathForTesting(
      path.join(directory.path, 'test.db'),
    );
    await helper.insertRenter({
      'phone': '0500000000',
      'full_name': 'عميل المحاسبة',
    });
    final today = DateTime.now();
    final date =
        '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    final bookingId = await helper.insertBooking({
      'phone': '0500000000',
      'start_date': date,
      'end_date': date,
      'total_price': 1000,
      'security_deposit': 300,
    });
    await helper.insertPayment({
      'booking_id': bookingId,
      'amount': 400,
      'paid_at': date,
    });
    await helper.insertExpense({
      'description': 'صيانة',
      'amount': 50,
      'date': date,
      'category': 'صيانة',
    });
    await helper.insertDepositEvent({
      'booking_id': bookingId,
      'type': DatabaseHelper.depositEventDeducted,
      'amount': 80,
      'event_date': date,
      'reason': 'تلف',
    });
  });

  tearDown(() async {
    FinancePage.resetRememberedYearsForTesting();
    await helper.clearTestingDatabase();
    await directory.delete(recursive: true);
  });

  Future<void> waitForText(WidgetTester tester, String text) async {
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (find.text(text).evaluate().isEmpty &&
        DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text(text), findsWidgets);
  }

  Finder cardFor(String title) {
    return find.ancestor(of: find.text(title), matching: find.byType(Card));
  }

  testWidgets(
    'dashboard shows deducted deposits separately and keeps net rent-only',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.runAsync(() async {
        await tester.pumpWidget(
          const MaterialApp(home: UltimateDashboardPage()),
        );
        await waitForText(tester, 'الصافي بعد المصروفات');
        await waitForText(tester, 'تأمينات مخصومة');

        final netCard = cardFor('الصافي بعد المصروفات');
        expect(netCard, findsWidgets);
        expect(
          find.descendant(
            of: netCard.first,
            matching: find.text(Money.format(350, withCurrency: true)),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: netCard.first,
            matching: find.text(Money.format(430, withCurrency: true)),
          ),
          findsNothing,
        );

        final deductedCard = cardFor('تأمينات مخصومة');
        expect(deductedCard, findsWidgets);
        expect(
          find.descendant(
            of: deductedCard.first,
            matching: find.text(Money.format(80, withCurrency: true)),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 50));
      });
    },
  );

  testWidgets(
    'finance shows deducted deposits separately and keeps net rent-only',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.runAsync(() async {
        await tester.pumpWidget(const MaterialApp(home: FinancePage()));
        await waitForText(tester, 'التقرير المالي للعمليات');
        await waitForText(tester, 'تأمينات مخصومة');

        final netCard = cardFor('الصافي بعد المصروفات');
        expect(netCard, findsWidgets);
        expect(
          find.descendant(
            of: netCard.first,
            matching: find.text(Money.format(350, withCurrency: true)),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: netCard.first,
            matching: find.text(Money.format(430, withCurrency: true)),
          ),
          findsNothing,
        );

        final deductedCard = cardFor('تأمينات مخصومة');
        expect(deductedCard, findsWidgets);
        expect(
          find.descendant(
            of: deductedCard.first,
            matching: find.text(Money.format(80, withCurrency: true)),
          ),
          findsOneWidget,
        );
        expect(
          find.text('إجمالي النقد لديك = الصافي بعد المصروفات + تأمينات العملاء'),
          findsNothing,
        );
        expect(find.text('المقبوض والمصروفات'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 50));
      });
    },
  );
}

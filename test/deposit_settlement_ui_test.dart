import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:resthouse_app/database_helper.dart';
import 'package:resthouse_app/pages/booking_manager_page.dart';
import 'package:resthouse_app/pages/deposit_settlement_page.dart';
import 'package:resthouse_app/pages/finance_page.dart';
import 'package:resthouse_app/utils/money_input.dart';

void main() {
  test('Arabic day age uses a simple plural helper', () {
    expect(arabicDayAge(0), 'منذ اليوم');
    expect(arabicDayAge(1), 'منذ يوم');
    expect(arabicDayAge(2), 'منذ يومين');
    expect(arabicDayAge(5), 'منذ 5 أيام');
    expect(arabicDayAge(11), 'منذ 11 يوماً');
  });

  final helper = DatabaseHelper.instance;
  late Directory directory;
  late int bookingId;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await initializeDateFormatting('ar');
    await initializeDateFormatting('ar_AE');
    await initializeDateFormatting('ar_SA');
  });

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('resthouse_deposit_ui_');
    await helper.configureDatabasePathForTesting(
      path.join(directory.path, 'test.db'),
    );
    await helper.insertRenter({
      'phone': '0500000000',
      'full_name': 'عميل اختبار',
    });
    final ended = DateTime.now().subtract(const Duration(days: 2));
    final date =
        '${ended.year}-${ended.month.toString().padLeft(2, '0')}-${ended.day.toString().padLeft(2, '0')}';
    bookingId = await helper.insertBooking({
      'phone': '0500000000',
      'start_date': date,
      'end_date': date,
      'total_price': 1000,
      'security_deposit': 300,
    });
  });

  tearDown(() async {
    await Future<void>.delayed(const Duration(milliseconds: 50));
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

  testWidgets('pending deposits open a list instead of a blocking modal queue', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.runAsync(() async {
      await tester.pumpWidget(
        const MaterialApp(
          locale: Locale('ar', 'SA'),
          supportedLocales: [Locale('ar', 'SA')],
          localizationsDelegates: [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: BookingManagerPage(),
        ),
      );
      await waitForText(tester, 'تسوية التأمينات');
      expect(
        find.text('هل تم إعادة مبلغ التأمين للعميل، أم تم خصمه؟'),
        findsNothing,
      );
      await tester.tap(find.text('تسوية التأمينات'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await waitForText(tester, 'معلقة');
      expect(find.text('معلقة'), findsOneWidget);
      expect(find.text('السجل'), findsOneWidget);
      expect(find.text('تأمينات بانتظار التسوية'), findsWidgets);
      await waitForText(tester, 'عميل اختبار');
      final pendingBooking = (await helper.queryAllBookings()).firstWhere(
        (row) => row['id'] == bookingId,
      );
      final expectedAge = arabicDayAge(
        daysSinceCheckout(pendingBooking['end_date']),
      );
      expect(expectedAge, isNot(equals('منذ اليوم')));
      expect(find.text(expectedAge), findsOneWidget);
      await tester.tap(find.text('السجل'));
      await tester.pump();
      await waitForText(tester, 'عميل اختبار');
      expect(find.text(expectedAge), findsNothing);
      await tester.tap(find.text('معلقة'));
      await tester.pump();
      await waitForText(tester, expectedAge);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });

  testWidgets('invalid deposit amount is rejected beside the field', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(
        MaterialApp(home: DepositLedgerPage(bookingId: bookingId)),
      );
      await waitForText(tester, 'خصم من التأمين');
      await tester.tap(find.text('خصم من التأمين').first);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '0');
      await tester.tap(find.text('حفظ'));
      await tester.pump();
      expect(find.text(MoneyInput.zeroNotAllowedMessage), findsOneWidget);
      expect((await helper.queryDepositSummary(bookingId))['held'], 300);
      await tester.enterText(find.byType(TextField).first, '400');
      await tester.tap(find.text('حفظ'));
      await tester.pump();
      expect(find.textContaining('المتبقي'), findsOneWidget);
      expect((await helper.queryDepositSummary(bookingId))['held'], 300);
      await tester.enterText(find.byType(TextField).first, '80');
      await tester.pump();
      expect(
        find.text('سيُخصم 80.00 ر.س، ويتبقى للعميل 220.00 ر.س'),
        findsOneWidget,
      );
      await tester.tap(find.text('تلفيات'));
      await tester.pump();
      expect(find.text('تلفيات'), findsWidgets);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });

  testWidgets('refund and undo confirm that the app does not transfer money', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(
        MaterialApp(home: DepositLedgerPage(bookingId: bookingId)),
      );
      await waitForText(tester, 'رد التأمين');
      await tester.tap(find.text('رد التأمين').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'هل سلّمت المبلغ للعميل؟ التطبيق يسجل العملية فقط ولا يحوّل المبلغ.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('إلغاء').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('إلغاء').last);
      await tester.pumpAndSettle();
      expect((await helper.queryDepositSummary(bookingId))['held'], 300);

      await tester.tap(find.text('تراجع عن التسجيل').first);
      await tester.pumpAndSettle();
      expect(find.text('تراجع عن التسجيل'), findsWidgets);
      expect(
        find.text('التطبيق يسجل التراجع فقط ولا يحوّل أي مبلغ.'),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });

  testWidgets('finance held card is quarantined and opens the settlement list', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.runAsync(() async {
      await tester.pumpWidget(const MaterialApp(home: FinancePage()));
      await waitForText(tester, 'تأمينات العملاء لديك');
      expect(find.text('مبالغ مخصومة من التأمين'), findsOneWidget);
      expect(
        find.text('تعويض عن أضرار أو مخالفات، ويدخل في صافي النقد'),
        findsOneWidget,
      );
      expect(
        find.text('مبالغ تُرد للعملاء، وليست من دخلك'),
        findsOneWidget,
      );
      expect(find.text('أمانة • خارج الإيرادات'), findsOneWidget);
      expect(
        find.text('إجمالي النقد لديك = الصافي بعد المصروفات + تأمينات العملاء'),
        findsOneWidget,
      );
      await tester.tap(find.text('تأمينات العملاء لديك'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await waitForText(tester, 'معلقة');
      expect(find.text('معلقة'), findsOneWidget);
      expect(find.text('السجل'), findsOneWidget);
      await tester.tap(find.text('السجل'));
      await tester.pump();
      await waitForText(tester, 'عميل اختبار');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });

  testWidgets('booking deposit field explains it is not a down payment', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.runAsync(() async {
      await tester.pumpWidget(
        const MaterialApp(
          locale: Locale('ar', 'SA'),
          supportedLocales: [Locale('ar', 'SA')],
          localizationsDelegates: [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: BookingManagerPage(),
        ),
      );
      await waitForText(tester, 'تسجيل حجز جديد');
      await tester.tap(find.text('تسجيل حجز جديد'));
      await waitForText(
        tester,
        'التأمين يُرد للعميل بعد الخروج، وهو غير العربون',
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });
}

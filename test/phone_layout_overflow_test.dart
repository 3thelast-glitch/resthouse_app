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
import 'package:resthouse_app/pages/ultimate_dashboard_page.dart';
import 'package:resthouse_app/theme/app_theme.dart';

void main() {
  final helper = DatabaseHelper.instance;
  late Directory directory;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await initializeDateFormatting('ar');
    await initializeDateFormatting('ar_AE');
    await initializeDateFormatting('ar_SA');
  });

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('resthouse_phone_layout_');
    await helper.configureDatabasePathForTesting(
      path.join(directory.path, 'test.db'),
    );
    await _seedRealisticData(helper);
  });

  tearDown(() async {
    await helper.clearTestingDatabase();
    await directory.delete(recursive: true);
  });

  const sizes = <Size>[Size(360, 800), Size(390, 844)];
  const scales = <double>[1.0, 2.0];

  for (final size in sizes) {
    for (final scale in scales) {
      testWidgets(
        'populated phone flows stay overflow-free at ${size.width}x${size.height} scale $scale',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(
            tester.platformDispatcher.clearTextScaleFactorTestValue,
          );

          await tester.runAsync(() async {
            await _pumpPage(tester, const UltimateDashboardPage());
            await _waitForText(tester, 'الصافي بعد المصروفات');
            _expectNoOverflow(tester, 'dashboard $size scale $scale');
            _expectHeroFullWidth(tester, size.width);
            await tester.ensureVisible(find.text('أمانة • خارج الإيرادات'));
            await tester.tap(find.text('أمانة • خارج الإيرادات'));
            await _waitForText(tester, 'معلقة');
            await _revealContaining(tester, 'فيصل بن خالد بن عبدالعزيز الدوسري');
            expect(find.text('معلقة'), findsOneWidget);
            _expectNoOverflow(tester, 'dashboard settlement $size scale $scale');
            // pumpWidget(MaterialApp) updates the existing Navigator, so the
            // pushed settlement route would stay on top and the next home
            // would render underneath with a parallax offset.
            await _popSettlement(tester);

            await _pumpPage(tester, const BookingManagerPage());
            const addBookingLabel = 'تسجيل حجز جديد';
            final addBooking = find.byKey(const ValueKey('addBookingButton'));
            await _waitForFinder(tester, addBooking);
            expect(addBooking, findsOneWidget);
            // Dialog-open reachability is proven by ui_accessibility_test,
            // which taps تسجيل حجز جديد at 390x600 and text scale 2.
            // The async load can rebuild and drop the measured element, so
            // keep the rect sampled while it was in bounds.
            final addBookingRect = await _waitForRectInBounds(
              tester,
              addBooking,
              size.width,
            );
            expect(addBookingRect, isNotNull);
            // Compact bookings pin the add-booking bar to the bottom; require
            // a horizontal on-screen intersection and a 40px tap target.
            expect(addBookingRect!.left, greaterThanOrEqualTo(0));
            expect(addBookingRect.right, lessThanOrEqualTo(size.width));
            expect(addBookingRect.bottom, greaterThan(0));
            expect(addBookingRect.top, lessThan(size.height));
            expect(addBookingRect.height, greaterThanOrEqualTo(40));
            expect(
              find.textContaining(addBookingLabel),
              findsWidgets,
              reason: 'phone bookings should show the add-booking label',
            );
            _expectNoOverflow(tester, 'bookings $size scale $scale');
            // Phone cards show the joined renter name. The selected calendar
            // day is today, so the long-name booking must occupy today or the
            // daily list stays empty and the name sits only on cards below
            // the calendar.
            // Directory tab is 'الحجوزات (${_bookings.length})' with Western
            // digits. The selected-day header is 'الحجوزات في تاريخ …'.
            await _waitForTextContaining(tester, 'الحجوزات');
            await _revealContaining(tester, 'العتيبي الطويل');
            await _revealContaining(tester, 'الإجمالي:');
            expect(
              find.textContaining('العتيبي الطويل'),
              findsWidgets,
            );
            _expectNoOverflow(tester, 'bookings cards $size scale $scale');

            await _pumpPage(tester, const FinancePage());
            await _waitForText(tester, 'الصافي بعد المصروفات');
            _expectNoOverflow(tester, 'finance $size scale $scale');
            _expectHeroFullWidth(tester, size.width);
            await tester.ensureVisible(find.text('أمانة • خارج الإيرادات'));
            await tester.tap(find.text('أمانة • خارج الإيرادات'));
            await _waitForText(tester, 'معلقة');
            await _revealContaining(tester, 'فيصل بن خالد بن عبدالعزيز الدوسري');
            expect(find.text('السجل'), findsOneWidget);
            _expectNoOverflow(tester, 'finance settlement $size scale $scale');
            await _popSettlement(tester);

            await _pumpPage(tester, const DepositSettlementsPage());
            await _waitForText(tester, 'معلقة');
            await _revealContaining(tester, 'فيصل بن خالد بن عبدالعزيز الدوسري');
            _expectNoOverflow(tester, 'settlement list $size scale $scale');
            await tester.tap(find.text('السجل'));
            await tester.pump();
            _expectNoOverflow(tester, 'settlement history $size scale $scale');

            await tester.pumpWidget(const SizedBox.shrink());
            await tester.pump();
          });
        },
        timeout: const Timeout(Duration(seconds: 90)),
      );
    }
  }

  for (final scale in scales) {
    testWidgets(
      'populated bookings stay overflow-free in landscape 844x390 scale $scale',
      (tester) async {
        const size = Size(844, 390);
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetViewInsets);
        addTearDown(
          tester.platformDispatcher.clearTextScaleFactorTestValue,
        );

        await tester.runAsync(() async {
          await _pumpPage(tester, const BookingManagerPage());
          final addBooking = find.byKey(const ValueKey('addBookingButton'));
          await _waitForFinder(tester, addBooking);
          expect(addBooking, findsOneWidget);

          final column = find.byKey(const ValueKey('bookingsCompactColumn'));
          expect(column, findsOneWidget);
          final columnRect = tester.getRect(column);
          expect(columnRect.width, lessThanOrEqualTo(600));
          expect(columnRect.left, greaterThanOrEqualTo(0));
          expect(columnRect.right, lessThanOrEqualTo(size.width));
          expect(
            columnRect.center.dx,
            closeTo(size.width / 2, 1),
          );

          final addBookingRect = await _waitForRectInBounds(
            tester,
            addBooking,
            size.width,
          );
          expect(addBookingRect, isNotNull);
          expect(addBookingRect!.left, greaterThanOrEqualTo(0));
          expect(addBookingRect.right, lessThanOrEqualTo(size.width));
          expect(addBookingRect.bottom, greaterThan(0));
          expect(addBookingRect.top, lessThan(size.height));
          expect(addBookingRect.bottom, lessThanOrEqualTo(size.height));
          expect(addBookingRect.height, greaterThanOrEqualTo(40));
          _expectNoOverflow(tester, 'landscape bookings $size scale $scale');

          await _waitForTextContaining(tester, 'الحجوزات');
          await _revealContaining(tester, 'العتيبي الطويل');
          await _revealContaining(tester, 'الإجمالي:');
          expect(find.textContaining('العتيبي الطويل'), findsWidgets);
          _expectNoOverflow(
            tester,
            'landscape bookings cards $size scale $scale',
          );

          tester.view.viewInsets = const FakeViewPadding(bottom: 240);
          await tester.pump(const Duration(milliseconds: 50));
          expect(
            addBooking,
            findsNothing,
            reason: 'keyboard should hide the pinned add-booking bar',
          );
          _expectNoOverflow(
            tester,
            'landscape bookings keyboard $size scale $scale',
          );

          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
        });
      },
      timeout: const Timeout(Duration(seconds: 90)),
    );
  }
}

Future<void> _seedRealisticData(DatabaseHelper helper) async {
  const renters = <Map<String, String>>[
    {
      'phone': '0501112233',
      'full_name': 'عبدالرحمن بن محمد العتيبي الطويل',
    },
    {
      'phone': '0559876543',
      'full_name': 'نورة بنت سعد بن عبدالله القحطاني',
    },
    {
      'phone': '0533332211',
      'full_name': 'فيصل بن خالد بن عبدالعزيز الدوسري',
    },
  ];
  for (final renter in renters) {
    await helper.insertRenter({
      'phone': renter['phone'],
      'full_name': renter['full_name'],
      'notes': 'ملاحظة طويلة للمستأجر تحتاج مساحة عرض كافية على الهاتف',
      'rating': 5,
    });
  }

  final today = DateTime.now();
  String iso(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  // Occupies today so the phone daily list and booking card both join
  // this phone to عبدالرحمن بن محمد العتيبي الطويل.
  final upcomingStart = today;
  final upcomingEnd = today.add(const Duration(days: 2));
  final upcomingId = await helper.insertBooking({
    'phone': '0501112233',
    'start_date': iso(upcomingStart),
    'end_date': iso(upcomingEnd),
    'total_price': 125000,
    'security_deposit': 15000,
    'status': DatabaseHelper.statusConfirmed,
    'deposit_status': DatabaseHelper.depositPending,
  });
  await helper.insertPayment({
    'booking_id': upcomingId,
    'amount': 50000,
    'paid_at': iso(today),
  });

  final secondStart = today.add(const Duration(days: 10));
  final secondEnd = today.add(const Duration(days: 12));
  await helper.insertBooking({
    'phone': '0559876543',
    'start_date': iso(secondStart),
    'end_date': iso(secondEnd),
    'total_price': 250500,
    'security_deposit': 20000,
    'status': DatabaseHelper.statusConfirmed,
    'deposit_status': DatabaseHelper.depositPending,
  });

  final ended = today.subtract(const Duration(days: 3));
  await helper.insertBooking({
    'phone': '0533332211',
    'start_date': iso(ended),
    'end_date': iso(ended),
    'total_price': 180000,
    'security_deposit': 12000,
    'status': DatabaseHelper.statusConfirmed,
    'deposit_status': DatabaseHelper.depositPending,
  });

  await helper.insertExpense({
    'description': 'صيانة المكيفات وتنظيف المسبح بعد الموسم',
    'amount': 13450,
    'date': iso(today),
    'category': 'صيانة',
  });
  await helper.insertExpense({
    'description': 'فاتورة الكهرباء والمياه للاستراحة',
    'amount': 8750,
    'date': iso(today.subtract(const Duration(days: 8))),
    'category': 'فواتير',
  });
}

Widget _app(Widget home) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light,
    locale: const Locale('ar', 'SA'),
    supportedLocales: const [Locale('ar', 'SA')],
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: home,
  );
}

Future<void> _pumpPage(WidgetTester tester, Widget home) async {
  await tester.pumpWidget(_app(home));
  await tester.pump(const Duration(milliseconds: 50));
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (find.byType(CircularProgressIndicator).evaluate().isNotEmpty &&
      DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pump(const Duration(milliseconds: 200));
}

Future<void> _waitForText(WidgetTester tester, String text) async {
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (find.text(text).evaluate().isEmpty &&
      DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(find.text(text), findsWidgets);
}

Future<void> _waitForTextContaining(WidgetTester tester, String text) async {
  final finder = find.textContaining(text);
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (finder.evaluate().isEmpty && DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(finder, findsWidgets);
}

Future<void> _waitForFinder(WidgetTester tester, Finder finder) async {
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (finder.evaluate().isEmpty && DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(finder, findsWidgets);
}

Future<void> _popSettlement(WidgetTester tester) async {
  tester.state<NavigatorState>(find.byType(Navigator).first).pop();
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (find.byType(DepositSettlementsPage).evaluate().isNotEmpty &&
      DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(find.byType(DepositSettlementsPage), findsNothing);
}

Future<Rect?> _waitForRectInBounds(
  WidgetTester tester,
  Finder finder,
  double width,
) async {
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (DateTime.now().isBefore(deadline)) {
    if (finder.evaluate().isNotEmpty) {
      final rect = tester.getRect(finder);
      if (rect.left >= 0 && rect.right <= width) {
        return rect;
      }
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await tester.pump(const Duration(milliseconds: 50));
  }
  return null;
}

Future<void> _revealContaining(WidgetTester tester, String text) async {
  final finder = find.textContaining(text);
  final deadline = DateTime.now().add(const Duration(seconds: 8));
  while (finder.evaluate().isEmpty && DateTime.now().isBefore(deadline)) {
    final scrollables = find.byType(Scrollable);
    if (scrollables.evaluate().isNotEmpty) {
      await tester.drag(scrollables.first, const Offset(0, -280));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(finder, findsWidgets, reason: 'expected to find text containing "$text"');
  await tester.ensureVisible(finder.first);
  await tester.pump(const Duration(milliseconds: 50));
}

void _expectNoOverflow(WidgetTester tester, String reason) {
  final overflow = <Object>[];
  Object? exception;
  while ((exception = tester.takeException()) != null) {
    overflow.add(exception!);
  }
  expect(
    overflow.where((error) => error.toString().contains('overflowed')),
    isEmpty,
    reason: '$reason overflow=$overflow',
  );
  expect(overflow, isEmpty, reason: '$reason exceptions=$overflow');
}

void _expectHeroFullWidth(WidgetTester tester, double screenWidth) {
  final hero = find.ancestor(
    of: find.text('الصافي بعد المصروفات'),
    matching: find.byType(Card),
  );
  expect(hero, findsWidgets);
  final width = tester.getSize(hero.first).width;
  expect(width, greaterThan(screenWidth - 40));
}

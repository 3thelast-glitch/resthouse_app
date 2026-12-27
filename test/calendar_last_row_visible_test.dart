import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:resthouse_app/database_helper.dart';
import 'package:resthouse_app/pages/booking_manager_page.dart';
import 'package:resthouse_app/theme/app_theme.dart';

void main() {
  final helper = DatabaseHelper.instance;
  late Directory directory;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await initializeDateFormatting('ar');
    await initializeDateFormatting('ar_SA');
    await initializeDateFormatting('ar_AE');
  });

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('resthouse_calendar_row_');
    await helper.configureDatabasePathForTesting(
      path.join(directory.path, 'test.db'),
    );
  });

  tearDown(() async {
    await helper.clearTestingDatabase();
    await directory.delete(recursive: true);
  });

  String iso(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  Future<void> waitForFinder(WidgetTester tester, Finder finder) async {
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (finder.evaluate().isEmpty && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await tester.pump();
    }
    expect(finder, findsWidgets);
  }

  Finder mainCalendarDayFinder(WidgetTester tester, DateTime day) {
    final dayKey = ValueKey('calendarDay-${iso(day)}');
    final calendarFinder = find.byKey(const ValueKey('mainCalendar'));
    return find.descendant(
      of: calendarFinder,
      matching: find.byElementPredicate((element) {
        if (element.widget.key != dayKey) {
          return false;
        }
        final cellWidget = element.widget;
        if (cellWidget is Opacity && cellWidget.opacity != 1.0) {
          return false;
        }
        final cellBox = element.renderObject;
        final calendars = calendarFinder.evaluate();
        if (cellBox is! RenderBox || !cellBox.hasSize || calendars.length != 1) {
          return false;
        }
        final calendarBox = calendars.single.renderObject;
        if (calendarBox is! RenderBox || !calendarBox.hasSize) {
          return false;
        }
        final cellRect = cellBox.localToGlobal(Offset.zero) & cellBox.size;
        final calendarRect =
            calendarBox.localToGlobal(Offset.zero) & calendarBox.size;
        return calendarRect.overlaps(cellRect);
      }),
    );
  }

  Widget bookingsApp() {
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
      home: const BookingManagerPage(),
    );
  }

  Future<void> expectLastDayAboveBar(WidgetTester tester, Size size) async {
    await tester.pumpWidget(bookingsApp());
    await waitForFinder(
      tester,
      find.byKey(const ValueKey('calendarGregorianRange')),
    );
    await waitForFinder(
      tester,
      find.byKey(const ValueKey('bookingsPinnedActionBar')),
    );
    await waitForFinder(
      tester,
      find.byKey(const ValueKey('mainCalendar')),
    );

    final now = DateTime.now();
    final lastDay = DateTime(now.year, now.month + 1, 0);
    final lastDayFinder = mainCalendarDayFinder(tester, lastDay);
    await waitForFinder(tester, lastDayFinder);

    await tester.ensureVisible(lastDayFinder);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final cell = tester.getRect(lastDayFinder);
    final bar = tester.getRect(
      find.byKey(const ValueKey('bookingsPinnedActionBar')),
    );
    final scroll = tester.getRect(
      find.byKey(const ValueKey('bookingsCompactScroll')),
    );

    expect(cell.height, greaterThan(0));
    expect(cell.width, greaterThan(0));
    expect(cell.top, greaterThanOrEqualTo(scroll.top - 0.5));
    expect(cell.bottom, lessThanOrEqualTo(scroll.bottom + 0.5));
    expect(cell.bottom, lessThanOrEqualTo(bar.top + 0.5));
    expect(cell.top, greaterThanOrEqualTo(0));
    expect(cell.bottom, lessThanOrEqualTo(size.height));
    expect(find.text('تسجيل حجز جديد'), findsWidgets);
    expect(tester.takeException(), isNull);
  }

  testWidgets(
    'month calendar last day stays fully above the pinned bar at 390x844',
    (tester) async {
      const size = Size(390, 844);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.runAsync(() async {
        await expectLastDayAboveBar(tester, size);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    },
  );

  testWidgets(
    'month calendar last day stays fully above the pinned bar at 844x390',
    (tester) async {
      const size = Size(844, 390);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.runAsync(() async {
        await expectLastDayAboveBar(tester, size);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    },
  );
}

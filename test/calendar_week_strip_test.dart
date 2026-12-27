import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:table_calendar/table_calendar.dart';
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
    directory = await Directory.systemTemp.createTemp('resthouse_week_strip_');
    await helper.configureDatabasePathForTesting(
      path.join(directory.path, 'test.db'),
    );
  });

  tearDown(() async {
    await helper.clearTestingDatabase();
    await directory.delete(recursive: true);
  });

  Future<void> waitForHeader(WidgetTester tester) async {
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (find
            .byKey(const ValueKey('calendarGregorianRange'))
            .evaluate()
            .isEmpty &&
        DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await tester.pump();
    }
  }

  String iso(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  DateTime weekStart(DateTime day) {
    final local = DateTime(day.year, day.month, day.day);
    return local.subtract(Duration(days: local.weekday % 7));
  }

  Widget app() {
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

  testWidgets('week strip renders 7 days and tapping a day selects it', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.runAsync(() async {
      await tester.pumpWidget(app());
      await waitForHeader(tester);

      expect(find.byKey(const ValueKey('calendarWeekStrip')), findsOneWidget);
      final start = weekStart(DateTime.now());
      for (var i = 0; i < 7; i++) {
        final day = start.add(Duration(days: i));
        expect(find.byKey(ValueKey('weekStripDay-${iso(day)}')), findsOneWidget);
      }

      final target = start.add(const Duration(days: 1));
      await tester.tap(find.byKey(ValueKey('weekStripDay-${iso(target)}')));
      await tester.pump();
      expect(find.text('الحجوزات في تاريخ ${iso(target)}'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  testWidgets('month/week toggle switches the calendar format', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.runAsync(() async {
      await tester.pumpWidget(app());
      await waitForHeader(tester);

      CalendarFormat currentFormat() {
        final calendar = tester.widget(
          find.byKey(const ValueKey('mainCalendar')),
        );
        return (calendar as dynamic).calendarFormat as CalendarFormat;
      }

      expect(currentFormat(), CalendarFormat.month);

      await tester.tap(find.text('أسبوع'));
      await tester.pump();
      expect(currentFormat(), CalendarFormat.week);
      expect(
        find.byKey(const ValueKey('calendarGregorianRange')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('calendarHijriRange')), findsOneWidget);

      await tester.tap(find.text('شهر'));
      await tester.pump();
      expect(currentFormat(), CalendarFormat.month);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}

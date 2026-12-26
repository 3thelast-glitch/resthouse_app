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
  });

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('resthouse_calendar_');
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

  void expectCompleteRange(WidgetTester tester, Key key, String expected) {
    final finder = find.byKey(key);
    expect(finder, findsOneWidget);
    final text = tester.widget<Text>(finder);
    expect(text.data, expected);
    expect(text.overflow, isNot(TextOverflow.ellipsis));
    expect(text.data, isNot(contains('…')));
    expect(text.data, isNot(contains('➔')));
    final paragraph = tester.renderObject<RenderParagraph>(finder);
    expect(paragraph.didExceedMaxLines, isFalse);
    expect(paragraph.text.toPlainText(), expected);
  }

  testWidgets(
    'calendar header shows both complete ranges without truncation at 390dp',
    (tester) async {
      const size = Size(390, 844);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final expected = dualCalendarHeaderText(DateTime.now());

      await tester.runAsync(() async {
        await tester.pumpWidget(
          MaterialApp(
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
          ),
        );
        await waitForHeader(tester);

        expectCompleteRange(
          tester,
          const ValueKey('calendarGregorianRange'),
          expected.gregorianRange,
        );
        expectCompleteRange(
          tester,
          const ValueKey('calendarHijriRange'),
          expected.hijriRange,
        );

        final gregorian = tester.getRect(
          find.byKey(const ValueKey('calendarGregorianRange')),
        );
        final hijri = tester.getRect(
          find.byKey(const ValueKey('calendarHijriRange')),
        );
        expect(hijri.top, greaterThanOrEqualTo(gregorian.bottom - 0.5));
        expect(gregorian.left, greaterThanOrEqualTo(0));
        expect(gregorian.right, lessThanOrEqualTo(size.width));
        expect(hijri.left, greaterThanOrEqualTo(0));
        expect(hijri.right, lessThanOrEqualTo(size.width));
        expect(find.textContaining('➔'), findsNothing);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
      });
    },
  );
}

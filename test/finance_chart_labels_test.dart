import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:resthouse_app/database_helper.dart';
import 'package:resthouse_app/pages/finance_page.dart';
import 'package:resthouse_app/theme/app_theme.dart';
import 'package:resthouse_app/utils/money.dart';

void main() {
  final helper = DatabaseHelper.instance;
  late Directory directory;

  const monthNames = [
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    FinancePage.resetRememberedYearsForTesting();
    directory = await Directory.systemTemp.createTemp('resthouse_finance_labels_');
    await helper.configureDatabasePathForTesting(
      path.join(directory.path, 'test.db'),
    );
    await helper.insertRenter({
      'phone': '0500000000',
      'full_name': 'عميل الرسم',
    });
    final today = DateTime.now();
    final date =
        '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    await helper.insertBooking({
      'phone': '0500000000',
      'start_date': date,
      'end_date': date,
      'total_price': 1000,
    });
    await helper.insertExpense({
      'description': 'مصروف تشغيلي للاختبار',
      'amount': 100,
      'date': date,
      'category': 'مصاريف تشغيلية أخرى',
    });
  });

  tearDown(() async {
    FinancePage.resetRememberedYearsForTesting();
    await helper.clearTestingDatabase();
    await directory.delete(recursive: true);
  });

  Future<void> waitForFinder(WidgetTester tester, Finder finder) async {
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (finder.evaluate().isEmpty && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await tester.pump();
    }
    expect(finder, findsWidgets);
  }

  Widget financeApp() {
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
      home: const FinancePage(),
    );
  }

  testWidgets(
    'full-year finance bar chart month labels stay fully visible at 390dp',
    (tester) async {
      const size = Size(390, 844);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.runAsync(() async {
        await tester.pumpWidget(financeApp());
        await waitForFinder(tester, find.text('التقرير المالي للعمليات'));

        final fullYear = find.text('السنة كاملة');
        await waitForFinder(tester, fullYear);
        await tester.ensureVisible(fullYear);
        await tester.pump();
        await tester.tap(fullYear);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        await waitForFinder(tester, find.text('المقبوض والمصروفات'));
        await tester.ensureVisible(find.text('المقبوض والمصروفات'));
        await tester.pump();

        for (var month = 1; month <= 12; month++) {
          final label = find.byKey(ValueKey('financeBarMonthLabel-$month'));
          expect(label, findsOneWidget, reason: 'missing month $month label');
          expect(
            tester.widget<Text>(label).data,
            monthNames[month - 1],
          );

          final fitted = find.ancestor(
            of: label,
            matching: find.byType(FittedBox),
          );
          expect(fitted, findsOneWidget);
          await tester.ensureVisible(fitted.first);
          await tester.pump();
          final box = tester.getRect(fitted.first);
          expect(box.width, greaterThan(0));
          expect(box.height, greaterThan(0));
          expect(box.left, greaterThanOrEqualTo(-0.5));
          expect(box.right, lessThanOrEqualTo(size.width + 0.5));
          expect(box.top, greaterThanOrEqualTo(-0.5));
          expect(box.bottom, lessThanOrEqualTo(size.height + 0.5));

          final paragraph = tester.renderObject<RenderParagraph>(label);
          expect(paragraph.didExceedMaxLines, isFalse);
        }

        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    },
  );

  testWidgets(
    'pie legend shows the full long category name and amount at 360dp',
    (tester) async {
      const size = Size(360, 800);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final expected =
          'مصاريف تشغيلية أخرى: ${Money.format(100, withCurrency: true)}';

      await tester.runAsync(() async {
        await tester.pumpWidget(financeApp());
        await waitForFinder(tester, find.text('التقرير المالي للعمليات'));
        await waitForFinder(
          tester,
          find.text('توزيع المصاريف حسب التصنيف'),
        );
        await tester.ensureVisible(find.text('توزيع المصاريف حسب التصنيف'));
        await tester.pump();
        await waitForFinder(tester, find.text(expected));
        await tester.ensureVisible(find.text(expected));
        await tester.pump();

        final legend = find.text(expected);
        expect(legend, findsOneWidget);
        final text = tester.widget<Text>(legend);
        expect(text.data, expected);
        expect(text.overflow, isNot(TextOverflow.ellipsis));
        expect(text.data, isNot(contains('…')));
        expect(text.softWrap, isTrue);

        final paragraph = tester.renderObject<RenderParagraph>(legend);
        expect(paragraph.didExceedMaxLines, isFalse);
        expect(paragraph.text.toPlainText(), expected);

        final rect = tester.getRect(legend);
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(size.width));
        expect(rect.width, greaterThan(0));
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
      });
    },
  );
}

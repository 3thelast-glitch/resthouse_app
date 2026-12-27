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
    FinancePage.resetRememberedYearsForTesting();
    directory = await Directory.systemTemp.createTemp(
      'resthouse_finance_pdf_',
    );
    await helper.configureDatabasePathForTesting(
      path.join(directory.path, 'test.db'),
    );
    await helper.insertRenter({
      'phone': '0500000000',
      'full_name': 'عميل التقرير',
    });
    final today = DateTime.now();
    final date =
        '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    await helper.insertBooking({
      'phone': '0500000000',
      'start_date': date,
      'end_date': date,
      'total_price': 1000,
      'security_deposit': 200,
    });
  });

  tearDown(() async {
    FinancePage.resetRememberedYearsForTesting();
    await helper.clearTestingDatabase();
    await directory.delete(recursive: true);
  });

  Future<void> waitForFinance(WidgetTester tester) async {
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (find.text('التقرير المالي للعمليات').evaluate().isEmpty &&
        DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('التقرير المالي للعمليات'), findsOneWidget);
  }

  testWidgets('finance page shows the PDF export action', (tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.runAsync(() async {
      await tester.pumpWidget(const MaterialApp(home: FinancePage()));
      await waitForFinance(tester);
      expect(find.text('تصدير التقرير PDF'), findsOneWidget);
      expect(find.text('تقرير الإحصائيات'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
    });
  });
}

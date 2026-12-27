import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:resthouse_app/database_helper.dart';
import 'package:resthouse_app/pages/main_shell.dart';
import 'package:resthouse_app/theme/app_theme.dart';
import 'package:resthouse_app/utils/phone_input.dart';

void main() {
  final helper = DatabaseHelper.instance;
  late Directory directory;

  const renterName = 'نورة العتيبي';
  const renterPhone = '0501234567';

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('resthouse_renters_dir_');
    await helper.configureDatabasePathForTesting(
      path.join(directory.path, 'test.db'),
    );
    await helper.insertRenter({
      'phone': renterPhone,
      'full_name': renterName,
    });
    final today = DateTime.now();
    final date =
        '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    await helper.insertBooking({
      'phone': renterPhone,
      'start_date': date,
      'end_date': date,
      'total_price': 1000,
    });
  });

  tearDown(() async {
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

  testWidgets(
    'tapping the dashboard renters card lands on the renters list',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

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
            home: const MainShellPage(),
          ),
        );

        await waitForFinder(tester, find.text('العملاء المسجلين'));
        final card = find.byKey(const ValueKey('dashboardRentersCard'));
        await waitForFinder(tester, card);
        await tester.ensureVisible(card);
        await tester.pump();
        await tester.tap(card);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        await waitForFinder(tester, find.textContaining('قائمة المستأجرين'));
        await waitForFinder(tester, find.text(renterName));
        await tester.ensureVisible(find.text(renterName).first);
        await tester.pump();

        expect(find.text(renterName), findsWidgets);
        expect(
          find.textContaining(PhoneInput.display(renterPhone)),
          findsWidgets,
        );
        expect(find.textContaining('عدد الحجوزات: 1'), findsWidgets);
        expect(find.text('الحجوزات (1)'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
      });
    },
  );
}

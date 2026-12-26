import 'dart:io';
import 'package:flutter/material.dart';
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
    directory = await Directory.systemTemp.createTemp('resthouse_probe_');
    await helper.configureDatabasePathForTesting(path.join(directory.path, 'test.db'));
    await helper.insertRenter({'phone': '+966512345678', 'full_name': 'نورة القحطاني'});
    final today = DateTime.now();
    final date = '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    final db = await helper.database;
    await db.execute('PRAGMA foreign_keys = OFF');
    await db.insert('bookings', {'phone': '0512345678', 'start_date': date, 'end_date': date, 'total_price': 1000, 'security_deposit': 0, 'status': DatabaseHelper.statusConfirmed, 'deposit_status': DatabaseHelper.depositPending, 'is_demo': 0});
    await db.execute('PRAGMA foreign_keys = ON');
    print('PROBE: seeded');
  });
  tearDown(() async {
    await helper.clearTestingDatabase();
    await directory.delete(recursive: true);
  });
  testWidgets('booking card shows the renter name when the booking phone is a legacy 05 form', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    print('PROBE: body start');
    await tester.runAsync(() async {
      await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        locale: const Locale('ar', 'SA'),
        supportedLocales: const [Locale('ar', 'SA')],
        localizationsDelegates: const [GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
        home: const BookingManagerPage(),
      ));
      print('PROBE: pumped');
      await Future<void>.delayed(const Duration(seconds: 2));
      await tester.pump(const Duration(milliseconds: 50));
      print('PROBE: spinner present = ${find.byType(CircularProgressIndicator).evaluate().isNotEmpty}');
      print('PROBE: error present = ${find.text('تعذر تحميل البيانات').evaluate().isNotEmpty}');
      print('PROBE: name present = ${find.textContaining('نورة القحطاني').evaluate().isNotEmpty}');
      print('PROBE: unknown present = ${find.text('مستأجر غير معروف').evaluate().isNotEmpty}');
      expect(find.textContaining('نورة القحطاني'), findsWidgets);
      expect(find.text('مستأجر غير معروف'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
    });
    print('PROBE: runAsync done');
  });
}

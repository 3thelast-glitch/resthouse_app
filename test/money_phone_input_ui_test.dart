import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:resthouse_app/database_helper.dart';
import 'package:resthouse_app/pages/booking_manager_page.dart';
import 'package:resthouse_app/utils/money.dart';
import 'package:resthouse_app/utils/money_input.dart';
import 'package:resthouse_app/utils/phone_input.dart';
import 'package:resthouse_app/widgets/money_amount_field.dart';
import 'package:resthouse_app/widgets/phone_field.dart';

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
    directory = await Directory.systemTemp.createTemp('resthouse_money_ui_');
    await helper.configureDatabasePathForTesting(
      path.join(directory.path, 'test.db'),
    );
  });

  tearDown(() async {
    await helper.clearTestingDatabase();
    await directory.delete(recursive: true);
  });

  Future<void> pumpBounded(
    WidgetTester tester, {
    Duration step = const Duration(milliseconds: 50),
    int frames = 6,
  }) async {
    for (var i = 0; i < frames; i++) {
      await tester.pump(step);
    }
  }

  Future<void> waitForFinder(
    WidgetTester tester,
    Finder finder, {
    Duration timeout = const Duration(seconds: 5),
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (finder.evaluate().isEmpty && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await tester.pump();
    }
    expect(finder, findsWidgets);
  }

  Future<void> waitForText(WidgetTester tester, String text) {
    return waitForFinder(tester, find.text(text));
  }

  Widget bookingApp() {
    return const MaterialApp(
      locale: Locale('ar', 'SA'),
      supportedLocales: [Locale('ar', 'SA')],
      localizationsDelegates: [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: BookingManagerPage(),
    );
  }

  Future<void> openBookingDialog(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(bookingApp());
    await waitForText(tester, 'تسجيل حجز جديد');
    await waitForText(tester, 'قائمة المستأجرين (1)');
    await tester.tap(find.text('تسجيل حجز جديد'));
    await waitForText(tester, 'إضافة حجز جديد');
    await pumpBounded(tester);
  }

  Future<void> selectTestRenter(WidgetTester tester) async {
    final dropdown = find.byType(DropdownButtonFormField<String>);
    expect(dropdown, findsOneWidget);
    await tester.tap(dropdown);
    await pumpBounded(tester);
    final renterItem = find.textContaining('عميل اختبار');
    await waitForFinder(tester, renterItem);
    await tester.tap(renterItem.last);
    await pumpBounded(tester);
  }

  Future<void> enterMoney(WidgetTester tester, int index, String value) async {
    final field = find.descendant(
      of: find.byType(MoneyAmountField).at(index),
      matching: find.byType(TextField),
    );
    expect(field, findsOneWidget);
    await tester.enterText(field, value);
    await tester.pump();
  }

  testWidgets(
    'Arabic deposit ٣٠٠ saves 300 rather than 0',
    (tester) async {
      await tester.runAsync(() async {
        await helper.insertRenter({
          'phone': '0500000000',
          'full_name': 'عميل اختبار',
        });

        await openBookingDialog(tester);
        await selectTestRenter(tester);
        await enterMoney(tester, 0, '1000');
        await enterMoney(tester, 1, '٣٠٠');
        await tester.tap(find.text('حفظ الحجز'));
        await waitForText(tester, 'تم تسجيل الحجز بنجاح');

        final bookings = await helper.queryAllBookings();
        expect(bookings, hasLength(1));
        expect(bookings.single['total_price'], 1000);
        expect(bookings.single['security_deposit'], 300);
        expect(bookings.single['security_deposit'], isNot(0));

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });
    },
    timeout: const Timeout(Duration(seconds: 45)),
  );

  testWidgets(
    'invalid booking price blocks save and shows the field error',
    (tester) async {
      await tester.runAsync(() async {
        await helper.insertRenter({
          'phone': '0500000000',
          'full_name': 'عميل اختبار',
        });

        await openBookingDialog(tester);
        await selectTestRenter(tester);
        await enterMoney(tester, 0, '12,34');
        await enterMoney(tester, 1, '٣٠٠');
        await tester.tap(find.text('حفظ الحجز'));
        await waitForText(tester, MoneyInput.invalidMessage);

        expect(find.text(MoneyInput.invalidMessage), findsOneWidget);
        expect(find.text('إضافة حجز جديد'), findsOneWidget);
        expect(await helper.queryAllBookings(), isEmpty);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });
    },
    timeout: const Timeout(Duration(seconds: 45)),
  );

  testWidgets(
    'Arabic phone ٠٥... is stored as +9665xxxxxxxx',
    (tester) async {
      await tester.runAsync(() async {
        tester.view.physicalSize = const Size(1200, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(bookingApp());
        await waitForText(tester, 'مستأجر جديد');
        await tester.tap(find.text('مستأجر جديد'));
        await waitForText(tester, 'إضافة مستأجر جديد');

        await tester.enterText(find.byType(TextFormField).first, 'عميل عربي');
        await tester.enterText(
          find.descendant(
            of: find.byType(PhoneField),
            matching: find.byType(TextFormField),
          ),
          '٠٥١٢٣٤٥٦٧٨',
        );
        await tester.tap(find.text('إضافة'));
        await waitForText(tester, 'تمت إضافة المستأجر بنجاح');

        final renters = await helper.queryAllRenters();
        expect(renters, hasLength(1));
        expect(renters.single['phone'], '+966512345678');
        expect(
          PhoneInput.parse(renters.single['phone'] as String).canonical,
          '+966512345678',
        );

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });
    },
    timeout: const Timeout(Duration(seconds: 45)),
  );

  String isoDate(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  Future<void> insertActiveBooking({
    required String phone,
    double price = 1500.5,
    double deposit = 300,
  }) async {
    final start = DateTime.now().add(const Duration(days: 2));
    final end = DateTime.now().add(const Duration(days: 3));
    await helper.insertBooking({
      'phone': phone,
      'start_date': isoDate(start),
      'end_date': isoDate(end),
      'total_price': price,
      'security_deposit': deposit,
      'status': DatabaseHelper.statusConfirmed,
      'deposit_status': DatabaseHelper.depositPending,
    });
  }

  testWidgets(
    'rejected booking price edit leaves the stored amount unchanged',
    (tester) async {
      await tester.runAsync(() async {
        await helper.insertRenter({
          'phone': '0500000000',
          'full_name': 'عميل اختبار',
        });
        await insertActiveBooking(phone: '0500000000');

        tester.view.physicalSize = const Size(1200, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(bookingApp());
        await waitForText(tester, 'عميل اختبار');
        await tester.tap(find.byIcon(Icons.edit_outlined).first);
        await waitForText(tester, 'تعديل الحجز الحالي');

        await enterMoney(tester, 0, '12,34');
        await tester.tap(find.text('حفظ'));
        await waitForText(tester, MoneyInput.invalidMessage);

        final stored = (await helper.queryAllBookings()).single;
        expect(Money.toMinor(stored['total_price'] as num), 150050);
        expect(stored['total_price'], 1500.5);
        expect(find.text('تعديل الحجز الحالي'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });
    },
    timeout: const Timeout(Duration(seconds: 45)),
  );

  testWidgets(
    'booking money display-edit-save keeps the same minor units',
    (tester) async {
      await tester.runAsync(() async {
        await helper.insertRenter({
          'phone': '0500000000',
          'full_name': 'عميل اختبار',
        });
        await insertActiveBooking(phone: '0500000000', price: 1500.5, deposit: 300);

        tester.view.physicalSize = const Size(1200, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(bookingApp());
        await waitForText(tester, 'عميل اختبار');
        await tester.tap(find.byIcon(Icons.edit_outlined).first);
        await waitForText(tester, 'تعديل الحجز الحالي');
        expect(find.text('1,500.50'), findsOneWidget);
        expect(find.text('300.00'), findsOneWidget);

        await tester.tap(find.text('حفظ'));
        await waitForText(tester, 'تم تعديل بيانات الحجز بنجاح');

        final stored = (await helper.queryAllBookings()).single;
        expect(Money.toMinor(stored['total_price'] as num), 150050);
        expect(Money.toMinor(stored['security_deposit'] as num), 30000);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });
    },
    timeout: const Timeout(Duration(seconds: 45)),
  );

  testWidgets(
    'Saudi phone is shown locally and a name edit keeps the canonical value',
    (tester) async {
      await tester.runAsync(() async {
        await helper.insertRenter({
          'phone': '+966512345678',
          'full_name': 'عميل اختبار',
        });

        tester.view.physicalSize = const Size(1200, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(bookingApp());
        await waitForText(tester, 'قائمة المستأجرين (1)');
        await tester.tap(find.text('قائمة المستأجرين (1)'));
        await waitForFinder(
          tester,
          find.textContaining('هاتف: 051 234 5678'),
        );
        expect(find.textContaining('هاتف: 051 234 5678'), findsWidgets);
        expect(find.textContaining('051 234 5678'), findsWidgets);

        await tester.tap(find.byIcon(Icons.edit_outlined).first);
        await waitForText(tester, 'تعديل بيانات المستأجر');
        await tester.enterText(find.byType(TextFormField).first, 'اسم محدّث');
        await tester.tap(find.text('حفظ التعديلات'));
        await waitForText(tester, 'تم تحديث بيانات المستأجر بنجاح');

        final stored = (await helper.queryAllRenters()).single;
        expect(stored['full_name'], 'اسم محدّث');
        expect(stored['phone'], '+966512345678');

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });
    },
    timeout: const Timeout(Duration(seconds: 45)),
  );

  testWidgets(
    'duplicate canonical phone shows the existing renter name',
    (tester) async {
      await tester.runAsync(() async {
        await helper.insertRenter({
          'phone': '0500000000',
          'full_name': 'عميل أول',
        });

        tester.view.physicalSize = const Size(1200, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(bookingApp());
        await waitForText(tester, 'مستأجر جديد');
        await tester.tap(find.text('مستأجر جديد'));
        await waitForText(tester, 'إضافة مستأجر جديد');
        await tester.enterText(find.byType(TextFormField).first, 'عميل ثان');
        await tester.enterText(
          find.descendant(
            of: find.byType(PhoneField),
            matching: find.byType(TextFormField),
          ),
          '+966500000000',
        );
        await tester.tap(find.text('إضافة'));
        await waitForText(tester, 'هذا الرقم مسجل باسم عميل أول');

        expect(await helper.queryAllRenters(), hasLength(1));
        expect((await helper.queryAllRenters()).single['full_name'], 'عميل أول');

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });
    },
    timeout: const Timeout(Duration(seconds: 45)),
  );

  testWidgets(
    'editing a renter name is allowed when the stored phone is invalid',
    (tester) async {
      await tester.runAsync(() async {
        await helper.insertRenter({
          'phone': '12345',
          'full_name': 'هاتف قديم',
        });

        tester.view.physicalSize = const Size(1200, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(bookingApp());
        await waitForText(tester, 'قائمة المستأجرين (1)');
        await tester.tap(find.text('قائمة المستأجرين (1)'));
        await waitForText(tester, 'هاتف قديم');
        await tester.tap(find.byIcon(Icons.edit_outlined).first);
        await waitForText(tester, 'تعديل بيانات المستأجر');
        await tester.enterText(find.byType(TextFormField).first, 'اسم مصحح');
        await tester.tap(find.text('حفظ التعديلات'));
        await waitForText(tester, 'تم تحديث بيانات المستأجر بنجاح');

        final stored = (await helper.queryAllRenters()).single;
        expect(stored['full_name'], 'اسم مصحح');
        expect(stored['phone'], '12345');

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });
    },
    timeout: const Timeout(Duration(seconds: 45)),
  );
}

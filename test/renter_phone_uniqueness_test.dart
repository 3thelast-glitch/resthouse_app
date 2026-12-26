import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:resthouse_app/database_helper.dart';
import 'package:resthouse_app/utils/money.dart';
import 'package:resthouse_app/utils/money_input.dart';
import 'package:resthouse_app/utils/phone_input.dart';

void main() {
  final helper = DatabaseHelper.instance;
  late Directory directory;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('resthouse_phone_unique_');
    await helper.configureDatabasePathForTesting(
      path.join(directory.path, 'test.db'),
    );
  });

  tearDown(() async {
    await helper.clearTestingDatabase();
    await directory.delete(recursive: true);
  });

  Map<String, dynamic> renter(String phone, String name) => {
    'phone': phone,
    'full_name': name,
    'notes': '',
    'rating': 5,
  };

  test('insert keeps legacy 05 storage and rejects canonical duplicates', () async {
    await helper.insertRenter(renter('0511111111', 'مستأجر أول'));
    expect((await helper.queryAllRenters()).single['phone'], '0511111111');

    await expectLater(
      helper.insertRenter(renter('+966511111111', 'مستأجر ثان')),
      throwsA(
        isA<DuplicateRenterPhoneException>().having(
          (error) => error.message,
          'message',
          'هذا الرقم مسجل باسم مستأجر أول',
        ),
      ),
    );
    expect(await helper.queryAllRenters(), hasLength(1));
    expect((await helper.queryAllRenters()).single['full_name'], 'مستأجر أول');
  });

  test('update rejects a canonical collision and never merges rows', () async {
    await helper.insertRenter(renter('0511111111', 'مستأجر أول'));
    await helper.insertRenter(renter('0522222222', 'مستأجر ثان'));

    await expectLater(
      helper.updateRenter(
        renter('+966511111111', 'مستأجر ثان'),
        oldPhone: '0522222222',
      ),
      throwsA(
        isA<DuplicateRenterPhoneException>().having(
          (error) => error.existingName,
          'existingName',
          'مستأجر أول',
        ),
      ),
    );

    final renters = await helper.queryAllRenters();
    expect(renters, hasLength(2));
    expect(
      renters.map((row) => row['phone']).toSet(),
      {'0511111111', '0522222222'},
    );
  });

  test('name edit keeps a legacy or invalid stored phone unchanged', () async {
    await helper.insertRenter(renter('0511111111', 'اسم قديم'));
    await helper.updateRenter(
      renter('+966511111111', 'اسم جديد'),
      oldPhone: '0511111111',
    );
    var stored = (await helper.queryAllRenters()).single;
    expect(stored['full_name'], 'اسم جديد');
    expect(stored['phone'], '0511111111');

    await helper.insertRenter(renter('bad-phone', 'هاتف قديم'));
    await helper.updateRenter(
      renter('bad-phone', 'اسم بعد التعديل'),
      oldPhone: 'bad-phone',
    );
    stored = (await helper.queryAllRenters()).singleWhere(
      (row) => row['phone'] == 'bad-phone',
    );
    expect(stored['full_name'], 'اسم بعد التعديل');
    expect(stored['phone'], 'bad-phone');
  });

  test('rejected money parse does not rewrite a stored booking amount', () async {
    await helper.insertRenter(renter('0511111111', 'مستأجر أول'));
    final bookingId = await helper.insertBooking({
      'phone': '0511111111',
      'start_date': '2026-12-28',
      'end_date': '2026-12-29',
      'total_price': 1500.5,
      'security_deposit': 300,
      'status': DatabaseHelper.statusConfirmed,
      'deposit_status': DatabaseHelper.depositPending,
    });

    final rejected = MoneyInput.parse('12,34');
    expect(rejected.isValid, isFalse);
    if (rejected.isValid) {
      await helper.updateBooking({
        'id': bookingId,
        'phone': '0511111111',
        'start_date': '2026-12-28',
        'end_date': '2026-12-29',
        'total_price': rejected.riyals,
        'security_deposit': 300,
        'status': DatabaseHelper.statusConfirmed,
      });
    }

    final stored = (await helper.queryAllBookings()).single;
    expect(Money.toMinor(stored['total_price'] as num), 150050);
    expect(stored['total_price'], 1500.5);
  });

  test('formatted money and displayed phone round-trip to the same stored values', () {
    const price = 1500.5;
    final displayed = MoneyInput.format(price);
    expect(MoneyInput.parse(displayed).minor, Money.toMinor(price));

    const canonical = '+966512345678';
    final local = PhoneInput.display(canonical);
    expect(local, '051 234 5678');
    expect(PhoneInput.parse(local).canonical, canonical);
  });
}

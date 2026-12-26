import 'package:flutter_test/flutter_test.dart';
import 'package:resthouse_app/utils/phone_input.dart';

void main() {
  test('normalizes Saudi numbers to +9665xxxxxxxx', () {
    const canonical = '+966512345678';
    expect(PhoneInput.parse('0512345678').canonical, canonical);
    expect(PhoneInput.parse('512345678').canonical, canonical);
    expect(PhoneInput.parse('966512345678').canonical, canonical);
    expect(PhoneInput.parse('+966512345678').canonical, canonical);
    expect(PhoneInput.parse('٠٥١٢٣٤٥٦٧٨').canonical, canonical);
    expect(PhoneInput.parse('۰۵۱۲۳۴۵۶۷۸').canonical, canonical);
    expect(PhoneInput.parse('05 1234 5678').canonical, canonical);
    expect(PhoneInput.parse('05-1234-5678').canonical, canonical);
    expect(PhoneInput.parse('+966 51 234 5678').canonical, canonical);
    expect(PhoneInput.parse('00966512345678').canonical, canonical);
    expect(PhoneInput.parse('00966 512345678').canonical, canonical);
    expect(PhoneInput.parse('+966 0512345678').canonical, canonical);
    expect(PhoneInput.parse('+9660512345678').canonical, canonical);
    expect(PhoneInput.parse('051 234 5678').canonical, canonical);
  });

  test('keeps valid international numbers and rejects invalid input', () {
    expect(PhoneInput.parse('+14155552671').canonical, '+14155552671');
    expect(PhoneInput.parse('+12345678').canonical, '+12345678');
    expect(PhoneInput.parse('').isValid, isFalse);
    expect(PhoneInput.parse('').error, PhoneInput.invalidMessage);
    expect(PhoneInput.parse('', required: false).isEmpty, isTrue);
    expect(PhoneInput.parse('12345').isValid, isFalse);
    expect(PhoneInput.parse('0412345678').isValid, isFalse);
    expect(PhoneInput.parse('+1234567').isValid, isFalse);
    expect(PhoneInput.parse('+1234567890123456').isValid, isFalse);
    expect(PhoneInput.parse('05abcdefgh').isValid, isFalse);
    expect(PhoneInput.parse('+96651234').isValid, isFalse);
    expect(PhoneInput.parse('0096651234').isValid, isFalse);
    expect(PhoneInput.parse('+966412345678').isValid, isFalse);
    expect(PhoneInput.parse('+9665123456789').isValid, isFalse);
    expect(
      PhoneInput.invalidMessage,
      'أدخل رقم جوال صحيح مثل 0501234567، وللرقم الدولي ابدأ بـ + ورمز الدولة',
    );
  });

  test('displays local grouped Saudi numbers and matches Arabic queries', () {
    expect(PhoneInput.display('0512345678'), '051 234 5678');
    expect(PhoneInput.display('+966512345678'), '051 234 5678');
    expect(PhoneInput.display('0551234567'), '055 123 4567');
    expect(PhoneInput.sameNumber('0512345678', '+966512345678'), isTrue);
    expect(PhoneInput.matchesQuery('0512345678', '٠٥١٢'), isTrue);
    expect(PhoneInput.matchesQuery('+966512345678', '5123'), isTrue);
    expect(
      PhoneInput.parse(PhoneInput.display('+966512345678')).canonical,
      '+966512345678',
    );
    expect(
      PhoneInput.isUnchangedFromStored('051 234 5678', '+966512345678'),
      isTrue,
    );
    expect(PhoneInput.isUnchangedFromStored('12345', '12345'), isTrue);
    expect(PhoneInput.isUnchangedFromStored('0512345678', '12345'), isFalse);
  });
}

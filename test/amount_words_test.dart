import 'package:flutter_test/flutter_test.dart';
import 'package:resthouse_app/utils/amount_words.dart';

void main() {
  test('tafqeet covers zero, units, teens, hundreds, thousands, and millions', () {
    expect(AmountWords.tafqeet(0), 'صفر ريال سعودي فقط لا غير');
    expect(AmountWords.tafqeet(1), 'ريال سعودي واحد فقط لا غير');
    expect(AmountWords.tafqeet(11), 'أحد عشر ريال سعودي فقط لا غير');
    expect(AmountWords.tafqeet(100), 'مائة ريال سعودي فقط لا غير');
    expect(AmountWords.tafqeet(250), 'مائتان وخمسون ريال سعودي فقط لا غير');
    expect(
      AmountWords.tafqeet(1500),
      'ألف وخمسمائة ريال سعودي فقط لا غير',
    );
    expect(
      AmountWords.tafqeet(12500),
      'اثنا عشر ألف وخمسمائة ريال سعودي فقط لا غير',
    );
    expect(
      AmountWords.tafqeet(1325.50),
      'ألف وثلاثمائة وخمسة وعشرون ريال سعودي وخمسون هللة فقط لا غير',
    );
    expect(AmountWords.tafqeet(1000000), 'مليون ريال سعودي فقط لا غير');
  });

  test('whole amounts omit the halala clause', () {
    expect(AmountWords.tafqeet(1500.00), isNot(contains('هللة')));
    expect(AmountWords.tafqeet(20), 'عشرون ريال سعودي فقط لا غير');
  });
}

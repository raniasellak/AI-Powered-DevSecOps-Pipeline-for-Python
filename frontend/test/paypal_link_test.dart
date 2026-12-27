import 'package:flutter_test/flutter_test.dart';
import 'package:invoicepay_app/services/paypal_link.dart';

void main() {
  test('accepte paypal.com et ses vrais sous-domaines en https', () {
    expect(isTrustedPayPalUrl('https://www.sandbox.paypal.com/checkoutnow?token=1'), isTrue);
    expect(isTrustedPayPalUrl('https://paypal.com/approve'), isTrue);
    expect(isTrustedPayPalUrl('https://WWW.PAYPAL.COM/x'), isTrue);
  });

  test('refuse les faux domaines et les liens non https', () {
    expect(isTrustedPayPalUrl('https://fauxpaypal.com/approve'), isFalse);
    expect(isTrustedPayPalUrl('https://paypal.com.evil.io/approve'), isFalse);
    expect(isTrustedPayPalUrl('https://paypal.com@evil.io/approve'), isFalse);
    expect(isTrustedPayPalUrl('http://www.paypal.com/approve'), isFalse);
    expect(isTrustedPayPalUrl('javascript:alert(1)'), isFalse);
    expect(isTrustedPayPalUrl(''), isFalse);
    expect(isTrustedPayPalUrl(null), isFalse);
  });
}

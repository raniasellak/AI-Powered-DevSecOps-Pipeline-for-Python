import 'package:flutter_test/flutter_test.dart';
import 'package:invoicepay_app/main.dart';

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const InvoicePayApp());
    expect(find.text('InvoicePay'), findsWidgets);
  });
}

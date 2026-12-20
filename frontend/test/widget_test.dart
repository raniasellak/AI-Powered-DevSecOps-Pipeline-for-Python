import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:invoicepay_app/main.dart';

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    // Surface desktop large : la police de test (Ahem) est beaucoup plus
    // large que la vraie police web, il faut de la place pour le smoke test.
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const InvoicePayApp());
    expect(find.text('InvoicePay'), findsWidgets);
  });
}

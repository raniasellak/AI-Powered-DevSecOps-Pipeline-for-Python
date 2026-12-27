import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:invoicepay_mobile/services/api_service.dart';
import 'package:invoicepay_mobile/widgets/pdf_button.dart';

void main() {
  const pdf = [0x25, 0x50, 0x44, 0x46, 0xff, 0x00]; // « %PDF », puis du binaire

  Future<List<MethodCall>> pump(WidgetTester tester,
      {int status = 200, bool writeFails = false}) async {
    FlutterSecureStorage.setMockInitialValues({'access_token': 'a'});
    final calls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('invoicepay/files'), (call) async {
      calls.add(call);
      if (writeFails) throw PlatformException(code: 'write');
      return null;
    });
    final api = ApiService(client: MockClient((req) async {
      return req.url.path == '/v1/invoices/i1/pdf' && status == 200
          ? http.Response.bytes(pdf, 200)
          : http.Response('{"detail":"Accès refusé."}', status,
              headers: {'content-type': 'application/json; charset=utf-8'});
    }));
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: PdfButton(api: api, invoiceId: 'i1', number: 'INV-1'))));
    await tester.tap(find.text('Télécharger le PDF'));
    await tester.pumpAndSettle();
    return calls;
  }

  testWidgets('enregistre le PDF reçu, sans le modifier', (tester) async {
    final calls = await pump(tester);
    expect(calls.single.arguments['name'], 'INV-1.pdf');
    expect(calls.single.arguments['bytes'], pdf);
    expect(find.textContaining('Facture enregistrée'), findsOneWidget);
    expect(find.text('Télécharger le PDF'), findsOneWidget);
  });

  testWidgets('refus de l\'API : rien n\'est enregistré', (tester) async {
    final calls = await pump(tester, status: 403);
    expect(calls, isEmpty);
    expect(find.text('Accès refusé.'), findsOneWidget);
  });

  testWidgets('échec d\'écriture : message clair', (tester) async {
    await pump(tester, writeFails: true);
    expect(find.text('Impossible d\'enregistrer le fichier.'), findsOneWidget);
  });
}

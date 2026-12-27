import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:invoicepay_mobile/services/api_service.dart';
import 'package:invoicepay_mobile/widgets/verify_button.dart';

void main() {
  Future<void> verify(WidgetTester tester, Object body, int status) async {
    FlutterSecureStorage.setMockInitialValues({'access_token': 'a'});
    final api = ApiService(client: MockClient((req) async {
      expect('${req.method} ${req.url.path}', 'GET /v1/invoices/i1/verify');
      return http.Response(jsonEncode(body), status,
          headers: {'content-type': 'application/json; charset=utf-8'});
    }));
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: VerifyButton(api: api, invoiceId: 'i1'))));
    await tester.tap(find.text('Vérifier'));
    await tester.pumpAndSettle();
  }

  testWidgets('facture intègre : les trois empreintes sont affichées',
      (tester) async {
    await verify(tester, {
      'valid': true,
      'recomputed_hash': 'h',
      'stored_hash': 'h',
      'anchored_hash': 'h',
    }, 200);
    expect(find.text('Facture intègre'), findsOneWidget);
    expect(find.text('h'), findsNWidgets(3));
  });

  testWidgets('facture modifiée ou sans preuve : alerte', (tester) async {
    await verify(tester, {
      'valid': false,
      'recomputed_hash': 'x',
      'stored_hash': 'h',
      'anchored_hash': null,
    }, 200);
    expect(find.text('Intégrité compromise'), findsOneWidget);
    expect(find.text('—'), findsOneWidget);
  });

  testWidgets('refus de l\'API : message affiché', (tester) async {
    await verify(tester, {'detail': 'Facture introuvable'}, 404);
    expect(find.text('Facture introuvable'), findsOneWidget);
    expect(find.text('Facture intègre'), findsNothing);
  });
}

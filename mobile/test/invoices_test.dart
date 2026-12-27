import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:invoicepay_mobile/models/invoice_entry.dart';
import 'package:invoicepay_mobile/screens/invoices_screen.dart';
import 'package:invoicepay_mobile/services/api_service.dart';
import 'package:invoicepay_mobile/utils/format.dart';

Map<String, dynamic> entry(String number, String status, {bool used = false}) => {
      'mission': {
        'title': 'Mission $number',
        'status': status,
        'paid_at': status == 'paid' ? '2026-12-19T12:03:55' : null,
      },
      'invoice': {
        'id': 'id-$number',
        'number': number,
        'amount': 2000.0,
        'tax_rate': 0.2,
        'token_used': used,
        'created_at': '2026-12-18T10:00:00',
      },
      'blockchain_proof': {
        'content_hash': 'hash-$number',
        'tx_hash': 'tx-$number',
        'anchored_at': '2026-12-18T10:00:01',
      },
    };

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({'access_token': 'a'}));

  Future<List<String>> pump(
      WidgetTester tester, List<Map<String, dynamic>> entries) async {
    final calls = <String>[];
    final client = MockClient((req) async {
      calls.add('${req.method} ${req.url.path}');
      if (req.url.path.endsWith('/pay-link')) {
        return http.Response(
            jsonEncode({'pay_url': 'http://test/pay/x', 'expires_at': '2026-12-21T10:00:00Z'}),
            200);
      }
      return http.Response(jsonEncode(entries), 200);
    });
    await tester.pumpWidget(
        MaterialApp(home: InvoicesScreen(api: ApiService(client: client))));
    await tester.pumpAndSettle();
    return calls;
  }

  test('montants et statuts', () {
    final e = InvoiceEntry.fromJson(entry('A', 'invoiced'));
    expect([e.tax, e.total, e.statusLabel], [400, 2400, 'En attente']);
    expect(formatMad(1234567.5), '1 234 567,50 MAD');
    // lien ouvert mais paiement non confirmé : ni « payée », ni nouveau lien
    final opened = InvoiceEntry.fromJson(entry('B', 'invoiced', used: true));
    expect([opened.isPaid, opened.canCreatePayLink], [false, false]);
  });

  testWidgets('facture en attente : le bouton crée un lien', (tester) async {
    final calls = await pump(tester, [entry('A', 'invoiced')]);
    expect(calls, ['GET /v1/me/invoices']);
    expect(find.text('En attente'), findsOneWidget); // pastille
    expect(find.text('2 400,00 MAD TTC'), findsOneWidget);
    expect(find.text('2 000,00 MAD HT'), findsOneWidget);
    await tester.tap(find.text('Lien de paiement'));
    await tester.pumpAndSettle();
    expect(calls.last, 'POST /v1/invoices/id-A/pay-link');
    expect(find.text('http://test/pay/x'), findsOneWidget);
  });

  testWidgets('facture payée : pas de bouton, preuve dans le détail', (tester) async {
    await pump(tester, [entry('A', 'paid')]);
    expect(find.text('Lien de paiement'), findsNothing);
    await tester.tap(find.text('A'));
    await tester.pumpAndSettle();
    expect(find.text('400,00 MAD'), findsOneWidget);
    expect(find.text('2 400,00 MAD'), findsOneWidget);
    expect(find.text('tx-A'), findsOneWidget);
    expect(find.text('Lien de paiement'), findsNothing);
  });

  testWidgets('facture en attente : pas de preuve dans le détail', (tester) async {
    await pump(tester, [entry('A', 'invoiced')]);
    await tester.tap(find.text('A'));
    await tester.pumpAndSettle();
    expect(find.text('Preuve blockchain'), findsNothing);
    expect(find.text('Lien de paiement'), findsOneWidget);
  });
}

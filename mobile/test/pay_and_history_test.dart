import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:invoicepay_mobile/screens/history_screen.dart';
import 'package:invoicepay_mobile/screens/pay_link_screen.dart';
import 'package:invoicepay_mobile/services/api_service.dart';

final token = '${'a' * 32}.1797856968.JZn-Z_c.${'b' * 64}';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  Future<List<http.Request>> pay(
      WidgetTester tester, String link, http.Response response) async {
    final calls = <http.Request>[];
    final api = ApiService(client: MockClient((req) async {
      calls.add(req);
      return response;
    }));
    await tester.pumpWidget(MaterialApp(home: PayLinkScreen(api: api)));
    await tester.enterText(find.byType(TextFormField), link);
    await tester.tap(find.text('Utiliser ce lien'));
    await tester.pumpAndSettle();
    return calls;
  }

  test('seul un jeton bien formé est extrait du lien', () {
    expect(extractPayToken(' https://x.test/v1/pay/$token '), token);
    expect(extractPayToken(token), token);
    expect(extractPayToken('https://x.test/v1/pay/abc'), isNull);
    expect(extractPayToken('$token/../../auth/logout'), isNull);
  });

  testWidgets('lien valide : la facture reste en attente', (tester) async {
    final calls = await pay(
        tester,
        'https://autre-site.test/pay/$token',
        http.Response(
            jsonEncode({'number': 'INV-1', 'amount': 750.5, 'tax_rate': 0.2}), 200));
    expect(calls.single.method, 'POST');
    // l'adresse collée n'est jamais appelée, et aucun jeton de session n'est envoyé
    expect(calls.single.url.host, '10.0.2.2');
    expect(calls.single.headers.containsKey('Authorization'), isFalse);
    expect(find.text('900,60 MAD TTC'), findsOneWidget);
    expect(find.text('En attente'), findsOneWidget);
    expect(find.textContaining('pas encore payée'), findsOneWidget);
  });

  testWidgets('lien refusé : message du backend', (tester) async {
    await pay(tester, token,
        http.Response.bytes(utf8.encode('{"detail":"Lien déjà utilisé"}'), 400,
            headers: {'content-type': 'application/json; charset=utf-8'}));
    expect(find.text('Lien déjà utilisé'), findsOneWidget);
  });

  testWidgets('texte quelconque : aucun appel réseau', (tester) async {
    final calls = await pay(tester, 'bonjour', http.Response('', 500));
    expect(calls, isEmpty);
  });

  testWidgets('historique : missions payées, erreur puis nouvel essai', (tester) async {
    var fail = true;
    final api = ApiService(client: MockClient((req) async {
      expect(req.url.path, '/v1/me/history');
      if (fail) return http.Response('', 500);
      return http.Response(
          jsonEncode([
            {
              'mission': {'title': 'Site web', 'status': 'paid', 'paid_at': '2026-12-19T12:00:00'},
              'invoice': {'id': '1', 'number': 'INV-1', 'amount': 100, 'tax_rate': 0.2},
              'blockchain_proof': null,
            },
          ]),
          200);
    }));
    await tester.pumpWidget(MaterialApp(home: HistoryScreen(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('Erreur du serveur (500).'), findsOneWidget);
    fail = false;
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    expect(find.text('Site web · payée le 19/12/2026'), findsOneWidget);
    expect(find.text('120,00 MAD TTC'), findsOneWidget);
  });
}

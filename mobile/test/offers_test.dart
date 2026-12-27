import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:invoicepay_mobile/screens/my_applications_screen.dart';
import 'package:invoicepay_mobile/screens/offers_screen.dart';
import 'package:invoicepay_mobile/services/api_service.dart';

Map<String, dynamic> offer(String id, String title, String category) => {
      'id': id,
      'title': title,
      'description': 'Description de la mission',
      'category': category,
      'budget': '1800.00',
      'delivery_days': 10,
      'application_deadline': null,
    };

http.Response json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status);

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({'access_token': 'a'}));

  testWidgets('offres : recherche, puis candidature envoyée', (tester) async {
    Map<String, dynamic>? sent;
    final api = ApiService(client: MockClient((req) async {
      if (req.method == 'POST' && req.url.path == '/offers/o1/applications') {
        sent = jsonDecode(req.body) as Map<String, dynamic>;
        return json({}, 201);
      }
      return json([offer('o1', 'Site vitrine', 'Web'), offer('o2', 'Logo', 'Design')]);
    }));
    await tester.pumpWidget(MaterialApp(home: OffersScreen(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('2 offres'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), 'vitrine');
    await tester.pumpAndSettle();
    expect(find.text('Logo'), findsNothing);

    await tester.tap(find.text('Site vitrine'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Postuler'));
    await tester.pumpAndSettle();
    final send = find.text('Envoyer ma candidature');
    await tester.ensureVisible(send);
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(find.text('Au moins 10 caractères.'), findsOneWidget);
    expect(sent, isNull);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Bonjour, je suis disponible.');
    await tester.enterText(fields.at(1), '1750,50');
    await tester.ensureVisible(send);
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(sent, {
      'message': 'Bonjour, je suis disponible.',
      'proposed_amount': '1750.50',
      'delivery_days': 10,
    });
    expect(find.textContaining('Candidature envoyée'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    final search = tester.widget<EditableText>(find.byType(EditableText));
    expect(search.focusNode.hasFocus, isFalse,
        reason: 'le clavier ne doit pas se rouvrir au retour');
  });

  testWidgets('candidatures : statut, et offre qui n\'est plus publique',
      (tester) async {
    final api = ApiService(client: MockClient((req) async {
      if (req.url.path != '/applications/me') {
        return json({'detail': 'Ressource introuvable.'}, 404);
      }
      return json([
        {
          'offer_id': 'o1',
          'proposed_amount': '1750.50',
          'delivery_days': 10,
          'status': 'accepted',
          'created_at': '2026-12-19T10:00:00',
        }
      ]);
    }));
    await tester.pumpWidget(MaterialApp(home: MyApplicationsScreen(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('Offre clôturée'), findsOneWidget);
    expect(find.text('Retenue'), findsOneWidget);
    expect(find.textContaining('1 750,50 MAD'), findsOneWidget);
  });
}

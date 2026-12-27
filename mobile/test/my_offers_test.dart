import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:invoicepay_mobile/screens/my_offers_screen.dart';
import 'package:invoicepay_mobile/services/api_service.dart';

void main() {
  Map<String, dynamic> offer(String status) => {
        'id': 'o1',
        'title': 'Logo Atlas',
        'budget': '1800.50',
        'delivery_days': 10,
        'category': null,
        'application_deadline': null,
        'status': status,
      };

  /// Sert les offres et enregistre les écritures (« chemin corps »).
  Future<List<String>> pump(WidgetTester tester,
      {List<Map<String, dynamic>> offers = const [],
      bool organisation = true,
      bool remembered = true,
      int publishStatus = 200}) async {
    const atlas = '{"id":"org1","name":"Atlas","owner_id":"moi"}';
    tester.view.physicalSize = const Size(1080, 3600);
    addTearDown(tester.view.resetPhysicalSize);
    FlutterSecureStorage.setMockInitialValues(
        {'access_token': 'a', if (organisation && remembered) 'organisation_moi': 'org1'});
    final writes = <String>[];
    final api = ApiService(client: MockClient((req) async {
      if (req.method == 'POST') {
        writes.add('${req.url.path} ${req.body}'.trim());
        return req.url.path.endsWith('/publish')
            ? http.Response('{"detail":"Refus du serveur"}', publishStatus)
            : http.Response('{"id":"o2"}', 201);
      }
      return http.Response(
          switch (req.url.path) {
            '/organisations/mine' => organisation ? '[$atlas]' : '[]',
            final p when p.endsWith('/offers') => jsonEncode(offers),
            _ => atlas,
          },
          200);
    }));
    await tester.pumpWidget(
        MaterialApp(home: MyOffersScreen(api: api, userId: 'moi')));
    await tester.pumpAndSettle();
    return writes;
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  Future<void> fill(WidgetTester tester) async {
    await tap(tester, 'Nouvelle offre');
    for (final (label, value) in [
      ('Titre de la mission', 'Logo Atlas'),
      ('Description', 'Un logo simple et propre.'),
      ('Budget (MAD)', '1800,50'),
      ('Délai de livraison (jours)', '10'),
    ]) {
      await tester.enterText(find.widgetWithText(TextFormField, label), value);
    }
  }

  testWidgets('créer et publier une offre', (tester) async {
    final writes = await pump(tester);
    await fill(tester);
    await tap(tester, 'Publier l\'offre');
    expect(writes, [
      '/offers {"organization_id":"org1","title":"Logo Atlas",'
          '"description":"Un logo simple et propre.","budget":"1800.50",'
          '"delivery_days":10}',
      '/offers/o2/publish',
    ]);
    expect(find.text('Offre publiée.'), findsOneWidget);
  });

  testWidgets('publication refusée : le brouillon n\'est pas créé deux fois',
      (tester) async {
    final writes = await pump(tester, publishStatus: 409);
    await fill(tester);
    await tap(tester, 'Publier l\'offre');
    expect(writes.length, 2);
    expect(find.textContaining('pas publié : Refus du serveur'), findsOneWidget);
    expect(find.text('Publier l\'offre'), findsNothing); // formulaire fermé
  });

  testWidgets('formulaire vide : rien n\'est envoyé', (tester) async {
    final writes = await pump(tester);
    await tap(tester, 'Nouvelle offre');
    await tap(tester, 'Publier l\'offre');
    expect(find.text('Au moins 3 caractères.'), findsOneWidget);
    expect(find.text('Entre 1 et 365 jours.'), findsOneWidget);
    expect(writes, isEmpty);
  });

  testWidgets('publier un brouillon après confirmation', (tester) async {
    final writes = await pump(tester, offers: [offer('draft')]);
    await tap(tester, 'Publier');
    await tap(tester, 'Annuler');
    expect(writes, isEmpty);
    await tap(tester, 'Publier');
    await tester.tap(find.widgetWithText(FilledButton, 'Publier'));
    await tester.pumpAndSettle();
    expect(writes, ['/offers/o1/publish']);
  });

  testWidgets('organisation pas encore ouverte : la sienne est retrouvée',
      (tester) async {
    await pump(tester, remembered: false);
    expect(find.text('Nouvelle offre'), findsOneWidget);
    expect(await const FlutterSecureStorage().read(key: 'organisation_moi'),
        'org1');
  });

  testWidgets('sans organisation : invite à en choisir une', (tester) async {
    await pump(tester, organisation: false);
    expect(find.text('Nouvelle offre'), findsNothing);
    await tap(tester, 'Choisir une organisation');
    expect(find.text('Gestion des membres'), findsOneWidget);
  });
}

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:invoicepay_app/screens/home_screen.dart';
import 'package:invoicepay_app/screens/login_screen.dart';
import 'package:invoicepay_app/screens/mfa_screen.dart';
import 'package:invoicepay_app/services/api_service.dart';
import 'package:invoicepay_app/services/home_api.dart';

const _date = '2026-12-20T10:00:00Z';

Json _offer(String id, String title, {String status = 'published'}) => {
      'id': id, 'organization_id': 'org1', 'title': title,
      'description': 'Description', 'category': 'Web', 'budget': '950.00',
      'delivery_days': 10, 'status': status, 'created_at': _date,
    };

Json _invoice(String id, String status) => {
      'id': id, 'number': 'FAC-$id', 'amount': 1000.0, 'tax_rate': 0.2,
      'mission_title': 'Mission $id', 'mission_status': status,
      'created_at': _date,
    };

/// Réponses par jeton, comme l'API : chaque compte ne voit que ses données.
final Map<String, Map<String, Object>> _accounts = {
  'alice': {
    '/auth/me': {
      'email': 'alice@example.com', 'role': 'freelance',
      'display_name': 'Alice Martin', 'skills': 'Flutter, SQL',
    },
    '/offers': [_offer('o1', 'Site vitrine'), _offer('o2', 'Application Flutter')],
    '/applications/me': [
      {
        'id': 'a1', 'offer_id': 'o9', 'status': 'pending',
        'proposed_amount': '800.00', 'created_at': _date,
      },
      {
        'id': 'a2', 'offer_id': 'o8', 'status': 'accepted',
        'proposed_amount': '700.00', 'created_at': _date,
      }
    ],
    '/offers/o9': _offer('o9', 'Refonte logo'),
    '/missions': [
      {
        'id': 'm0', 'offer_id': 'o8', 'title': 'Offre devenue mission',
        'amount': '700.00', 'status': 'paid',
      }
    ],
    '/v1/invoices': [_invoice('A1', 'paid')],
    '/v1/me/invoices': [
      {'invoice': _invoice('A1', 'paid')}
    ],
    '/organisations/mine': [],
  },
  'bob': {
    '/auth/me': {
      'email': 'bob@example.com', 'role': 'entreprise', 'display_name': null,
    },
    '/missions': [
      {'id': 'm1', 'title': 'Audit réseau', 'amount': '500.00', 'status': 'delivered'}
    ],
    '/v1/invoices': [_invoice('B1', 'invoiced')],
    '/v1/me/invoices': [],
    '/organisations/mine': [
      {'id': 'org1', 'name': 'Atlas SARL'}
    ],
    '/organisations/org1/offers': [_offer('o5', 'Offre de Bob', status: 'draft')],
    '/offers/o5/applications': [
      {'id': 'a1'},
      {'id': 'a2'}
    ],
  },
};

http.Response _json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status);

Future<http.Response> _api(http.Request r) async {
  final path = r.url.path;
  if (path == '/auth/freelancers') return _json([]);
  if (path == '/auth/logout') return http.Response('', 204);
  if (path == '/auth/login') {
    final user = r.bodyFields['username']!.split('@').first;
    return _json(user == 'mfa'
        ? {'mfa_required': true, 'access_token': 'temp'}
        : {'access_token': user, 'refresh_token': 'r'});
  }
  if (path == '/auth/mfa/validate') {
    return _json({'access_token': 'alice', 'refresh_token': 'r'});
  }
  final account = _accounts[r.headers['Authorization']?.substring(7)];
  if (account == null) return _json({'detail': 'Non autorisé'}, 401);
  final body = account[path];
  return body == null ? _json({'detail': 'Interdit'}, 403) : _json(body);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Future<void> _withPage(WidgetTester tester, Future<void> Function() body,
    {String? token,
    Future<http.Response> Function(http.Request) api = _api,
    Size size = const Size(1920, 1080)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  FlutterSecureStorage.setMockInitialValues(
      token == null ? {} : {'access_token': token, 'refresh_token': 'r'});
  ApiService.connected.value = token != null;
  await http.runWithClient(() async {
    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    await _settle(tester);
    await body();
  }, () => MockClient(api));
}

Future<void> _login(WidgetTester tester, String email) async {
  await tester.tap(find.text('Login'));
  await _settle(tester);
  await tester.enterText(find.byType(TextFormField).at(0), email);
  await tester.enterText(find.byType(TextFormField).at(1), 'secret-de-test');
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await _settle(tester);
}

void _expectPublic() {
  for (final t in ['One Platform.', 'Infinite Talents.', 'Login', 'Get Started',
      '50K+', 'Hire Top Talent']) {
    expect(find.text(t), findsOneWidget, reason: t);
  }
  for (final t in ['Bonjour', 'Déconnexion', 'MES FACTURES']) {
    expect(find.text(t), findsNothing, reason: t);
  }
}

void _expectAlice() {
  expect(find.text('Alice.'), findsOneWidget);
  expect(find.text('Refonte logo'), findsOneWidget);
  // Dans les missions et, comme titre, dans les candidatures
  expect(find.text('Offre devenue mission'), findsNWidgets(2));
  expect(find.textContaining('Émise · Mission A1 · 1200.00 MAD TTC'), findsOneWidget);
  expect(find.text('💰 Facture payée · 1200.00 MAD'), findsOneWidget);
  expect(find.textContaining('Bob'), findsNothing);
  expect(find.textContaining('B1'), findsNothing);
}

void _expectBob() {
  expect(find.text('bob.'), findsOneWidget);
  expect(find.text('Offre de Bob'), findsOneWidget);
  expect(find.textContaining('2 candidatures reçues'), findsOneWidget);
  expect(find.textContaining('Reçue · Mission B1'), findsOneWidget);
  expect(find.textContaining('Facture payée ·'), findsNothing);
  expect(find.textContaining('Alice'), findsNothing);
  expect(find.textContaining('A1'), findsNothing);
}

void main() {
  tearDown(() => ApiService.connected.value = false);

  testWidgets('visiteur : page publique, aucune donnée de compte demandée',
      (tester) async {
    final paths = <String>[];
    await _withPage(tester, () async => _expectPublic(), api: (r) {
      paths.add(r.url.path);
      return _api(r);
    });
    expect(paths, ['/auth/freelancers']);
  });

  testWidgets('connexion, déconnexion, puis autre compte : données séparées',
      (tester) async {
    await _withPage(tester, () async {
      await _login(tester, 'alice@example.com');
      expect(find.byType(LoginScreen), findsNothing);
      _expectAlice();
      expect(find.text('Login'), findsNothing);

      await tester.tap(find.text('Déconnexion'));
      await _settle(tester);
      _expectPublic();
      expect(find.textContaining('Alice'), findsNothing);

      await _login(tester, 'bob@example.com');
      _expectBob();
    });
  });

  testWidgets('connexion avec MFA : même page, connectée', (tester) async {
    await _withPage(tester, () async {
      await _login(tester, 'mfa@example.com');
      expect(find.byType(MfaScreen), findsOneWidget);
      await tester.enterText(find.byType(EditableText).first, '123456');
      await _settle(tester);
      if (find.byType(MfaScreen).evaluate().isNotEmpty) {
        await tester.tap(find.text('Verify'));
        await _settle(tester);
      }
      _expectAlice();
    });
  });

  testWidgets('réponse tardive de l\'ancien compte : ignorée', (tester) async {
    final late = Completer<void>();
    await _withPage(tester, () async {
      expect(find.text('Chargement de votre espace…'), findsOneWidget);
      await ApiService.clearTokens();
      await _settle(tester);
      await ApiService.saveTokens('bob', 'r');
      late.complete();
      await _settle(tester);
      _expectBob();
    }, token: 'alice', api: (r) async {
      if (r.headers['Authorization'] == 'Bearer alice') await late.future;
      return _api(r);
    });
  });

  testWidgets('session refusée : retour à la page publique', (tester) async {
    await _withPage(tester, () async => _expectPublic(), token: 'inconnu');
    expect(await ApiService.getRefreshToken(), isNull);
  });

  testWidgets('serveur en panne : message, puis Réessayer', (tester) async {
    var down = true;
    await _withPage(tester, () async {
      expect(find.text('Vos données n\'ont pas pu être chargées.'), findsWidgets);
      expect(find.text('Déconnexion'), findsOneWidget);
      down = false;
      await tester.ensureVisible(find.text('Réessayer'));
      await tester.tap(find.text('Réessayer'));
      await _settle(tester);
      _expectAlice();
    }, token: 'alice', api: (r) async =>
        down ? http.Response('panne', 503) : _api(r));
  });

  testWidgets('un seul bloc en échec : les autres restent', (tester) async {
    await _withPage(tester, () async {
      expect(find.text('Chargement impossible.'), findsOneWidget);
      expect(find.text('Refonte logo'), findsOneWidget);
      expect(find.text('Vos missions'), findsOneWidget);
    }, token: 'alice', api: (r) async =>
        r.url.path == '/v1/invoices' ? http.Response('', 500) : _api(r));
  });

  testWidgets('déconnexion sans serveur : données effacées', (tester) async {
    await _withPage(tester, () async {
      await tester.tap(find.text('Déconnexion'));
      await _settle(tester);
      _expectPublic();
    }, token: 'alice', api: (r) async => r.url.path == '/auth/logout'
        ? throw http.ClientException('coupé')
        : _api(r));
    expect(await ApiService.getRefreshToken(), isNull);
  });

  test('offres : compétences entières d\'abord, ordre gardé ensuite', () {
    final offers = [
      _offer('1', 'Appli Javascript'),
      _offer('2', 'Backend Java'),
      _offer('3', 'Projet C++'),
    ];
    final r = HomeApi.rankOffers(offers, 'java, c++');
    expect(r.offers.map((o) => o['id']), ['2', '3', '1']);
    expect(r.matched, isTrue);
    final none = HomeApi.rankOffers(offers, null);
    expect(none.offers.map((o) => o['id']), ['1', '2', '3']);
    expect(none.matched, isFalse);
  });
}

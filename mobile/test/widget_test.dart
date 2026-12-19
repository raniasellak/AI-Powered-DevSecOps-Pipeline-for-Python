import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:invoicepay_mobile/screens/login_screen.dart';
import 'package:invoicepay_mobile/services/auth_service.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  Future<void> login(WidgetTester tester, MockClient client) async {
    await tester.pumpWidget(MaterialApp(
      home: LoginScreen(auth: AuthService(client: client)),
      routes: {'/invoices': (_) => const Scaffold(body: Text('FACTURES'))},
    ));
    await tester.enterText(find.byType(TextFormField).first, 'a@example.com');
    await tester.enterText(find.byType(TextFormField).last, 'mot-de-passe-test');
    await tester.tap(find.text('Sign In'));
    await tester.pumpAndSettle();
  }

  testWidgets('connexion réussie : jetons gardés, écran des factures', (tester) async {
    late http.Request sent;
    await login(tester, MockClient((req) async {
      sent = req;
      return http.Response(
          jsonEncode({'access_token': 'acces', 'refresh_token': 'refresh'}), 200);
    }));
    expect(sent.url.path, '/auth/login');
    expect(sent.bodyFields,
        {'username': 'a@example.com', 'password': 'mot-de-passe-test'});
    expect(find.text('FACTURES'), findsOneWidget);
    expect(await AuthService.getAccessToken(), 'acces');
  });

  testWidgets('mauvais mot de passe : message et aucun jeton', (tester) async {
    await login(tester, MockClient((_) async => http.Response('{}', 401)));
    expect(find.text('Identifiants invalides'), findsOneWidget);
    expect(await AuthService.getAccessToken(), isNull);
  });

  testWidgets('MFA : le jeton temporaire n\'est pas gardé', (tester) async {
    await login(tester, MockClient((_) async => http.Response(
        jsonEncode({'access_token': 'temp', 'refresh_token': '', 'mfa_required': true}),
        200)));
    expect(find.text('FACTURES'), findsNothing);
    expect(await AuthService.getAccessToken(), isNull);
  });

  test('déconnexion : jetons effacés même si le serveur est injoignable', () async {
    FlutterSecureStorage.setMockInitialValues(
        {'access_token': 'a', 'refresh_token': 'r'});
    await AuthService(client: MockClient((_) async => throw Exception('réseau')))
        .logout();
    expect(await AuthService.getAccessToken(), isNull);
  });
}

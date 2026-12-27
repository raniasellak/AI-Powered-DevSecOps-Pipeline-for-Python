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
      routes: {'/profile': (_) => const Scaffold(body: Text('PROFIL'))},
    ));
    await tester.enterText(find.byType(TextFormField).first, 'a@example.com');
    await tester.enterText(find.byType(TextFormField).last, 'mot-de-passe-test');
    await tester.tap(find.text('Sign In'));
    await tester.pumpAndSettle();
  }

  testWidgets('connexion réussie : jetons gardés, écran du profil', (tester) async {
    late http.Request sent;
    await login(tester, MockClient((req) async {
      sent = req;
      return http.Response(
          jsonEncode({'access_token': 'acces', 'refresh_token': 'refresh'}), 200);
    }));
    expect(sent.url.path, '/auth/login');
    expect(sent.bodyFields,
        {'username': 'a@example.com', 'password': 'mot-de-passe-test'});
    expect(find.text('PROFIL'), findsOneWidget);
    expect(await AuthService.getAccessToken(), 'acces');
  });

  testWidgets('touche Entrée du clavier : connexion', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: LoginScreen(
          auth: AuthService(
              client: MockClient((_) async => http.Response(
                  jsonEncode({'access_token': 'a', 'refresh_token': 'r'}),
                  200)))),
      routes: {'/profile': (_) => const Scaffold(body: Text('PROFIL'))},
    ));
    await tester.enterText(find.byType(TextFormField).first, 'a@example.com');
    await tester.enterText(find.byType(TextFormField).last, 'mot-de-passe-test');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('PROFIL'), findsOneWidget);
  });

  testWidgets('mauvais mot de passe : message et aucun jeton', (tester) async {
    await login(tester, MockClient((_) async => http.Response('{}', 401)));
    expect(find.text('Identifiants invalides'), findsOneWidget);
    expect(await AuthService.getAccessToken(), isNull);
  });

  testWidgets('MFA : code demandé avant d\'enregistrer les jetons',
      (tester) async {
    await login(tester, MockClient((req) async {
      if (req.url.path == '/auth/login') {
        return http.Response(
            jsonEncode({
              'access_token': 'temp',
              'refresh_token': '',
              'mfa_required': true
            }),
            200);
      }
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      return req.url.path == '/auth/mfa/validate' &&
              body['temp_token'] == 'temp' &&
              body['code'] == '123456'
          ? http.Response(
              jsonEncode({'access_token': 'acces', 'refresh_token': 'r'}), 200)
          : http.Response('{}', 401);
    }));
    expect(find.text('Two-Factor Authentication'), findsOneWidget);
    expect(await AuthService.getAccessToken(), isNull);

    await tester.enterText(find.byType(TextField).last, '000000');
    await tester.pumpAndSettle();
    expect(find.text('Code invalide ou expiré'), findsOneWidget);
    expect(await AuthService.getAccessToken(), isNull);

    await tester.enterText(find.byType(TextField).last, '123456');
    await tester.pumpAndSettle();
    expect(find.text('PROFIL'), findsOneWidget);
    expect(await AuthService.getAccessToken(), 'acces');
  });

  test('déconnexion : jetons effacés même si le serveur est injoignable', () async {
    FlutterSecureStorage.setMockInitialValues(
        {'access_token': 'a', 'refresh_token': 'r'});
    await AuthService(client: MockClient((_) async => throw Exception('réseau')))
        .logout();
    expect(await AuthService.getAccessToken(), isNull);
  });
}

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:invoicepay_mobile/screens/change_password_screen.dart';
import 'package:invoicepay_mobile/services/api_service.dart';

const current = 'Ancien-Mot-2026!';
const fresh = 'Nouveau-Mot-2026!';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues(
      {'access_token': 'a', 'refresh_token': 'r'}));

  Future<List<Map<String, dynamic>>> pump(WidgetTester tester) async {
    final bodies = <Map<String, dynamic>>[];
    final api = ApiService(client: MockClient((req) async {
      expect('${req.method} ${req.url.path}', 'POST /auth/change-password');
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      bodies.add(body);
      return body['current_password'] == current
          ? http.Response(
              '{"access_token":"a2","refresh_token":"r2","token_type":"bearer"}',
              200)
          : http.Response('{"detail":"Mot de passe actuel incorrect."}', 401);
    }));
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                  builder: (_) => ChangePasswordScreen(api: api))),
          child: const Text('ouvrir'),
        ),
      ),
    ));
    await tester.tap(find.text('ouvrir'));
    await tester.pumpAndSettle();
    return bodies;
  }

  Future<void> fill(WidgetTester tester, String old, String pass) async {
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), old);
    await tester.enterText(fields.at(1), pass);
    await tester.enterText(fields.at(2), pass);
    await tester.ensureVisible(find.text('Changer le mot de passe'));
    await tester.tap(find.text('Changer le mot de passe'));
    await tester.pumpAndSettle();
  }

  testWidgets('mauvais mot de passe actuel, puis changement réussi',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 3000);
    addTearDown(tester.view.resetPhysicalSize);
    final bodies = await pump(tester);

    await fill(tester, 'faux', fresh);
    expect(find.text('Mot de passe actuel incorrect.'), findsOneWidget);
    expect(find.text('Session expirée, reconnectez-vous.'), findsNothing);

    await fill(tester, current, fresh);
    expect(find.byType(ChangePasswordScreen), findsNothing);
    expect(bodies.last, {'current_password': current, 'new_password': fresh});
    // Les nouveaux jetons remplacent les anciens : l'appareil reste connecté.
    const storage = FlutterSecureStorage();
    expect(await storage.read(key: 'access_token'), 'a2');
    expect(await storage.read(key: 'refresh_token'), 'r2');
  });

  testWidgets('mot de passe faible ou identique : rien n\'est envoyé',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 3000);
    addTearDown(tester.view.resetPhysicalSize);
    final bodies = await pump(tester);
    await fill(tester, current, 'court');
    expect(find.text('Password does not meet all the rules'), findsOneWidget);
    await fill(tester, current, current);
    expect(find.text('Choisissez un mot de passe différent de l\'actuel.'),
        findsOneWidget);
    expect(bodies, isEmpty);
  });
}

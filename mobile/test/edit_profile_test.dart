import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:invoicepay_mobile/screens/profile_screen.dart';
import 'package:invoicepay_mobile/services/api_service.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({'access_token': 'a'}));

  testWidgets('profil public : seuls les champs modifiés sont envoyés',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 3000);
    addTearDown(tester.view.resetPhysicalSize);
    final user = <String, dynamic>{
      'id': 'u1',
      'email': 'a@example.com',
      'role': 'freelance',
      'is_email_verified': true,
      'totp_enabled': false,
      'created_at': '2026-12-19T12:00:00',
      'display_name': null,
      'bio': 'Ancienne bio',
      'location': null,
      'skills': null,
      'hourly_rate': null,
    };
    final patches = <Map<String, dynamic>>[];
    final api = ApiService(client: MockClient((req) async {
      if (req.method == 'PATCH') {
        expect(req.url.path, '/auth/me');
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        patches.add(body);
        user.addAll(body);
      }
      return http.Response(jsonEncode(user), 200);
    }));
    await tester.pumpWidget(MaterialApp(home: ProfileScreen(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('Ancienne bio'), findsOneWidget);

    await tester.tap(find.text('Modifier'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Nom affiché'), 'Ikram E.');
    await tester.enterText(find.widgetWithText(TextFormField, 'Bio'), '');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Compétences'), 'Flutter, Python');
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();

    expect(patches, [
      {'display_name': 'Ikram E.', 'bio': null, 'skills': 'Flutter, Python'}
    ]);
    // Retour sur le profil, mis à jour sans recharger.
    expect(find.text('Ikram E.'), findsOneWidget);
    expect(find.text('Flutter'), findsOneWidget);
    expect(find.text('Python'), findsOneWidget);
    expect(find.text('Ancienne bio'), findsNothing);
  });

  testWidgets('refus du serveur : message affiché, on reste sur l\'écran',
      (tester) async {
    final api = ApiService(
        client: MockClient((req) async => req.method == 'PATCH'
            ? http.Response(
                '{"detail":[{"msg":"String should have at most 20 characters"}]}',
                422)
            : http.Response(
                jsonEncode({
                  'id': 'u1',
                  'email': 'a@example.com',
                  'role': 'freelance',
                  'created_at': '2026-12-19T12:00:00',
                }),
                200)));
    await tester.pumpWidget(MaterialApp(home: ProfileScreen(api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Modifier'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Tarif horaire'), '300 MAD/h');
    await tester.ensureVisible(find.text('Enregistrer'));
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(
        find.text('String should have at most 20 characters'), findsOneWidget);
    expect(find.text('Modifier le profil'), findsOneWidget);
  });
}

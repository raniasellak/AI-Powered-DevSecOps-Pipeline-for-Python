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

  Future<void> pump(WidgetTester tester, http.Response response) async {
    final api = ApiService(client: MockClient((req) async {
      expect(req.headers['Authorization'], 'Bearer a');
      return response;
    }));
    await tester.pumpWidget(MaterialApp(home: ProfileScreen(api: api)));
    await tester.pumpAndSettle();
  }

  testWidgets('profil : compte et menu', (tester) async {
    await pump(
        tester,
        http.Response(
            jsonEncode({
              'email': 'a@example.com',
              'role': 'freelance',
              'is_email_verified': true,
              'totp_enabled': false,
              'created_at': '2026-12-19T12:00:00',
            }),
            200));
    for (final text in ['a@example.com', 'Vérifié', 'Désactivée', '19/12/2026']) {
      expect(find.text(text), findsOneWidget);
    }
  });

  testWidgets('session expirée : message clair', (tester) async {
    await pump(tester, http.Response('{"detail":"Non authentifie."}', 401));
    expect(find.text('Session expirée, reconnectez-vous.'), findsOneWidget);
  });
}

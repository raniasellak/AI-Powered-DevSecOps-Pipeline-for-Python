import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:invoicepay_mobile/screens/security_screen.dart';
import 'package:invoicepay_mobile/services/api_service.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({'access_token': 'a'}));

  testWidgets('MFA : activation puis désactivation avec un code',
      (tester) async {
    final calls = <String>[];
    final api = ApiService(client: MockClient((req) async {
      calls.add('${req.method} ${req.url.path}');
      if (req.url.path.endsWith('/setup')) {
        return http.Response('{"secret":"CLESECRETE"}', 200);
      }
      return (jsonDecode(req.body) as Map)['code'] == '123456'
          ? http.Response('', 204)
          : http.Response('{"detail":"Code TOTP invalide."}', 401);
    }));
    await tester.pumpWidget(MaterialApp(
        home: SecurityScreen(api: api, user: const {
      'email': 'a@example.com',
      'is_email_verified': true,
      'totp_enabled': false,
    })));
    expect(find.text('Niveau de sécurité : Bon'), findsOneWidget);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(find.text('CLESECRETE'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '000000');
    await tester.pumpAndSettle();
    expect(find.text('Code TOTP invalide.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '123456');
    await tester.pumpAndSettle();
    expect(find.text('Niveau de sécurité : Excellent'), findsOneWidget);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '123456');
    await tester.pumpAndSettle();
    expect(find.text('Niveau de sécurité : Bon'), findsOneWidget);
    expect(calls, [
      'POST /auth/mfa/setup',
      'POST /auth/mfa/confirm',
      'POST /auth/mfa/confirm',
      'DELETE /auth/mfa/disable',
    ]);
  });
}

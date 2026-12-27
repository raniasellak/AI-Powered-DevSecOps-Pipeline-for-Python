import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:invoicepay_mobile/screens/forgot_password_screen.dart';
import 'package:invoicepay_mobile/screens/register_screen.dart';
import 'package:invoicepay_mobile/services/api_service.dart';
import 'package:invoicepay_mobile/widgets/auth_widgets.dart';

void main() {
  const strong = 'Un-Bon-Mot-2-Passe';
  late List<http.Request> sent;
  setUp(() {
    sent = [];
    FlutterSecureStorage.setMockInitialValues({});
  });

  ApiService api([int status = 200, Object body = const {}]) =>
      ApiService(client: MockClient((req) async {
        sent.add(req);
        return http.Response.bytes(utf8.encode(jsonEncode(body)), status);
      }));

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  test('jeton extrait du lien ou collé seul, sinon refusé', () {
    expect(extractEmailToken('http://x/reset-password?token=aa.b-b.c_c'),
        'aa.b-b.c_c');
    expect(extractEmailToken(' aa.bb.cc '), 'aa.bb.cc');
    expect(extractEmailToken('http://example.com'), isNull);
    expect(extractEmailToken('aa.bb.cc/../me'), isNull);
  });

  testWidgets('inscription : rôle envoyé, puis e-mail à vérifier',
      (tester) async {
    await tester.pumpWidget(MaterialApp(home: RegisterScreen(api: api(201))));
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'a@example.com');
    await tester.enterText(fields.at(1), strong);
    await tester.enterText(fields.at(2), strong);
    await tap(tester, 'Entreprise');
    await tap(tester, 'Create Account');
    expect(sent.single.url.path, '/auth/register');
    expect(jsonDecode(sent.single.body),
        {'email': 'a@example.com', 'password': strong, 'role': 'entreprise'});
    expect(find.text('Account created!'), findsOneWidget);
  });

  testWidgets('inscription : mot de passe faible ou différent, rien envoyé',
      (tester) async {
    await tester.pumpWidget(MaterialApp(home: RegisterScreen(api: api())));
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'a@example.com');
    await tester.enterText(fields.at(1), 'court');
    await tester.enterText(fields.at(2), 'autre');
    await tap(tester, 'Create Account');
    expect(find.text('Password does not meet all the rules'), findsOneWidget);
    expect(find.text('Passwords do not match'), findsOneWidget);
    expect(sent, isEmpty);
  });

  testWidgets('mot de passe oublié : demande du lien puis nouveau mot de passe',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: ForgotPasswordScreen(api: api(), email: 'a@example.com')));
    await tap(tester, 'Send Reset Link');
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'http://x/reset-password?token=a.b.c');
    await tester.enterText(fields.at(1), strong);
    await tester.enterText(fields.at(2), strong);
    await tap(tester, 'Reset Password');
    expect(sent.map((r) => r.url.path),
        ['/auth/forgot-password', '/auth/reset-password']);
    expect(jsonDecode(sent.last.body),
        {'token': 'a.b.c', 'new_password': strong});
    expect(find.text('Password reset!'), findsOneWidget);
  });

  testWidgets('erreur : message du backend affiché', (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: ForgotPasswordScreen(
            api: api(400, {'detail': 'Lien expiré.'}),
            email: 'a@example.com')));
    await tap(tester, 'Send Reset Link');
    expect(find.text('Lien expiré.'), findsOneWidget);
  });
}

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:invoicepay_mobile/screens/startup_screen.dart';
import 'package:invoicepay_mobile/services/auth_service.dart';

void main() {
  Future<List<http.Request>> start(WidgetTester tester,
      Map<String, String> stored, Future<http.Response> Function() reply) async {
    FlutterSecureStorage.setMockInitialValues(Map.of(stored));
    final calls = <http.Request>[];
    final client = MockClient((req) {
      calls.add(req);
      return reply();
    });
    await tester.pumpWidget(MaterialApp(
      home: StartupScreen(auth: AuthService(client: client)),
      routes: {
        '/profile': (_) => const Scaffold(body: Text('PROFIL')),
        '/login': (_) => const Scaffold(body: Text('CONNEXION')),
      },
    ));
    await tester.pumpAndSettle();
    return calls;
  }

  const session = {'access_token': 'a1', 'refresh_token': 'r1'};

  testWidgets('session gardée : jetons renouvelés, accueil ouvert',
      (tester) async {
    final calls = await start(tester, session, () async => http.Response(
        jsonEncode({'access_token': 'a2', 'refresh_token': 'r2'}), 200));
    expect(calls.single.url.path, '/auth/refresh');
    expect(jsonDecode(calls.single.body), {'refresh_token': 'r1'});
    expect(find.text('PROFIL'), findsOneWidget);
    expect(await const FlutterSecureStorage().readAll(),
        {'access_token': 'a2', 'refresh_token': 'r2'});
  });

  testWidgets('aucune session : connexion, sans appel réseau', (tester) async {
    final calls =
        await start(tester, {}, () async => http.Response('{}', 200));
    expect(calls, isEmpty);
    expect(find.text('CONNEXION'), findsOneWidget);
  });

  testWidgets('session expirée ou révoquée : jetons effacés, connexion',
      (tester) async {
    await start(tester, session, () async => http.Response('{}', 401));
    expect(find.text('CONNEXION'), findsOneWidget);
    expect(await const FlutterSecureStorage().readAll(), isEmpty);
  });

  testWidgets('serveur injoignable : session gardée', (tester) async {
    await start(tester, session, () async => throw Exception('réseau'));
    expect(find.text('PROFIL'), findsOneWidget);
    expect(await const FlutterSecureStorage().readAll(), session);
  });
}

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:invoicepay_app/screens/profile_screen.dart' show AppShell;
import 'package:invoicepay_app/screens/home_screen.dart';
import 'package:invoicepay_app/screens/startup_screen.dart';
import 'package:invoicepay_app/services/api_service.dart';

String _jwt(Duration validity) {
  final exp = DateTime.now().add(validity).millisecondsSinceEpoch ~/ 1000;
  final body = base64Url.encode(utf8.encode(jsonEncode({'exp': exp})));
  return 'h.${body.replaceAll('=', '')}.s';
}

void _store(String access) => FlutterSecureStorage.setMockInitialValues(
    {'access_token': access, 'refresh_token': 'r0'});

void main() {
  setUp(() => ApiService.connected.value = false);

  final fresh = _jwt(const Duration(minutes: 15));
  final expired = _jwt(const Duration(minutes: -1));

  test('jeton valide : aucun renouvellement', () async {
    _store(fresh);
    await http.runWithClient(() async {
      expect(await ApiService.getAccessToken(), fresh);
    }, () => MockClient((_) async => throw StateError('appel inattendu')));
  });

  test('jeton expiré : un seul renouvellement pour des appels simultanés',
      () async {
    _store(expired);
    var calls = 0;
    await http.runWithClient(() async {
      final tokens = await Future.wait(
          List.generate(4, (_) => ApiService.getAccessToken()));
      expect(tokens, everyElement(fresh));
    }, () => MockClient((r) async {
          calls++;
          expect(r.url.path, '/auth/refresh');
          expect(jsonDecode(r.body), {'refresh_token': 'r0'});
          return http.Response(
              jsonEncode({'access_token': fresh, 'refresh_token': 'r1'}), 200);
        }));
    expect(calls, 1);
    expect(await ApiService.getRefreshToken(), 'r1');
  });

  test('renouvellement refusé : session effacée', () async {
    _store(expired);
    await http.runWithClient(() async {
      expect(await ApiService.restoreSession(), isFalse);
    }, () => MockClient((_) async => http.Response('{}', 401)));
    expect(await ApiService.getRefreshToken(), isNull);
    expect(ApiService.connected.value, isFalse);
  });

  test('serveur injoignable : session gardée', () async {
    _store(expired);
    await http.runWithClient(() async {
      expect(await ApiService.restoreSession(), isTrue);
    }, () => MockClient((_) async => throw http.ClientException('coupé')));
    expect(await ApiService.getRefreshToken(), 'r0');
  });

  for (final connected in [true, false]) {
    testWidgets(
        connected
            ? "démarrage avec session : ouvre l'espace connecté"
            : 'démarrage sans session : page publique avec Login',
        (tester) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      FlutterSecureStorage.setMockInitialValues(
          connected ? {'access_token': fresh, 'refresh_token': 'r0'} : {});
      await http.runWithClient(() async {
        await tester.pumpWidget(const MaterialApp(home: StartupScreen()));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
      }, () => MockClient((r) async => http.Response(
          r.url.path == '/auth/me' ? '{"email":"a@b.c","role":"freelance",'
                  '"is_email_verified":true,"totp_enabled":false,'
                  '"created_at":"2026-12-19T10:00:00"}' : '[]',
          200)));
      expect(find.byType(AppShell), connected ? findsOneWidget : findsNothing);
      expect(find.byType(HomeScreen), connected ? findsNothing : findsOneWidget);
      expect(find.text('Login'), connected ? findsNothing : findsOneWidget);
    });
  }
}

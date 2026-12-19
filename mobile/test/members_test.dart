import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:invoicepay_mobile/screens/members_screen.dart';
import 'package:invoicepay_mobile/services/api_service.dart';

const org = '11111111-2222-3333-4444-555555555555';
const me = 'aaaaaaaa-2222-3333-4444-555555555555';
const other = 'bbbbbbbb-2222-3333-4444-555555555555';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({'access_token': 'a'}));

  Future<List<String>> pump(WidgetTester tester, {String owner = me}) async {
    final calls = <String>[];
    final members = [
      {'id': 'x1', 'user_id': me, 'org_role': owner == me ? 'owner' : 'finance'}
    ];
    final api = ApiService(client: MockClient((req) async {
      if (req.method != 'GET') {
        calls.add('${req.method} ${req.url.path} ${req.body}');
      }
      if (req.method == 'DELETE') {
        members.removeLast();
        return http.Response('', 204);
      }
      if (req.url.path.endsWith('/members')) {
        if (req.method == 'POST') {
          members.add({'id': 'x2', 'user_id': other, 'org_role': 'finance'});
        }
        return http.Response(jsonEncode(members), 200);
      }
      return http.Response(
          jsonEncode({'id': org, 'name': 'Atlas', 'owner_id': owner}), 200);
    }));
    await tester.pumpWidget(
        MaterialApp(home: MembersScreen(api: api, userId: me)));
    await tester.pumpAndSettle();
    return calls;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('créer, inviter en finance, puis retirer', (tester) async {
    tester.view.physicalSize = const Size(1080, 3000);
    addTearDown(tester.view.resetPhysicalSize);
    final calls = await pump(tester);
    await tester.enterText(find.byType(TextFormField).last, 'Atlas');
    await tap(tester, find.text('Créer'));
    expect(find.text('Atlas · 1 membre(s)'), findsOneWidget);
    expect(find.byIcon(Icons.person_remove_outlined), findsNothing);

    await tester.enterText(
        find.widgetWithText(TextFormField, 'E-mail du membre'),
        'f@example.com');
    await tap(tester, find.text('Finance'));
    await tap(tester, find.text('Inviter'));
    expect(find.text('Utilisateur BBBBBBBB'), findsOneWidget);

    await tap(tester, find.byIcon(Icons.person_remove_outlined));
    await tap(tester, find.text('Retirer'));
    expect(find.text('Utilisateur BBBBBBBB'), findsNothing);
    for (final field
        in tester.widgetList<EditableText>(find.byType(EditableText))) {
      expect(field.focusNode.hasFocus, isFalse,
          reason: 'le clavier ne doit pas se rouvrir après la confirmation');
    }
    expect(calls, [
      'POST /organisations/ {"name":"Atlas"}',
      'POST /organisations/$org/members '
          '{"email":"f@example.com","org_role":"finance"}',
      'DELETE /organisations/$org/members/x2 ',
    ]);
  });

  testWidgets('identifiant invalide : rien envoyé ; simple membre : lecture',
      (tester) async {
    await pump(tester, owner: other);
    await tester.enterText(find.byType(TextFormField).first, '../auth/me');
    await tap(tester, find.text('Ouvrir'));
    expect(find.text('Cet identifiant n\'est pas valide.'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).first, org);
    await tap(tester, find.text('Ouvrir'));
    expect(find.text('Vous'), findsOneWidget);
    expect(find.text('Inviter un membre'), findsNothing);
  });
}

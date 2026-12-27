import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:invoicepay_mobile/screens/members_screen.dart';
import 'package:invoicepay_mobile/services/api_service.dart';

const org = '11111111-2222-3333-4444-555555555555';
const org2 = '22222222-2222-3333-4444-555555555555';
const me = 'aaaaaaaa-2222-3333-4444-555555555555';
const other = 'bbbbbbbb-2222-3333-4444-555555555555';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({'access_token': 'a'}));

  /// [mine] : organisations renvoyées par /organisations/mine.
  Future<List<String>> pump(
      WidgetTester tester, List<Map<String, dynamic>> mine) async {
    final calls = <String>[];
    final members = <String, List<Map<String, dynamic>>>{
      for (final o in mine)
        o['id'] as String: [
          {
            'id': 'x-${o['id']}',
            'user_id': me,
            'org_role': o['owner_id'] == me ? 'owner' : 'finance'
          }
        ],
    };
    final api = ApiService(client: MockClient((req) async {
      final path = req.url.path;
      calls.add(
          '${req.method} $path${req.method == 'GET' ? '' : ' ${req.body}'}');
      if (path == '/organisations/mine') {
        return http.Response(jsonEncode(mine), 200);
      }
      if (path == '/organisations/' && req.method == 'POST') {
        final created = {'id': org, 'name': 'Atlas', 'owner_id': me};
        mine.add(created);
        members[org] = [
          {'id': 'x1', 'user_id': me, 'org_role': 'owner'}
        ];
        return http.Response(jsonEncode(created), 201);
      }
      final id = req.url.pathSegments[1];
      if (req.method == 'DELETE') {
        members[id]!.removeLast();
        return http.Response('', 204);
      }
      if (path.endsWith('/members')) {
        if (req.method == 'POST') {
          members[id]!
              .add({'id': 'x2', 'user_id': other, 'org_role': 'finance'});
        }
        return http.Response(jsonEncode(members[id]), 200);
      }
      return http.Response(
          jsonEncode(mine.firstWhere((o) => o['id'] == id)), 200);
    }));
    await tester
        .pumpWidget(MaterialApp(home: MembersScreen(api: api, userId: me)));
    await tester.pumpAndSettle();
    return calls;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('aucune organisation : créer, inviter en finance, retirer',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 3000);
    addTearDown(tester.view.resetPhysicalSize);
    final calls = await pump(tester, []);
    expect(find.text('Aucune organisation. Créez-en une ci-dessous.'),
        findsOneWidget);

    await tester.enterText(find.byType(TextFormField).last, 'Atlas');
    await tap(tester, find.text('Créer'));
    expect(find.text('Atlas · 1 membre(s)'), findsOneWidget);
    expect(find.text('Propriétaire'), findsWidgets);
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
    expect(calls.where((c) => !c.startsWith('GET')), [
      'POST /organisations/ {"name":"Atlas"}',
      'POST /organisations/$org/members '
          '{"email":"f@example.com","org_role":"finance"}',
      'DELETE /organisations/$org/members/x2 ',
    ]);
  });

  testWidgets('mes organisations : la première s\'ouvre, on passe à l\'autre',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 3000);
    addTearDown(tester.view.resetPhysicalSize);
    await pump(tester, [
      {'id': org, 'name': 'Atlas', 'owner_id': other},
      {'id': org2, 'name': 'Rif Studio', 'owner_id': me},
    ]);
    // Simple membre d'Atlas : lecture seule, pas d'invitation.
    expect(find.text('Atlas · 1 membre(s)'), findsOneWidget);
    expect(find.text('Vous'), findsOneWidget);
    expect(find.text('Inviter un membre'), findsNothing);

    await tap(tester, find.text('Rif Studio'));
    expect(find.text('Rif Studio · 1 membre(s)'), findsOneWidget);
    expect(find.text('Inviter un membre'), findsOneWidget);
  });
}

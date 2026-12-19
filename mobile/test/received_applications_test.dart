import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:invoicepay_mobile/screens/received_applications_screen.dart';
import 'package:invoicepay_mobile/services/api_service.dart';

void main() {
  late List<Map<String, dynamic>> apps;
  late List<String> posts;

  Future<void> pump(WidgetTester tester, {String status = 'published'}) async {
    FlutterSecureStorage.setMockInitialValues({'access_token': 'a'});
    posts = [];
    apps = [
      for (final id in ['a1', 'a2'])
        {
          'id': id,
          'freelance_id': '${id}aaaaaa-0000',
          'message': 'Je suis disponible.',
          'proposed_amount': '1700.00',
          'delivery_days': 8,
          'status': 'pending',
          'created_at': '2026-12-19T10:00:00',
        }
    ];
    final api = ApiService(client: MockClient((req) async {
      if (req.method == 'POST') {
        posts.add(req.url.path);
        final accept = req.url.path.endsWith('/accept');
        apps[0]['status'] = accept ? 'accepted' : 'rejected';
        if (accept) apps[1]['status'] = 'rejected';
        return http.Response('{}', 200);
      }
      return http.Response(jsonEncode(apps), 200);
    }));
    await tester.pumpWidget(MaterialApp(
        home: ReceivedApplicationsScreen(api: api, offer: {
      'id': 'o1',
      'title': 'Logo',
      'budget': '1800.00',
      'status': status,
    })));
    await tester.pumpAndSettle();
  }

  Future<void> decide(WidgetTester tester, String action) async {
    await tester.tap(find.text(action).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmer'));
    await tester.pumpAndSettle();
  }

  testWidgets('retenir : une seule, plus aucune décision possible',
      (tester) async {
    await pump(tester);
    expect(find.text('Freelance A1AAAAAA'), findsOneWidget);
    await decide(tester, 'Retenir');
    expect(posts, ['/applications/a1/accept']);
    expect(find.text('Retenue'), findsOneWidget);
    expect(find.text('Refusée'), findsOneWidget);
    expect(find.text('Retenir'), findsNothing);
  });

  testWidgets('refuser : l\'autre candidature reste ouverte', (tester) async {
    await pump(tester);
    await decide(tester, 'Refuser');
    expect(posts, ['/applications/a1/reject']);
    expect(find.text('Retenir'), findsOneWidget);
  });

  testWidgets('offre annulée : lecture seule', (tester) async {
    await pump(tester, status: 'cancelled');
    expect(find.text('Retenir'), findsNothing);
    expect(find.text('Refuser'), findsNothing);
  });
}

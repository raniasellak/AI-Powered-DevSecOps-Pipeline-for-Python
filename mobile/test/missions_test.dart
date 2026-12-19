import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:invoicepay_mobile/screens/missions_screen.dart';
import 'package:invoicepay_mobile/services/api_service.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({'access_token': 'a'}));

  Map<String, dynamic> mission(String status, {String? approvedBy}) => {
        'id': 'm1',
        'title': 'Site vitrine',
        'amount': '1800.00',
        'freelance_id': 'moi',
        'delivery_days': 10,
        'status': status,
        'payment_approved_by_id': approvedBy,
        'created_at': '2026-12-19T10:00:00',
      };

  Future<List<String>> pump(
      WidgetTester tester, String userId, List<Map<String, dynamic>> states,
      {int status = 200}) async {
    final posts = <String>[];
    final api = ApiService(client: MockClient((req) async {
      if (req.method == 'POST') {
        posts.add(req.url.path);
        return http.Response('{}', status);
      }
      return http.Response(
          jsonEncode([states[posts.isEmpty ? 0 : states.length - 1]]), 200);
    }));
    await tester.pumpWidget(
        MaterialApp(home: MissionsScreen(api: api, userId: userId)));
    await tester.pumpAndSettle();
    return posts;
  }

  testWidgets('freelance : livre après confirmation seulement', (tester) async {
    final posts = await pump(
        tester, 'moi', [mission('pending'), mission('delivered')]);
    await tester.tap(find.text('Marquer comme livrée'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(posts, isEmpty);

    await tester.tap(find.text('Marquer comme livrée'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmer'));
    await tester.pumpAndSettle();
    expect(posts, ['/missions/m1/deliver']);
    expect(find.text('Livrée'), findsOneWidget);
    expect(find.text('Marquer comme livrée'), findsNothing);
  });

  testWidgets('entreprise : approbation refusée si le rôle n\'est pas finance',
      (tester) async {
    final posts =
        await pump(tester, 'autre', [mission('confirmed')], status: 403);
    await tester.tap(find.text('Approuver le paiement (finance)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmer'));
    await tester.pumpAndSettle();
    expect(posts, ['/missions/m1/approve-payment']);
    expect(find.text('Votre rôle ne permet pas cette action.'), findsOneWidget);
  });

  testWidgets('paiement déjà approuvé : plus d\'action', (tester) async {
    await pump(tester, 'autre', [mission('confirmed', approvedBy: 'f')]);
    expect(find.textContaining('Paiement approuvé'), findsOneWidget);
    expect(find.text('Approuver le paiement (finance)'), findsNothing);
  });
}

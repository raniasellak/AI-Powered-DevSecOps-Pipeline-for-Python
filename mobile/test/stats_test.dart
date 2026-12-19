import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:invoicepay_mobile/models/invoice_entry.dart';
import 'package:invoicepay_mobile/models/invoice_stats.dart';
import 'package:invoicepay_mobile/screens/stats_screen.dart';
import 'package:invoicepay_mobile/services/api_service.dart';

Map<String, dynamic> entry(String created, {String? paid}) => {
      'invoice': {
        'id': created,
        'number': created,
        'amount': 1000,
        'tax_rate': 0.2,
        'created_at': '${created}T12:00:00',
        'token_used': false,
      },
      'mission': {
        'title': 'Mission',
        'status': paid == null ? 'invoiced' : 'paid',
        'paid_at': paid == null ? null : '${paid}T12:00:00',
      },
      'blockchain_proof': null,
    };

final entries = [
  entry('2025-11-01', paid: '2025-11-05'), // année précédente
  entry('2026-11-20', paid: '2026-12-02'),
  entry('2026-12-10', paid: '2026-12-18'),
  entry('2026-12-15'),
];
final now = DateTime(2026, 12, 19, 15);

void main() {
  InvoiceStats stats(StatsPeriod period) =>
      InvoiceStats(entries.map(InvoiceEntry.fromJson).toList(), period, now);

  test('chaque période ne compte que ses factures et paiements', () {
    final week = stats(StatsPeriod.week);
    expect([week.revenue, week.issued, week.paidRate, week.averageDelay],
        [1200, 1, 0, 8]);
    final month = stats(StatsPeriod.month);
    expect([month.revenue, month.issued, month.paidRate, month.averageDelay],
        [2400, 2, 0.5, 10]);
    expect(stats(StatsPeriod.year).issued, 3);
  });

  test('revenus par mois de l\'année en cours', () {
    final monthly = stats(StatsPeriod.month).monthly;
    expect(monthly[10], 0); // novembre 2025 exclu
    expect(monthly[11], 2400);
  });

  test('aucune facture : pas de division par zéro', () {
    final empty = InvoiceStats([], StatsPeriod.month, now);
    expect(empty.revenue, 0);
    expect(empty.paidRate, isNull);
    expect(empty.averageDelay, isNull);
  });

  testWidgets('écran : change avec la période', (tester) async {
    FlutterSecureStorage.setMockInitialValues({'access_token': 'a'});
    final api = ApiService(
        client: MockClient((_) async => http.Response(jsonEncode(entries), 200)));
    await tester.pumpWidget(MaterialApp(home: StatsScreen(api: api, now: now)));
    await tester.pumpAndSettle();
    expect(find.text('2 400,00 MAD'), findsOneWidget);
    expect(find.text('50 %'), findsOneWidget);
    await tester.tap(find.text('7 jours'));
    await tester.pumpAndSettle();
    expect(find.text('1 200,00 MAD'), findsOneWidget);
    expect(find.text('0 %'), findsOneWidget);
  });
}

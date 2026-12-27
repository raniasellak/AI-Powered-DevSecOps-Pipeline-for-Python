import 'package:flutter/material.dart';

import '../models/invoice_entry.dart';
import '../screens/invoice_detail_screen.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import 'ip_widgets.dart';
import 'pay_link_dialog.dart';
import 'status_chip.dart';

/// Carte d'une facture ; un appui ouvre son détail.
class InvoiceCard extends StatelessWidget {
  final InvoiceEntry invoice;
  final ApiService api;
  const InvoiceCard({super.key, required this.invoice, required this.api});

  @override
  Widget build(BuildContext context) {
    final date = invoice.isPaid
        ? 'payée le ${formatDate(invoice.paidAt)}'
        : formatDate(invoice.createdAt);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GestureDetector(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => InvoiceDetailScreen(entry: invoice, api: api),
          ),
        ),
        child: IPCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(
                  child: Text(invoice.number,
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textColor(context))),
                ),
                StatusChip(
                    label: invoice.statusLabel, status: invoice.missionStatus),
              ]),
              const SizedBox(height: 4),
              Text('${invoice.missionTitle} · $date',
                  style: TextStyle(
                      fontSize: 12, color: AppTheme.textMutedColor(context))),
              const SizedBox(height: 10),
              Text('${formatMad(invoice.total)} TTC',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textColor(context))),
              Text('${formatMad(invoice.amount)} HT',
                  style: TextStyle(
                      fontSize: 12, color: AppTheme.textMutedColor(context))),
              if (invoice.canCreatePayLink) ...[
                const SizedBox(height: 12),
                IPButton(
                  height: 42,
                  onPressed: () => showPayLink(context, api, invoice.id),
                  child: const Text('Lien de paiement',
                      style: TextStyle(
                          color: Colors.white, fontWeight: FontWeight.w700)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../models/invoice_entry.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/ip_widgets.dart';
import '../widgets/pay_link_dialog.dart';
import '../widgets/pdf_button.dart';
import '../widgets/status_chip.dart';
import '../widgets/verify_button.dart';

/// Écran P3 — Détail d'une facture
class InvoiceDetailScreen extends StatelessWidget {
  final InvoiceEntry entry;
  final ApiService api;
  const InvoiceDetailScreen({super.key, required this.entry, required this.api});

  @override
  Widget build(BuildContext context) {
    final proof = entry.proof;
    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg(context),
      appBar: AppBar(title: const Text('Facture')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          IPCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Expanded(
                    child: Text(entry.number,
                        style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textColor(context))),
                  ),
                  StatusChip(
                      label: entry.statusLabel, status: entry.missionStatus),
                ]),
                const SizedBox(height: 4),
                Text(entry.missionTitle,
                    style: TextStyle(
                        fontSize: 13, color: AppTheme.textMutedColor(context))),
                const SizedBox(height: 20),
                _Line('Date', formatDate(entry.createdAt)),
                if (entry.isPaid) _Line('Payée le', formatDate(entry.paidAt)),
                const Divider(height: 28),
                _Line('Montant HT', formatMad(entry.amount)),
                _Line('TVA (${(entry.taxRate * 100).round()} %)',
                    formatMad(entry.tax)),
                _Line('Total TTC', formatMad(entry.total), bold: true),
              ],
            ),
          ),
          const SizedBox(height: 16),
          PdfButton(api: api, invoiceId: entry.id, number: entry.number),
          const SizedBox(height: 12),
          VerifyButton(api: api, invoiceId: entry.id),
          if (entry.canCreatePayLink) ...[
            const SizedBox(height: 16),
            IPButton(
              onPressed: () => showPayLink(context, api, entry.id),
              child: const Text('Lien de paiement',
                  style: TextStyle(
                      color: Colors.white, fontWeight: FontWeight.w700)),
            ),
          ],
          if (entry.isPaid && proof != null) ...[
            const SizedBox(height: 16),
            IPCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    const Icon(Icons.verified_outlined,
                        color: AppTheme.success, size: 20),
                    const SizedBox(width: 8),
                    Text('Preuve blockchain',
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textColor(context))),
                  ]),
                  const SizedBox(height: 12),
                  _Line('Ancrée le', formatDate(proof['anchored_at'] as String?)),
                  _Hash('Empreinte de la facture', proof['content_hash'] as String),
                  _Hash('Transaction', proof['tx_hash'] as String),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;
  const _Line(this.label, this.value, {this.bold = false});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label,
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
                    color: bold
                        ? AppTheme.textColor(context)
                        : AppTheme.textMutedColor(context))),
            Text(value,
                style: TextStyle(
                    fontSize: bold ? 16 : 14,
                    fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                    color: AppTheme.textColor(context))),
          ],
        ),
      );
}

class _Hash extends StatelessWidget {
  final String label;
  final String value;
  const _Hash(this.label, this.value);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: TextStyle(
                    fontSize: 12, color: AppTheme.textMutedColor(context))),
            const SizedBox(height: 3),
            SelectableText(value,
                style: TextStyle(
                    fontSize: 11,
                    fontFamily: 'monospace',
                    color: AppTheme.textColor(context))),
          ],
        ),
      );
}

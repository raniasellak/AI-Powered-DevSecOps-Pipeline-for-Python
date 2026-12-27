import 'package:flutter/material.dart';

import '../models/invoice_entry.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/invoice_card.dart';
import '../widgets/ip_widgets.dart';

/// Écran P3 — Historique des missions payées (dossier vérifiable)
class HistoryScreen extends StatefulWidget {
  final ApiService api;
  const HistoryScreen({super.key, this.api = const ApiService()});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  late Future<List<InvoiceEntry>> _history = widget.api.getHistory();

  Future<void> _reload() async {
    final next = widget.api.getHistory();
    setState(() { _history = next; });
    // l'erreur éventuelle est affichée par le FutureBuilder
    await next.then((_) {}, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppTheme.scaffoldBg(context),
        appBar: AppBar(title: const Text('Historique')),
        body: RefreshIndicator(
          onRefresh: _reload,
          child: FutureBuilder<List<InvoiceEntry>>(
            future: _history,
            builder: (_, snap) => ListView(
              padding: const EdgeInsets.all(16),
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                if (snap.connectionState != ConnectionState.done)
                  const Center(child: CircularProgressIndicator())
                else if (snap.hasError) ...[
                  ErrorBanner('${snap.error}'),
                  const SizedBox(height: 16),
                  OutlinedButton(
                      onPressed: _reload, child: const Text('Réessayer')),
                ] else if (snap.data!.isEmpty)
                  const Center(
                      child: Text('Aucune mission payée pour l\'instant.'))
                else
                  for (final entry in snap.data!)
                    InvoiceCard(invoice: entry, api: widget.api),
              ],
            ),
          ),
        ),
      );
}

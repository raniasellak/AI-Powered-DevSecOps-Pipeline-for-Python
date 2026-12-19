import 'package:flutter/material.dart';

import '../models/invoice_entry.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/ip_widgets.dart';
import '../widgets/pay_link_dialog.dart';
import '../widgets/status_chip.dart';
import 'invoice_detail_screen.dart';

/// Écran P3 — Liste des factures du freelance connecté
class InvoicesScreen extends StatefulWidget {
  final ApiService api;
  const InvoicesScreen({super.key, this.api = const ApiService()});

  @override
  State<InvoicesScreen> createState() => _InvoicesScreenState();
}

class _InvoicesScreenState extends State<InvoicesScreen> {
  List<InvoiceEntry> _invoices = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final invoices = await widget.api.getInvoices();
      if (!mounted) return;
      setState(() { _invoices = invoices; _error = null; });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _retry() {
    setState(() { _loading = true; _error = null; });
    _load();
  }

  Future<void> _logout() async {
    await AuthService().logout();
    if (!mounted) return;
    Navigator.pushNamedAndRemoveUntil(context, '/login', (_) => false);
  }

  void _open(InvoiceEntry entry) => Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => InvoiceDetailScreen(entry: entry, api: widget.api),
        ),
      );

  double _sum(bool paid) => _invoices
      .where((i) => i.isPaid == paid)
      .fold(0, (total, i) => total + i.total);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg(context),
      appBar: AppBar(
        title: const Text('Mes Factures'),
        actions: [
          IconButton(
            icon: const Icon(Icons.history),
            tooltip: 'Historique',
            onPressed: () => Navigator.pushNamed(context, '/history'),
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Déconnexion',
            onPressed: _logout,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? _errorView()
              : RefreshIndicator(onRefresh: _load, child: _list()),
    );
  }

  Widget _list() => ListView(
        padding: const EdgeInsets.all(16),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          Row(children: [
            Expanded(
                child: _summary('Encaissé', _sum(true),
                    Icons.check_circle_outline, AppTheme.success)),
            const SizedBox(width: 12),
            Expanded(
                child: _summary('En attente', _sum(false),
                    Icons.hourglass_empty, AppTheme.warning)),
          ]),
          const SizedBox(height: 20),
          if (_invoices.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: Text('Aucune facture pour l\'instant.')),
            ),
          for (final invoice in _invoices) _card(invoice),
        ],
      );

  Widget _summary(String label, double value, IconData icon, Color color) =>
      IPCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 10),
            Text(label,
                style: TextStyle(
                    fontSize: 12, color: AppTheme.textMutedColor(context))),
            const SizedBox(height: 2),
            FittedBox(
              child: Text(formatMad(value),
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textColor(context))),
            ),
          ],
        ),
      );

  Widget _card(InvoiceEntry invoice) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: GestureDetector(
          onTap: () => _open(invoice),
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
                      label: invoice.statusLabel,
                      status: invoice.missionStatus),
                ]),
                const SizedBox(height: 4),
                Text(
                  '${invoice.missionTitle} · ${formatDate(invoice.createdAt)}',
                  style: TextStyle(
                      fontSize: 12, color: AppTheme.textMutedColor(context)),
                ),
                const SizedBox(height: 10),
                Text('${formatMad(invoice.total)} TTC',
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textColor(context))),
                if (invoice.canCreatePayLink) ...[
                  const SizedBox(height: 12),
                  IPButton(
                    height: 42,
                    onPressed: () =>
                        showPayLink(context, widget.api, invoice.id),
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

  Widget _errorView() => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ErrorBanner(_error!),
              const SizedBox(height: 16),
              OutlinedButton(
                  onPressed: _retry, child: const Text('Réessayer')),
            ],
          ),
        ),
      );
}

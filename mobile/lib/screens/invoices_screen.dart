import 'package:flutter/material.dart';
import '../services/api_service.dart';

/// Écran P3 — Liste des factures réelles (GET /v1/invoices)
class InvoicesScreen extends StatefulWidget {
  const InvoicesScreen({super.key});

  @override
  State<InvoicesScreen> createState() => _InvoicesScreenState();
}

class _InvoicesScreenState extends State<InvoicesScreen> {
  final _api = const ApiService();
  List<Map<String, dynamic>> _invoices = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _api.listInvoices();
      if (!mounted) return;
      setState(() => _invoices = data);
    } on UnauthorizedException {
      await ApiService.clearTokens();
      if (!mounted) return;
      Navigator.pushReplacementNamed(context, '/login');
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _logout() async {
    await _api.logout();
    if (!mounted) return;
    Navigator.pushReplacementNamed(context, '/login');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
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
              ? _ErrorView(message: _error!, onRetry: _load)
              : _invoices.isEmpty
                  ? RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        children: const [
                          SizedBox(height: 120),
                          Center(child: Text("Aucune facture pour l'instant.")),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.builder(
                        itemCount: _invoices.length,
                        itemBuilder: (_, i) => _InvoiceCard(
                          invoice: _invoices[i],
                          api: _api,
                        ),
                      ),
                    ),
    );
  }
}

class _InvoiceCard extends StatelessWidget {
  final Map<String, dynamic> invoice;
  final ApiService api;

  const _InvoiceCard({required this.invoice, required this.api});

  String _shortHash(String? hash) {
    if (hash == null || hash.isEmpty) return '—';
    return hash.length > 16 ? '${hash.substring(0, 16)}…' : hash;
  }

  @override
  Widget build(BuildContext context) {
    final number = (invoice['number'] as String?) ?? '—';
    final title = (invoice['mission_title'] as String?) ?? 'Mission';
    final amount = ((invoice['amount'] as num?)?.toDouble() ?? 0).toStringAsFixed(2);
    final currency = (invoice['currency'] as String?) ?? 'MAD';
    final isPaid = invoice['mission_status'] == 'paid';
    final id = invoice['id'] as String;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.receipt_long, color: Color(0xFF1A73E8)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(number, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                ),
                Chip(label: Text(isPaid ? 'Payée' : 'En attente')),
              ],
            ),
            const SizedBox(height: 4),
            Text(title, style: const TextStyle(color: Colors.black54)),
            const SizedBox(height: 4),
            Text('$amount $currency', style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _verify(context, id),
                  icon: const Icon(Icons.verified_user_outlined, size: 16),
                  label: const Text('Vérifier'),
                ),
                if (!isPaid)
                  ElevatedButton.icon(
                    onPressed: () => _showPayLink(context, id),
                    icon: const Icon(Icons.link, size: 16),
                    label: const Text('Lien de paiement'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _verify(BuildContext context, String invoiceId) async {
    try {
      final result = await api.verifyInvoice(invoiceId);
      if (!context.mounted) return;
      final valid = result['valid'] == true;
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(valid ? 'Facture intègre' : 'Intégrité compromise'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Hash stocké : ${_shortHash(result['stored_hash'] as String?)}'),
              Text('Hash recalculé : ${_shortHash(result['recomputed_hash'] as String?)}'),
              Text('Hash ancré : ${_shortHash(result['anchored_hash'] as String?)}'),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fermer')),
          ],
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Erreur : ${e.toString().replaceFirst('Exception: ', '')}")),
      );
    }
  }

  Future<void> _showPayLink(BuildContext context, String invoiceId) async {
    try {
      final result = await api.getPayLink(invoiceId);
      if (!context.mounted) return;
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Lien de paiement'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectableText((result['pay_url'] as String?) ?? ''),
              const SizedBox(height: 8),
              Text(
                "Expire le : ${result['expires_at'] ?? ''}",
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Fermer'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Erreur : ${e.toString().replaceFirst('Exception: ', '')}")),
      );
    }
  }
}

class _ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorView({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 48, color: Colors.red),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: onRetry, child: const Text('Réessayer')),
          ],
        ),
      ),
    );
  }
}

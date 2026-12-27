import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/ip_widgets.dart';

/// Écran Factures connecté à l'API P3 (/v1/invoices).
class InvoicesScreen extends StatefulWidget {
  const InvoicesScreen({super.key});
  @override
  State<InvoicesScreen> createState() => _InvoicesScreenState();
}

class _InvoicesScreenState extends State<InvoicesScreen> {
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
      final data = await ApiService.listInvoices();
      if (!mounted) return;
      setState(() {
        _invoices = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  String _formatDate(String? iso) {
    if (iso == null || iso.isEmpty) return '—';
    try {
      final dt = DateTime.parse(iso).toLocal();
      return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
    } catch (_) {
      return iso;
    }
  }

  static double _ht(Map<String, dynamic> inv) =>
      (inv['amount'] as num?)?.toDouble() ?? 0;

  /// Montant TTC, avec la TVA arrondie au centime (comme l'app mobile).
  static double _ttc(Map<String, dynamic> inv) {
    final rate = (inv['tax_rate'] as num?)?.toDouble() ?? 0;
    return _ht(inv) + (_ht(inv) * rate * 100).round() / 100;
  }

  String _shortHash(String? hash) {
    if (hash == null || hash.isEmpty) return '—';
    return hash.length > 16 ? '${hash.substring(0, 16)}…' : hash;
  }

  Future<void> _verify(String invoiceId) async {
    try {
      final res = await ApiService.verifyInvoice(invoiceId);
      if (!mounted) return;
      final valid = res['valid'] == true;
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Row(children: [
            Icon(valid ? Icons.verified : Icons.warning_amber,
                color: valid ? AppTheme.success : AppTheme.accent),
            const SizedBox(width: 8),
            Text(valid ? 'Facture intègre' : 'Intégrité compromise'),
          ]),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Hash stocké : ${_shortHash(res['stored_hash'] as String?)}'),
              Text('Hash recalculé : ${_shortHash(res['recomputed_hash'] as String?)}'),
              Text('Hash ancré : ${_shortHash(res['anchored_hash'] as String?)}'),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fermer')),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Future<void> _showPayLink(String invoiceId) async {
    try {
      final res = await ApiService.generatePayLink(invoiceId);
      if (!mounted) return;
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Lien de paiement sécurisé'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectableText((res['pay_url'] as String?) ?? ''),
              const SizedBox(height: 8),
              Text('Expire le : ${_formatDate(res['expires_at'] as String?)}',
                  style: const TextStyle(fontSize: 12, color: AppTheme.textMuted)),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fermer')),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalHt = _invoices.fold<double>(0, (sum, inv) => sum + _ht(inv));
    final totalTtc = _invoices.fold<double>(0, (sum, inv) => sum + _ttc(inv));
    final paidCount = _invoices.where((i) => i['mission_status'] == 'paid').length;

    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg(context),
      appBar: AppBar(
        backgroundColor: AppTheme.surface(context),
        elevation: 0,
        title: Text('Mes factures',
            style: TextStyle(fontWeight: FontWeight.w800, color: AppTheme.textColor(context))),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppTheme.primary))
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.error_outline, color: AppTheme.accent, size: 42),
                      const SizedBox(height: 12),
                      Text(_error!, textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                      IPButton(onPressed: _load, child: const Text('Réessayer', style: TextStyle(color: Colors.white))),
                    ]),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Row(children: [
                        Expanded(
                          child: IPCard(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('Total facturé', style: TextStyle(fontSize: 12, color: AppTheme.textMutedColor(context))),
                              const SizedBox(height: 4),
                              Text('${totalTtc.toStringAsFixed(2)} MAD TTC',
                                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppTheme.primary)),
                              const SizedBox(height: 2),
                              Text('${totalHt.toStringAsFixed(2)} MAD HT',
                                  style: TextStyle(fontSize: 12, color: AppTheme.textMutedColor(context))),
                            ]),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: IPCard(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('Payées / Total', style: TextStyle(fontSize: 12, color: AppTheme.textMutedColor(context))),
                              const SizedBox(height: 4),
                              Text('$paidCount / ${_invoices.length}',
                                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppTheme.textColor(context))),
                            ]),
                          ),
                        ),
                      ]),
                      const SizedBox(height: 16),
                      if (_invoices.isEmpty)
                        IPCard(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(children: [
                              Icon(Icons.receipt_long_outlined, size: 44, color: AppTheme.textMutedColor(context)),
                              const SizedBox(height: 10),
                              Text('Aucune facture pour le moment.',
                                  style: TextStyle(fontWeight: FontWeight.w700, color: AppTheme.textColor(context))),
                              const SizedBox(height: 4),
                              Text('Les factures générées depuis vos missions confirmées apparaîtront ici.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 12, color: AppTheme.textMutedColor(context))),
                            ]),
                          ),
                        )
                      else
                        ..._invoices.map((inv) {
                          final isPaid = inv['mission_status'] == 'paid';
                          final currency = (inv['currency'] as String?) ?? 'MAD';
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: IPCard(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Row(children: [
                                  const Icon(Icons.receipt_long, color: AppTheme.primary),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(inv['number'] as String? ?? '—',
                                        style: TextStyle(fontWeight: FontWeight.w800, color: AppTheme.textColor(context))),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: (isPaid ? AppTheme.success : AppTheme.warning).withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Text(
                                      isPaid ? 'Payée' : 'En attente',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: isPaid ? AppTheme.success : AppTheme.warning,
                                      ),
                                    ),
                                  ),
                                ]),
                                const SizedBox(height: 6),
                                Text(inv['mission_title'] as String? ?? 'Mission',
                                    style: TextStyle(color: AppTheme.textMutedColor(context), fontSize: 13)),
                                const SizedBox(height: 6),
                                Text('${_ttc(inv).toStringAsFixed(2)} $currency TTC',
                                    style: TextStyle(fontWeight: FontWeight.w700, color: AppTheme.textColor(context))),
                                const SizedBox(height: 2),
                                Text('${_ht(inv).toStringAsFixed(2)} $currency HT  ·  ${_formatDate(inv['created_at'] as String?)}',
                                    style: TextStyle(fontSize: 12, color: AppTheme.textMutedColor(context))),
                                const SizedBox(height: 10),
                                Wrap(spacing: 8, runSpacing: 8, children: [
                                  OutlinedButton.icon(
                                    onPressed: () => _verify(inv['id'] as String),
                                    icon: const Icon(Icons.verified_user_outlined, size: 16),
                                    label: const Text('Vérifier'),
                                  ),
                                  if (!isPaid)
                                    ElevatedButton.icon(
                                      onPressed: () => _showPayLink(inv['id'] as String),
                                      icon: const Icon(Icons.link, size: 16),
                                      label: const Text('Lien de paiement'),
                                    ),
                                ]),
                              ]),
                            ),
                          );
                        }),
                    ],
                  ),
                ),
    );
  }
}

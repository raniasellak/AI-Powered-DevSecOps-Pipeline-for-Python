import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/ip_widgets.dart';
import '../widgets/status_chip.dart';

/// Extrait le jeton d'un lien collé (ou du jeton seul) ; null si non reconnu.
/// L'adresse du lien est ignorée : l'app n'appelle que sa propre API.
String? extractPayToken(String input) => RegExp(
        r'(?:^|/pay/)([0-9a-f]{32}\.\d+\.[A-Za-z0-9_-]+\.[0-9a-f]{64})$')
    .firstMatch(input.trim())
    ?.group(1);

/// Écran P3 — Le payeur utilise son lien signé (aucun compte nécessaire).
///
/// Utiliser le lien ne paie pas la facture : elle ne passe à « payée »
/// qu'après le webhook signé du prestataire de paiement (docs/contrat.md).
class PayLinkScreen extends StatefulWidget {
  final ApiService api;
  const PayLinkScreen({super.key, this.api = const ApiService()});

  @override
  State<PayLinkScreen> createState() => _PayLinkScreenState();
}

class _PayLinkScreenState extends State<PayLinkScreen> {
  final _formKey = GlobalKey<FormState>();
  final _link = TextEditingController();
  Map<String, dynamic>? _invoice;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loading || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() { _loading = true; _error = null; });
    try {
      final invoice =
          await widget.api.consumePayLink(extractPayToken(_link.text)!);
      if (mounted) setState(() => _invoice = invoice);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Serveur injoignable. Vérifiez la connexion.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppTheme.scaffoldBg(context),
        appBar: AppBar(title: const Text('Payer une facture')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [_invoice == null ? _form() : _result(_invoice!)],
        ),
      );

  Widget _form() => IPCard(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Collez le lien de paiement reçu. Il ne peut être utilisé '
                'qu\'une seule fois.',
                style: TextStyle(
                    fontSize: 14, color: AppTheme.textMutedColor(context)),
              ),
              const SizedBox(height: 16),
              IPTextField(
                controller: _link,
                label: 'Lien de paiement',
                icon: Icons.link,
                keyboardType: TextInputType.url,
                validator: (v) => extractPayToken(v ?? '') == null
                    ? 'Ce lien n\'est pas un lien de paiement InvoicePay'
                    : null,
              ),
              if (_error != null) ...[
                const SizedBox(height: 14),
                ErrorBanner(_error!),
              ],
              const SizedBox(height: 20),
              IPButton(
                onPressed: _loading ? null : _submit,
                child: Text(_loading ? 'Vérification…' : 'Utiliser ce lien',
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ),
      );

  Widget _result(Map<String, dynamic> invoice) {
    final ht = (invoice['amount'] as num).toDouble();
    final tax = (ht * (invoice['tax_rate'] as num) * 100).round() / 100;
    return IPCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Text(invoice['number'] as String,
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textColor(context))),
            ),
            const StatusChip(label: 'En attente', status: 'invoiced'),
          ]),
          const SizedBox(height: 16),
          Text('${formatMad(ht + tax)} TTC',
              style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textColor(context))),
          const SizedBox(height: 16),
          Text(
            'Lien valide. La facture n\'est pas encore payée : elle le sera '
            'quand le prestataire de paiement aura confirmé le règlement.',
            style: TextStyle(
                fontSize: 14,
                height: 1.5,
                color: AppTheme.textMutedColor(context)),
          ),
        ],
      ),
    );
  }
}

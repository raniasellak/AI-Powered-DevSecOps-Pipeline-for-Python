import 'package:flutter/material.dart';
import '../services/api_service.dart';

/// Écran P3 — Page de paiement par lien signé à usage unique.
/// Ne consomme PAS le lien à l'ouverture : l'action POST /v1/pay/{token}
/// n'est exécutée que lorsque l'utilisateur confirme explicitement.
class PayLinkScreen extends StatefulWidget {
  final String? token;
  const PayLinkScreen({super.key, this.token});

  @override
  State<PayLinkScreen> createState() => _PayLinkScreenState();
}

class _PayLinkScreenState extends State<PayLinkScreen> {
  final _api = const ApiService();
  String? _token;
  Map<String, dynamic>? _invoice;
  bool _loading = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _token ??= widget.token ?? (ModalRoute.of(context)?.settings.arguments as String?);
  }

  Future<void> _consumeToken() async {
    final token = _token;
    if (token == null || token.isEmpty) {
      setState(() => _error = 'Lien invalide (token manquant).');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await _api.consumePayLink(token);
      if (!mounted) return;
      setState(() => _invoice = res);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = _friendlyError(e.toString()));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _friendlyError(String raw) {
    if (raw.contains('expiré')) return 'Ce lien de paiement a expiré.';
    if (raw.contains('utilisé')) return 'Ce lien a déjà été utilisé.';
    if (raw.contains('invalide')) return 'Lien invalide.';
    return raw.replaceFirst('Exception: ', '');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Paiement de facture')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? _ErrorView(message: _error!)
              : _invoice != null
                  ? _SuccessView(invoice: _invoice!)
                  : _ConfirmView(hasToken: _token != null && _token!.isNotEmpty, onConfirm: _consumeToken),
    );
  }
}

class _ConfirmView extends StatelessWidget {
  final bool hasToken;
  final VoidCallback onConfirm;
  const _ConfirmView({required this.hasToken, required this.onConfirm});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.lock, size: 64, color: Color(0xFF1A73E8)),
          const SizedBox(height: 16),
          Text(
            hasToken
                ? 'Confirmez pour valider ce lien de paiement à usage unique.'
                : 'Aucun token de paiement fourni dans ce lien.',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16),
          ),
          const SizedBox(height: 24),
          if (hasToken)
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: onConfirm,
                icon: const Icon(Icons.check_circle_outline),
                label: const Text('Confirmer & valider le lien'),
                style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
              ),
            ),
        ],
      ),
    );
  }
}

class _SuccessView extends StatelessWidget {
  final Map<String, dynamic> invoice;
  const _SuccessView({required this.invoice});

  @override
  Widget build(BuildContext context) {
    final number = (invoice['number'] as String?) ?? '—';
    final ht = (invoice['amount'] as num?)?.toDouble() ?? 0;
    final taxRate = (invoice['tax_rate'] as num?)?.toDouble() ?? 0.20;
    final ttc = ht * (1 + taxRate);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.check_circle, size: 80, color: Colors.green),
            const SizedBox(height: 16),
            Text('Lien validé — $number',
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text('Montant TTC : ${ttc.toStringAsFixed(2)} MAD'),
          ],
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  final String message;
  const _ErrorView({required this.message});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.link_off, size: 64, color: Colors.red),
            const SizedBox(height: 16),
            Text(message, style: const TextStyle(fontSize: 18), textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

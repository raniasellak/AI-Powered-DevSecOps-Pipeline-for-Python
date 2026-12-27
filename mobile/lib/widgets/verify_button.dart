import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../theme/app_theme.dart';

/// Vérifie qu'une facture n'a pas été modifiée depuis sa création.
class VerifyButton extends StatefulWidget {
  final ApiService api;
  final String invoiceId;
  const VerifyButton({super.key, required this.api, required this.invoiceId});

  @override
  State<VerifyButton> createState() => _VerifyButtonState();
}

class _VerifyButtonState extends State<VerifyButton> {
  bool _loading = false;

  Future<void> _verify() async {
    setState(() => _loading = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final result = await widget.api.verifyInvoice(widget.invoiceId);
      if (mounted) _show(result);
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(
          backgroundColor: AppTheme.accent, content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _show(Map<String, dynamic> result) {
    final valid = result['valid'] == true;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(valid ? Icons.verified_outlined : Icons.gpp_bad_outlined,
            color: valid ? AppTheme.success : AppTheme.accent, size: 36),
        title: Text(valid ? 'Facture intègre' : 'Intégrité compromise'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(valid
                  ? 'La facture n\'a pas été modifiée depuis sa création.'
                  : 'Les empreintes ne correspondent pas : la facture ou sa '
                      'preuve a été modifiée, ou la preuve est absente.'),
              _hash('Empreinte recalculée', result['recomputed_hash']),
              _hash('Empreinte enregistrée', result['stored_hash']),
              _hash('Empreinte ancrée', result['anchored_hash']),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Fermer')),
        ],
      ),
    );
  }

  Widget _hash(String label, dynamic value) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: TextStyle(
                    fontSize: 12, color: AppTheme.textMutedColor(context))),
            SelectableText(value as String? ?? '—',
                style: const TextStyle(fontSize: 11, fontFamily: 'monospace')),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
        onPressed: _loading ? null : _verify,
        icon: const Icon(Icons.verified_user_outlined, size: 18),
        label: Text(_loading ? 'Vérification…' : 'Vérifier'),
      );
}

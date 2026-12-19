import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/api_service.dart';
import '../utils/format.dart';

/// Demande un lien de paiement au backend et l'affiche, prêt à copier.
Future<void> showPayLink(
    BuildContext context, ApiService api, String invoiceId) async {
  final Map<String, dynamic> link;
  try {
    link = await api.getPayLink(invoiceId);
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Lien impossible à créer : $e')));
    return;
  }
  if (!context.mounted) return;
  final url = link['pay_url'] as String;
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Lien de paiement'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SelectableText(url, style: const TextStyle(fontSize: 12)),
          const SizedBox(height: 12),
          Text(
            'Utilisable une seule fois, expire le '
            '${formatDate(link['expires_at'] as String?)}.',
            style: const TextStyle(fontSize: 12),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Fermer'),
        ),
        FilledButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: url));
            if (dialogContext.mounted) Navigator.pop(dialogContext);
          },
          child: const Text('Copier'),
        ),
      ],
    ),
  );
}

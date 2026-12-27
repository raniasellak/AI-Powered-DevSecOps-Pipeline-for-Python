import 'package:flutter/material.dart';

/// Demande une confirmation ; vrai seulement si l'utilisateur accepte.
Future<bool> confirm(BuildContext context, String question,
        {String action = 'Confirmer'}) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        content: Text(question),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Annuler')),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(action)),
        ],
      ),
    ) ??
    false;

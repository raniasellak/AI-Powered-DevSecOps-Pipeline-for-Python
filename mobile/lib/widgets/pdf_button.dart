import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/api_service.dart';
import '../theme/app_theme.dart';

/// Télécharge le PDF d'une facture dans « Téléchargements ».
class PdfButton extends StatefulWidget {
  final ApiService api;
  final String invoiceId;
  final String number;
  const PdfButton(
      {super.key,
      required this.api,
      required this.invoiceId,
      required this.number});

  @override
  State<PdfButton> createState() => _PdfButtonState();
}

class _PdfButtonState extends State<PdfButton> {
  static const _files = MethodChannel('invoicepay/files');
  bool _loading = false;

  Future<void> _download() async {
    setState(() => _loading = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final bytes = await widget.api.getInvoicePdf(widget.invoiceId);
      await _files.invokeMethod<void>(
          'savePdf', {'name': '${widget.number}.pdf', 'bytes': bytes});
      messenger.showSnackBar(const SnackBar(
          content: Text('Facture enregistrée dans « Téléchargements ».')));
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(
          backgroundColor: AppTheme.accent, content: Text(e.message)));
    } on PlatformException catch (e) {
      messenger.showSnackBar(SnackBar(
          backgroundColor: AppTheme.accent,
          content: Text(e.code == 'old_android'
              ? 'Le téléchargement demande Android 10 ou plus récent.'
              : 'Impossible d\'enregistrer le fichier.')));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
        onPressed: _loading ? null : _download,
        icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
        label: Text(_loading ? 'Téléchargement…' : 'Télécharger le PDF'),
      );
}

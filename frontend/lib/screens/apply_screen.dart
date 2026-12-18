import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/missions_api.dart';
import '../theme/app_theme.dart';
import '../widgets/ip_widgets.dart';

/// Formulaire de candidature (POST /offers/{id}/applications).
/// Renvoie true au Navigator quand la candidature est envoyée.
class ApplyScreen extends StatefulWidget {
  final Map<String, dynamic> offer;
  const ApplyScreen({super.key, required this.offer});
  @override
  State<ApplyScreen> createState() => _ApplyScreenState();
}

class _ApplyScreenState extends State<ApplyScreen> {
  final _formKey = GlobalKey<FormState>();
  final _messageCtrl = TextEditingController();
  late final TextEditingController _amountCtrl;
  late final TextEditingController _daysCtrl;
  bool _sending = false;
  String? _error;

  // Même règles que l'API : > 0, au plus 2 décimales
  static final _amountPattern = RegExp(r'^\d{1,8}(\.\d{1,2})?$');

  @override
  void initState() {
    super.initState();
    _amountCtrl = TextEditingController(text: '${widget.offer['budget']}');
    _daysCtrl = TextEditingController(text: '${widget.offer['delivery_days']}');
  }

  @override
  void dispose() {
    _messageCtrl.dispose();
    _amountCtrl.dispose();
    _daysCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() { _sending = true; _error = null; });
    try {
      await MissionsApi.apply(
        widget.offer['id'] as String,
        _messageCtrl.text.trim(),
        _amountCtrl.text.trim(),
        int.parse(_daysCtrl.text.trim()),
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg(context),
      appBar: AppBar(
        backgroundColor: dark ? AppTheme.dbgWhite : AppTheme.bgWhite,
        leading: IconButton(
            icon: Icon(Icons.close, color: AppTheme.textColor(context)),
            onPressed: () => Navigator.pop(context, false)),
        title: Text('Postuler',
            style: TextStyle(fontWeight: FontWeight.w700, color: AppTheme.textColor(context))),
        bottom: PreferredSize(
            preferredSize: const Size.fromHeight(1),
            child: Divider(height: 1, color: AppTheme.borderColor(context))),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(widget.offer['title'] as String,
                style: TextStyle(
                    fontWeight: FontWeight.w800, fontSize: 17, color: AppTheme.textColor(context))),
            const SizedBox(height: 4),
            Text('Budget indiqué : ${widget.offer['budget']} MAD · ${widget.offer['delivery_days']} jours',
                style: TextStyle(fontSize: 13, color: AppTheme.textMutedColor(context))),
            const SizedBox(height: 20),
            if (_error != null) ...[ErrorBanner(_error!), const SizedBox(height: 14)],
            TextFormField(
              controller: _messageCtrl,
              minLines: 4,
              maxLines: 8,
              maxLength: 3000,
              decoration: const InputDecoration(
                labelText: 'Message',
                hintText: 'Présentez votre approche et votre expérience…',
                alignLabelWithHint: true,
              ),
              validator: (v) => (v == null || v.trim().length < 10)
                  ? 'Au moins 10 caractères.'
                  : null,
            ),
            const SizedBox(height: 12),
            IPTextField(
              controller: _amountCtrl,
              label: 'Montant proposé (MAD)',
              icon: Icons.payments_outlined,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
              validator: (v) {
                final s = (v ?? '').trim();
                if (!_amountPattern.hasMatch(s)) return 'Montant invalide (ex. 1800 ou 1800.50).';
                if (double.parse(s) <= 0) return 'Le montant doit être positif.';
                return null;
              },
            ),
            const SizedBox(height: 12),
            IPTextField(
              controller: _daysCtrl,
              label: 'Délai de livraison (jours)',
              icon: Icons.timer_outlined,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              validator: (v) {
                final n = int.tryParse((v ?? '').trim());
                if (n == null || n < 1 || n > 365) return 'Entre 1 et 365 jours.';
                return null;
              },
            ),
            const SizedBox(height: 10),
            Text(
                'Si l\'entreprise retient votre candidature, ce montant et ce délai '
                'deviennent ceux de la mission et ne pourront plus être modifiés.',
                style: TextStyle(fontSize: 12, color: AppTheme.textMutedColor(context), height: 1.5)),
            const SizedBox(height: 20),
            IPButton(
              height: 50,
              onPressed: _sending ? null : _submit,
              child: _sending
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                  : const Text('Envoyer ma candidature',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
            ),
          ]),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/auth_widgets.dart';
import '../widgets/ip_widgets.dart';

/// Candidature à une offre ; renvoie true au Navigator une fois envoyée.
class ApplyScreen extends StatefulWidget {
  final Map<String, dynamic> offer;
  final ApiService api;
  const ApplyScreen(
      {super.key, required this.offer, this.api = const ApiService()});

  @override
  State<ApplyScreen> createState() => _ApplyScreenState();
}

class _ApplyScreenState extends State<ApplyScreen> {
  // Même règle que l'API : au plus 2 décimales
  static final _amountPattern = RegExp(r'^\d{1,8}(\.\d{1,2})?$');

  final _formKey = GlobalKey<FormState>();
  final _message = TextEditingController();
  late final _amount = TextEditingController(text: '${widget.offer['budget']}');
  late final _days =
      TextEditingController(text: '${widget.offer['delivery_days']}');
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _message.dispose();
    _amount.dispose();
    _days.dispose();
    super.dispose();
  }

  /// Le clavier français propose la virgule, l'API attend un point.
  String _normalized(String? v) => (v ?? '').trim().replaceAll(',', '.');

  Future<void> _submit() async {
    if (_loading || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() { _loading = true; _error = null; });
    try {
      await widget.api.apply(widget.offer['id'] as String, _message.text.trim(),
          _normalized(_amount.text), int.parse(_days.text));
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final muted = AppTheme.textMutedColor(context);
    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg(context),
      appBar: AppBar(title: const Text('Postuler')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.offer['title'] as String,
                  style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textColor(context))),
              const SizedBox(height: 4),
              Text(
                  'Budget indiqué : ${formatAmount(widget.offer['budget'])} · '
                  '${widget.offer['delivery_days']} jours',
                  style: TextStyle(fontSize: 13, color: muted)),
              const SizedBox(height: 20),
              TextFormField(
                controller: _message,
                minLines: 4,
                maxLines: 8,
                maxLength: 3000,
                decoration: InputDecoration(
                  labelText: 'Message',
                  alignLabelWithHint: true,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                validator: (v) => (v ?? '').trim().length < 10
                    ? 'Au moins 10 caractères.'
                    : null,
              ),
              const SizedBox(height: 12),
              IPTextField(
                controller: _amount,
                label: 'Montant proposé (MAD)',
                icon: Icons.payments_outlined,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp('[0-9.,]'))
                ],
                validator: (v) {
                  final amount = _normalized(v);
                  return _amountPattern.hasMatch(amount) &&
                          double.parse(amount) > 0
                      ? null
                      : 'Montant invalide (ex. 1800 ou 1800.50).';
                },
              ),
              const SizedBox(height: 12),
              IPTextField(
                controller: _days,
                label: 'Délai de livraison (jours)',
                icon: Icons.timer_outlined,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                validator: (v) {
                  final days = int.tryParse(v ?? '') ?? 0;
                  return days < 1 || days > 365 ? 'Entre 1 et 365 jours.' : null;
                },
              ),
              const SizedBox(height: 10),
              Text(
                  'Si l\'entreprise retient votre candidature, ce montant et ce '
                  'délai ne pourront plus être modifiés.',
                  style: TextStyle(fontSize: 12, height: 1.5, color: muted)),
              if (_error != null) ...[
                const SizedBox(height: 14),
                ErrorBanner(_error!),
              ],
              const SizedBox(height: 20),
              SubmitButton('Envoyer ma candidature',
                  loading: _loading, onPressed: _submit),
            ],
          ),
        ),
      ),
    );
  }
}

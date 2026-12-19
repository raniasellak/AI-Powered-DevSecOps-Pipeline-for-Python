import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../utils/validators.dart';
import '../widgets/auth_widgets.dart';
import '../widgets/ip_widgets.dart';

/// Nouvelle offre ; renvoie au Navigator le message à afficher une fois
/// l'offre enregistrée.
class OfferFormScreen extends StatefulWidget {
  final String organisationId;
  final ApiService api;
  const OfferFormScreen(
      {super.key,
      required this.organisationId,
      this.api = const ApiService()});

  @override
  State<OfferFormScreen> createState() => _OfferFormScreenState();
}

class _OfferFormScreenState extends State<OfferFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _category = TextEditingController();
  final _budget = TextEditingController();
  final _days = TextEditingController();
  DateTime? _deadline;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_title, _description, _category, _budget, _days]) {
      c.dispose();
    }
    super.dispose();
  }

  String? get _isoDeadline => _deadline?.toIso8601String().substring(0, 10);

  Future<void> _pickDeadline() async {
    // Le champ oublie le focus, sinon le clavier se rouvre après le calendrier.
    FocusManager.instance.primaryFocus
        ?.unfocus(disposition: UnfocusDisposition.previouslyFocusedChild);
    final today = DateUtils.dateOnly(DateTime.now());
    final date = await showDatePicker(
      context: context,
      initialDate: _deadline ?? today.add(const Duration(days: 14)),
      firstDate: today,
      lastDate: DateTime(today.year + 1, today.month, today.day),
      helpText: 'Date limite de candidature',
      cancelText: 'Annuler',
      confirmText: 'Choisir',
    );
    if (date != null && mounted) setState(() => _deadline = date);
  }

  Future<void> _save({required bool publish}) async {
    if (_loading || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() { _loading = true; _error = null; });
    try {
      final category = _category.text.trim();
      final id = await widget.api.createOffer({
        'organization_id': widget.organisationId,
        'title': _title.text.trim(),
        'description': _description.text.trim(),
        if (category.isNotEmpty) 'category': category,
        'budget': normalizedAmount(_budget.text),
        'delivery_days': int.parse(_days.text),
        if (_deadline != null) 'application_deadline': _isoDeadline,
      });
      final message = publish ? await _publish(id) : 'Brouillon enregistré.';
      if (mounted) Navigator.pop(context, message);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// L'offre existe déjà : en cas d'échec on ferme quand même le formulaire,
  /// sinon un second essai la créerait en double.
  Future<String> _publish(String id) async {
    try {
      await widget.api.publishOffer(id);
      return 'Offre publiée.';
    } on ApiException catch (e) {
      return 'Brouillon enregistré, mais pas publié : ${e.message}';
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppTheme.scaffoldBg(context),
        appBar: AppBar(title: const Text('Nouvelle offre')),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                IPTextField(
                    controller: _title,
                    label: 'Titre de la mission',
                    icon: Icons.title,
                    validator: validateLength(3, 200)),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _description,
                  minLines: 4,
                  maxLines: 8,
                  decoration: InputDecoration(
                    labelText: 'Description',
                    alignLabelWithHint: true,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  validator: validateLength(10, 5000),
                ),
                const SizedBox(height: 12),
                IPTextField(
                    controller: _category,
                    label: 'Catégorie (facultatif)',
                    icon: Icons.sell_outlined,
                    validator: validateLength(0, 100)),
                const SizedBox(height: 12),
                IPTextField(
                  controller: _budget,
                  label: 'Budget (MAD)',
                  icon: Icons.payments_outlined,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp('[0-9.,]'))
                  ],
                  validator: validateAmount,
                ),
                const SizedBox(height: 12),
                IPTextField(
                  controller: _days,
                  label: 'Délai de livraison (jours)',
                  icon: Icons.timer_outlined,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  validator: validateDays,
                ),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickDeadline,
                      icon: const Icon(Icons.event_outlined, size: 18),
                      label: Text(_deadline == null
                          ? 'Date limite (facultatif)'
                          : 'Candidatures avant le ${formatDate(_isoDeadline)}'),
                    ),
                  ),
                  if (_deadline != null)
                    IconButton(
                        tooltip: 'Retirer la date limite',
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(() => _deadline = null)),
                ]),
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  ErrorBanner(_error!),
                ],
                const SizedBox(height: 20),
                SubmitButton('Publier l\'offre',
                    loading: _loading, onPressed: () => _save(publish: true)),
                const SizedBox(height: 8),
                TextButton(
                    onPressed: _loading ? null : () => _save(publish: false),
                    child: const Text('Enregistrer comme brouillon')),
              ],
            ),
          ),
        ),
      );
}

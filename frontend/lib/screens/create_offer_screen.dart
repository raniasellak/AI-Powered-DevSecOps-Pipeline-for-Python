import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/missions_api.dart';
import '../theme/app_theme.dart';
import '../widgets/ip_widgets.dart';

/// Formulaire de création d'offre (POST /offers), réservé à l'owner et au
/// manager de l'organisation : l'API refuse les autres rôles (403).
///
/// L'offre est créée en brouillon ; si « Publier tout de suite » est coché,
/// elle est publiée dans la foulée (POST /offers/{id}/publish).
/// Renvoie true au Navigator quand l'offre est enregistrée.
class CreateOfferScreen extends StatefulWidget {
  final String orgId;
  const CreateOfferScreen({super.key, required this.orgId});
  @override
  State<CreateOfferScreen> createState() => _CreateOfferScreenState();
}

class _CreateOfferScreenState extends State<CreateOfferScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleCtrl = TextEditingController();
  final _descriptionCtrl = TextEditingController();
  final _categoryCtrl = TextEditingController();
  final _budgetCtrl = TextEditingController();
  final _daysCtrl = TextEditingController(text: '14');
  DateTime? _deadline;
  bool _publishNow = true;
  bool _sending = false;
  String? _error;

  // Mêmes règles que l'API : > 0, au plus 2 décimales
  static final _amountPattern = RegExp(r'^\d{1,8}(\.\d{1,2})?$');

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descriptionCtrl.dispose();
    _categoryCtrl.dispose();
    _budgetCtrl.dispose();
    _daysCtrl.dispose();
    super.dispose();
  }

  static String _isoDate(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)}';
  }

  Future<void> _pickDeadline() async {
    final today = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _deadline ?? today.add(const Duration(days: 7)),
      firstDate: DateTime(today.year, today.month, today.day),
      lastDate: today.add(const Duration(days: 365)),
    );
    if (picked != null && mounted) setState(() => _deadline = picked);
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() { _sending = true; _error = null; });
    try {
      final offer = await MissionsApi.createOffer(
        organisationId: widget.orgId,
        title: _titleCtrl.text.trim(),
        description: _descriptionCtrl.text.trim(),
        category: _categoryCtrl.text.trim(),
        budget: _budgetCtrl.text.trim(),
        deliveryDays: int.parse(_daysCtrl.text.trim()),
        deadline: _deadline == null ? null : _isoDate(_deadline!),
      );
      if (_publishNow) {
        try {
          await MissionsApi.publishOffer(offer['id'] as String);
        } on ApiException catch (e) {
          // L'offre existe déjà en brouillon : on le dit au lieu de la perdre.
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              backgroundColor: AppTheme.accent,
              content: Text('Offre enregistrée en brouillon, publication refusée : $e')));
          Navigator.pop(context, true);
          return;
        }
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(_publishNow ? 'Offre publiée.' : 'Brouillon enregistré.')));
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
    final muted = AppTheme.textMutedColor(context);
    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg(context),
      appBar: AppBar(
        backgroundColor: dark ? AppTheme.dbgWhite : AppTheme.bgWhite,
        leading: IconButton(
            icon: Icon(Icons.close, color: AppTheme.textColor(context)),
            onPressed: () => Navigator.pop(context, false)),
        title: Text('Nouvelle offre',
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
            if (_error != null) ...[ErrorBanner(_error!), const SizedBox(height: 14)],
            IPTextField(
              controller: _titleCtrl,
              label: 'Titre de la mission',
              icon: Icons.title,
              maxLength: 200,
              validator: (v) => (v == null || v.trim().length < 3)
                  ? 'Au moins 3 caractères.'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _descriptionCtrl,
              minLines: 4,
              maxLines: 10,
              maxLength: 5000,
              decoration: const InputDecoration(
                labelText: 'Description',
                hintText: 'Contexte, livrables attendus, compétences recherchées…',
                alignLabelWithHint: true,
              ),
              validator: (v) => (v == null || v.trim().length < 10)
                  ? 'Au moins 10 caractères.'
                  : null,
            ),
            const SizedBox(height: 12),
            IPTextField(
              controller: _categoryCtrl,
              label: 'Catégorie (facultatif)',
              icon: Icons.category_outlined,
              hint: 'ex. Développement web',
              maxLength: 100,
            ),
            const SizedBox(height: 12),
            IPTextField(
              controller: _budgetCtrl,
              label: 'Budget (MAD)',
              icon: Icons.payments_outlined,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
              validator: (v) {
                final s = (v ?? '').trim();
                if (!_amountPattern.hasMatch(s)) return 'Montant invalide (ex. 5000 ou 5000.50).';
                if (double.parse(s) <= 0) return 'Le budget doit être positif.';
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
            const SizedBox(height: 12),
            IPCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: Row(children: [
                Icon(Icons.event_outlined, color: muted, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                      _deadline == null
                          ? 'Pas de date limite de candidature'
                          : 'Candidatures jusqu\'au ${shortDate(_isoDate(_deadline!))}',
                      style: TextStyle(fontSize: 13.5, color: AppTheme.textColor(context))),
                ),
                if (_deadline != null)
                  IconButton(
                      tooltip: 'Retirer la date',
                      icon: Icon(Icons.clear, size: 18, color: muted),
                      onPressed: () => setState(() => _deadline = null)),
                TextButton(onPressed: _pickDeadline, child: const Text('Choisir')),
              ]),
            ),
            const SizedBox(height: 4),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _publishNow,
              onChanged: (v) => setState(() => _publishNow = v),
              title: Text('Publier tout de suite',
                  style: TextStyle(fontWeight: FontWeight.w600, color: AppTheme.textColor(context))),
              subtitle: Text(
                  'Sinon l\'offre reste en brouillon, invisible des freelances.',
                  style: TextStyle(fontSize: 12, color: muted)),
            ),
            const SizedBox(height: 16),
            IPButton(
              height: 50,
              onPressed: _sending ? null : _submit,
              child: _sending
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                  : Text(_publishNow ? 'Créer et publier' : 'Enregistrer le brouillon',
                      style: const TextStyle(
                          color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
            ),
          ]),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import '../services/payout_api.dart';
import '../theme/app_theme.dart';

/// Compte de versement du freelance (P4, EF-31).
/// Création ou modification avec le code MFA ; une modification ne prend
/// effet qu'après le délai et peut être annulée d'ici là.
class PayoutAccountScreen extends StatefulWidget {
  const PayoutAccountScreen({super.key});
  @override
  State<PayoutAccountScreen> createState() => _PayoutAccountScreenState();
}

class _PayoutAccountScreenState extends State<PayoutAccountScreen> {
  Map<String, dynamic>? _account;
  bool _loading = true;
  bool _saving = false;
  String? _error;
  final _holder = TextEditingController();
  final _iban = TextEditingController();
  final _code = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _holder.dispose();
    _iban.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final a = await PayoutApi.get();
      if (!mounted) return;
      setState(() {
        _account = a;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  Future<void> _save() async {
    if (_holder.text.trim().length < 2 || _iban.text.trim().isEmpty || _code.text.trim().length != 6) {
      setState(() => _error = 'Renseignez le titulaire, l\'IBAN et le code à 6 chiffres.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final hadAccount = _account != null;
      final a = await PayoutApi.save(_holder.text.trim(), _iban.text.trim(), _code.text.trim());
      if (!mounted) return;
      _code.clear();
      _iban.clear();
      setState(() {
        _account = a;
        _saving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(a['pending_change'] != null
            ? 'Modification demandée : elle prendra effet après le délai de sécurité'
            : hadAccount ? 'Aucun changement' : 'Compte de versement enregistré'),
      ));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _saving = false;
      });
    }
  }

  Future<void> _cancel() async {
    try {
      final a = await PayoutApi.cancelPending();
      if (!mounted) return;
      setState(() => _account = a);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Modification annulée')));
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    }
  }

  String _date(String iso) {
    final d = DateTime.parse(iso).toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}/${d.year} à ${two(d.hour)}:${two(d.minute)}';
  }

  Widget _panel(Widget child) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppTheme.surface(context),
          border: Border.all(color: AppTheme.borderColor(context)),
          borderRadius: BorderRadius.circular(8),
        ),
        child: child,
      );

  @override
  Widget build(BuildContext context) {
    final txt = AppTheme.textColor(context);
    final mut = AppTheme.textMutedColor(context);
    final pending = _account?['pending_change'] as Map<String, dynamic>?;
    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg(context),
      appBar: AppBar(
        title: const Text('Compte de versement'),
        backgroundColor: AppTheme.surface(context),
        foregroundColor: txt,
        elevation: 0,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              if (_account != null) ...[
                _panel(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Compte actif', style: TextStyle(fontSize: 13, color: mut)),
                  const SizedBox(height: 6),
                  Text(_account!['iban_masked'] as String,
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: txt)),
                  Text(_account!['holder_name'] as String, style: TextStyle(color: txt)),
                ])),
                const SizedBox(height: 12),
              ],
              if (pending != null) ...[
                _panel(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Modification en attente',
                      style: TextStyle(fontWeight: FontWeight.w700, color: AppTheme.warning)),
                  const SizedBox(height: 6),
                  Text('${pending['iban_masked']} · ${pending['holder_name']}',
                      style: TextStyle(color: txt)),
                  Text('Active le ${_date(pending['effective_at'] as String)}. '
                      'D\'ici là, les versements vont sur le compte actif.',
                      style: TextStyle(fontSize: 12, color: mut)),
                  const SizedBox(height: 10),
                  OutlinedButton(onPressed: _cancel, child: const Text('Annuler la modification')),
                ])),
                const SizedBox(height: 12),
              ],
              _panel(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_account == null ? 'Enregistrer un compte' : 'Changer de compte',
                    style: TextStyle(fontWeight: FontWeight.w700, color: txt)),
                const SizedBox(height: 4),
                Text(
                  _account == null
                      ? 'Le code de votre application d\'authentification est demandé.'
                      : 'Pour votre sécurité, le nouveau compte ne sera actif qu\'après 48 heures. '
                          'Vous serez prévenu par email.',
                  style: TextStyle(fontSize: 12, color: mut),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _holder,
                  decoration: const InputDecoration(
                      labelText: 'Titulaire du compte', border: OutlineInputBorder(), isDense: true),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _iban,
                  decoration: const InputDecoration(
                      labelText: 'IBAN',
                      hintText: 'MA64 0000 0000 0000 0000 0000 00',
                      border: OutlineInputBorder(),
                      isDense: true),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _code,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  decoration: const InputDecoration(
                      labelText: 'Code MFA (6 chiffres)', border: OutlineInputBorder(), isDense: true),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(_error!, style: const TextStyle(color: AppTheme.accent, fontSize: 13)),
                  ),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: txt),
                    onPressed: _saving ? null : _save,
                    child: Text(_account == null ? 'Enregistrer le compte' : 'Demander le changement'),
                  ),
                ),
              ])),
            ]),
    );
  }
}

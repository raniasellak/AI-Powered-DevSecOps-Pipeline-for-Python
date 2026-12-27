import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/api_service.dart';
import '../services/missions_api.dart';
import '../services/paypal_link.dart';
import '../theme/app_theme.dart';
import '../widgets/ip_widgets.dart';
import '../widgets/status_chip.dart';

/// Suivi des missions (GET /missions) : celles du freelance connecté et
/// celles des organisations dont l'utilisateur est membre.
///
/// Actions proposées selon le statut ; l'API vérifie le rôle de chacun :
/// - freelance de la mission : « Marquer comme livrée »
/// - owner / manager de l'entreprise : « Confirmer la livraison »
/// - finance de l'entreprise : « Approuver le paiement », puis « Payer avec
///   PayPal » (module P4) et, au-dessus du seuil, « Deuxième accord »
class MissionsScreen extends StatefulWidget {
  const MissionsScreen({super.key});
  @override
  State<MissionsScreen> createState() => _MissionsScreenState();
}

class _MissionsScreenState extends State<MissionsScreen> {
  List<Map<String, dynamic>> _missions = [];
  String? _myId;
  bool _loading = true;
  String? _error;
  String? _busyId;

  static const _steps = ['pending', 'delivered', 'confirmed', 'invoiced', 'paid'];
  static const _stepLabels = ['En cours', 'Livrée', 'Confirmée', 'Facturée', 'Payée'];

  // Affichage seulement : l'API applique le vrai seuil
  // (PAYMENT_DOUBLE_VALIDATION_THRESHOLD) et refuse le paiement sans 2e accord.
  static const _doubleValidationThreshold = 10000;
  static const _fraudAlertScore = 50;
  static const _fraudReasonLabels = {
    'montant_inhabituel': 'montant inhabituel pour l\'entreprise',
    'rafale_de_paiements': 'plusieurs paiements en peu de temps',
    'juste_sous_le_seuil': 'montant juste sous le seuil de double validation',
    'premier_paiement_au_freelance': 'premier paiement à ce freelance',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final me = await ApiService.getMe();
      final missions = await MissionsApi.listMissions();
      if (!mounted) return;
      setState(() {
        _myId = me['id'] as String?;
        _missions = missions;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _run(String id, Future<Map<String, dynamic>> Function(String) action,
      String success) async {
    setState(() => _busyId = id);
    try {
      final updated = await action(id);
      if (!mounted) return;
      setState(() {
        final i = _missions.indexWhere((m) => m['id'] == id);
        if (i >= 0) _missions[i] = updated;
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(success)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppTheme.accent, content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _secondApproval(String id) async {
    setState(() => _busyId = id);
    try {
      await MissionsApi.secondApproval(id);
      _snack('Deuxième accord enregistré : le paiement peut être lancé.');
    } catch (e) {
      _snack(e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  /// Crée la commande PayPal, montre le score de fraude puis ouvre PayPal.
  /// La mission ne passe à « Payée » qu'à la confirmation signée de PayPal.
  Future<void> _pay(String id) async {
    setState(() => _busyId = id);
    Map<String, dynamic> payment;
    try {
      payment = await MissionsApi.pay(id);
    } catch (e) {
      _snack(e.toString(), error: true);
      return;
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
    if (!mounted) return;
    final rawUrl = payment['approve_url'] as String?;
    // On n'ouvre qu'un lien PayPal en https (jamais une URL arbitraire)
    if (!isTrustedPayPalUrl(rawUrl)) {
      _snack('Lien de paiement invalide.', error: true);
      return;
    }
    final url = Uri.parse(rawUrl!);
    final open = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Paiement PayPal'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Montant : ${payment['amount']} ${payment['currency']}',
              style: const TextStyle(fontWeight: FontWeight.w700)),
          if (payment['currency'] != 'MAD')
            const Text('Total TTC de la facture, converti des dirhams au taux fixe de démonstration.',
                style: TextStyle(fontSize: 12)),
          const SizedBox(height: 10),
          ..._fraudInfo(payment),
          const SizedBox(height: 10),
          const Text('Le paiement se valide sur PayPal. La mission passera à « Payée » '
              'dès que PayPal confirme l\'encaissement.'),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Ouvrir PayPal')),
        ],
      ),
    );
    if (open == true && !await launchUrl(url, mode: LaunchMode.externalApplication)) {
      _snack('Impossible d\'ouvrir PayPal.', error: true);
    }
  }

  List<Widget> _fraudInfo(Map<String, dynamic> payment) {
    final score = payment['fraud_score'] as int? ?? 0;
    final reasons = (payment['fraud_reasons'] as String? ?? '')
        .split(',')
        .where((r) => r.isNotEmpty)
        .map((r) => _fraudReasonLabels[r] ?? r);
    return [
      Text('Score de fraude : $score / 100',
          style: TextStyle(
              fontWeight: FontWeight.w700,
              color: score >= _fraudAlertScore ? AppTheme.accent : null)),
      for (final r in reasons) Text('• $r', style: const TextStyle(fontSize: 12.5)),
      if (score >= _fraudAlertScore)
        const Text('Alerte : vérifiez ce paiement avant de le valider (il n\'est pas bloqué).',
            style: TextStyle(fontSize: 12.5)),
    ];
  }

  void _snack(String text, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: error ? AppTheme.accent : null, content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg(context),
      appBar: AppBar(
        backgroundColor: dark ? AppTheme.dbgWhite : AppTheme.bgWhite,
        leading: IconButton(
            icon: Icon(Icons.arrow_back, color: AppTheme.textColor(context)),
            onPressed: () => Navigator.pop(context)),
        title: Text('Mes missions',
            style: TextStyle(fontWeight: FontWeight.w800, color: AppTheme.textColor(context))),
        actions: [
          IconButton(
              icon: Icon(Icons.refresh, color: AppTheme.textColor(context)),
              onPressed: _loading ? null : _load),
          const ThemeToggleBtn(),
          const SizedBox(width: 16),
        ],
        bottom: PreferredSize(
            preferredSize: const Size.fromHeight(1),
            child: Divider(height: 1, color: AppTheme.borderColor(context))),
      ),
      body: _body(context),
    );
  }

  Widget _body(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return EmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'Chargement impossible',
          subtitle: _error!,
          actionLabel: 'Réessayer',
          onAction: _load);
    }
    if (_missions.isEmpty) {
      return const EmptyState(
          icon: Icons.assignment_outlined,
          title: 'Aucune mission',
          subtitle: 'Une mission est créée quand une entreprise retient une candidature.');
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _missions.length,
        itemBuilder: (_, i) => _card(context, _missions[i]),
      ),
    );
  }

  Widget _card(BuildContext context, Map<String, dynamic> m) {
    final id = m['id'] as String;
    final status = m['status'] as String;
    final isFreelance = m['freelance_id'] == _myId;
    final step = _steps.indexOf(status);
    final label = step >= 0 ? _stepLabels[step] : statusLabel(status);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: IPCard(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                  child: Text(m['title'] as String,
                      style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14.5,
                          color: AppTheme.textColor(context)))),
              StatusChip(label: label, status: status),
            ]),
            const SizedBox(height: 6),
            Text(
                '${m['amount']} MAD'
                '${m['delivery_days'] != null ? ' · ${m['delivery_days']} jours' : ''}'
                ' · ${isFreelance ? 'vous êtes le freelance' : 'côté entreprise'}',
                style: TextStyle(fontSize: 12.5, color: AppTheme.textMutedColor(context))),
            const SizedBox(height: 14),
            _progress(context, step),
            const SizedBox(height: 10),
            Wrap(spacing: 14, runSpacing: 4, children: [
              _date(context, 'Créée', m['created_at']),
              _date(context, 'Livrée', m['delivered_at']),
              _date(context, 'Confirmée', m['confirmed_at']),
              _date(context, 'Payée', m['paid_at']),
            ]),
            if (m['payment_approved_by_id'] != null) ...[
              const SizedBox(height: 10),
              const SuccessBanner('Paiement approuvé par le service finance.'),
            ],
            ..._actions(id, status, isFreelance, m['payment_approved_by_id'] != null,
                double.tryParse('${m['amount']}') ?? 0),
          ])),
    );
  }

  List<Widget> _actions(
      String id, String status, bool isFreelance, bool approved, double amount) {
    final busy = _busyId == id;
    Widget button(String text, VoidCallback onTap, {bool outlined = false}) => Padding(
          padding: const EdgeInsets.only(top: 12),
          child: IPButton(
            height: 44,
            outlined: outlined,
            onPressed: busy ? null : onTap,
            child: busy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                : Text(text,
                    style: TextStyle(
                        color: outlined ? AppTheme.primary : Colors.white,
                        fontWeight: FontWeight.w700)),
          ),
        );

    if (isFreelance) {
      if (status == 'pending') {
        return [
          button('Marquer comme livrée',
              () => _confirmThen(id, 'Confirmer la livraison de cette mission ?', MissionsApi.deliver,
                  'Mission marquée comme livrée.'))
        ];
      }
      // Facture (module P3) : seul le freelance de la mission peut la générer
      if (status == 'confirmed') {
        return [
          button('Générer la facture',
              () => _confirmThen(id, 'Générer la facture de cette mission ?',
                  ApiService.createInvoiceForMission, 'Facture générée.'))
        ];
      }
      return [];
    }
    // Côté entreprise : l'API n'accepte que le bon rôle (403 sinon)
    if (status == 'delivered') {
      return [
        button('Confirmer la livraison',
            () => _confirmThen(id, 'Confirmer que le travail a bien été livré ?', MissionsApi.confirm,
                'Livraison confirmée.'))
      ];
    }
    if ((status == 'confirmed' || status == 'invoiced') && !approved) {
      return [
        button(
            'Approuver le paiement (finance)',
            () => _confirmThen(id, 'Approuver le paiement de cette mission ?', MissionsApi.approvePayment,
                'Paiement approuvé.'),
            outlined: true)
      ];
    }
    // Paiement seulement sur facture : l'API refuse une mission non facturée (409)
    if (status == 'invoiced' && approved) {
      return [
        if (amount >= _doubleValidationThreshold)
          button('Deuxième accord (autre membre finance)', () => _secondApproval(id),
              outlined: true),
        button('Payer avec PayPal', () => _pay(id)),
      ];
    }
    return [];
  }

  Future<void> _confirmThen(String id, String question,
      Future<Map<String, dynamic>> Function(String) action, String success) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(question),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Confirmer')),
        ],
      ),
    );
    if (ok == true) await _run(id, action, success);
  }

  Widget _progress(BuildContext context, int step) => Row(
        children: List.generate(_steps.length, (i) {
          final done = i <= step;
          return Expanded(
            child: Container(
              height: 5,
              margin: EdgeInsets.only(right: i == _steps.length - 1 ? 0 : 4),
              decoration: BoxDecoration(
                color: done ? AppTheme.primary : AppTheme.borderColor(context),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          );
        }),
      );

  Widget _date(BuildContext context, String label, dynamic iso) {
    if (iso == null) return const SizedBox.shrink();
    return Text('$label le ${shortDate(iso as String)}',
        style: TextStyle(fontSize: 11.5, color: AppTheme.textMutedColor(context)));
  }
}

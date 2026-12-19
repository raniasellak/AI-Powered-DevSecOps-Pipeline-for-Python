import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/auth_widgets.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/ip_widgets.dart';
import '../widgets/load_view.dart';
import '../widgets/status_chip.dart';
import 'review_screen.dart';

/// Missions du freelance connecté et des organisations dont il est membre.
///
/// Les actions dépendent du statut ; c'est l'API qui vérifie le rôle :
/// - freelance de la mission : marquer comme livrée
/// - owner / manager : confirmer la livraison
/// - finance : approuver le paiement
/// - owner / manager : noter le freelance une fois la mission payée
class MissionsScreen extends StatefulWidget {
  final ApiService api;
  final String userId;
  const MissionsScreen(
      {super.key, this.api = const ApiService(), required this.userId});

  @override
  State<MissionsScreen> createState() => _MissionsScreenState();
}

class _MissionsScreenState extends State<MissionsScreen> {
  static const _steps = {
    'pending': 'En cours',
    'delivered': 'Livrée',
    'confirmed': 'Confirmée',
    'invoiced': 'Facturée',
    'paid': 'Payée',
  };
  String? _busyId;
  // L'API ne dit pas si une mission est déjà notée : on retient celles
  // notées depuis cet écran.
  final _reviewed = <String>{};

  Future<void> _run(String id, String action, String question, String success,
      Future<void> Function() reload) async {
    if (_busyId != null || !await confirm(context, question) || !mounted) {
      return;
    }
    setState(() => _busyId = id);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.api.missionAction(id, action);
      messenger.showSnackBar(SnackBar(content: Text(success)));
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(
          backgroundColor: AppTheme.accent,
          content: Text(e.status == 403
              ? 'Votre rôle ne permet pas cette action.'
              : e.message)));
    }
    if (!mounted) return;
    setState(() => _busyId = null);
    await reload(); // même après un refus : la mission a pu changer
  }

  Future<void> _review(Map<String, dynamic> mission) async {
    final sent = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
            builder: (_) => ReviewScreen(mission: mission, api: widget.api)));
    if (sent != true || !mounted) return;
    setState(() => _reviewed.add(mission['id'] as String));
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Avis envoyé, merci.')));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppTheme.scaffoldBg(context),
        appBar: AppBar(title: const Text('Mes missions')),
        body: LoadView<List<Map<String, dynamic>>>(
          load: widget.api.getMissions,
          builder: (missions, reload) => [
            if (missions.isEmpty)
              const EmptyState(
                  icon: Icons.assignment_outlined,
                  title: 'Aucune mission',
                  subtitle: 'Une mission est créée quand une entreprise '
                      'retient une candidature.'),
            for (final mission in missions) _card(mission, reload),
          ],
        ),
      );

  Widget _card(Map<String, dynamic> m, Future<void> Function() reload) {
    final status = m['status'] as String;
    final step = _steps.keys.toList().indexOf(status);
    final isFreelance = m['freelance_id'] == widget.userId;
    final muted = AppTheme.textMutedColor(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: IPCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Expanded(
                child: Text(m['title'] as String,
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textColor(context))),
              ),
              StatusChip(label: _steps[status] ?? status, status: status),
            ]),
            const SizedBox(height: 6),
            Text(
                [
                  formatAmount(m['amount']),
                  if (m['delivery_days'] != null) '${m['delivery_days']} jours',
                  isFreelance ? 'vous êtes le freelance' : 'côté entreprise',
                ].join(' · '),
                style: TextStyle(fontSize: 12.5, color: muted)),
            const SizedBox(height: 14),
            Row(children: [
              for (var i = 0; i < _steps.length; i++)
                Expanded(
                  child: Container(
                    height: 5,
                    margin: EdgeInsets.only(right: i < _steps.length - 1 ? 4 : 0),
                    decoration: BoxDecoration(
                      color: i <= step
                          ? AppTheme.primary
                          : AppTheme.borderColor(context),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
            ]),
            const SizedBox(height: 10),
            Wrap(spacing: 14, runSpacing: 4, children: [
              for (final (label, date) in [
                ('Créée', m['created_at']),
                ('Livrée', m['delivered_at']),
                ('Confirmée', m['confirmed_at']),
                ('Payée', m['paid_at']),
              ])
                if (date != null)
                  Text('$label le ${formatDate(date as String)}',
                      style: TextStyle(fontSize: 11.5, color: muted)),
            ]),
            if (m['payment_approved_by_id'] != null) ...[
              const SizedBox(height: 10),
              const SuccessBanner('Paiement approuvé par le service finance.'),
            ],
            _action(m, isFreelance, reload),
          ],
        ),
      ),
    );
  }

  Widget _action(Map<String, dynamic> m, bool isFreelance,
      Future<void> Function() reload) {
    final id = m['id'] as String;
    if (m['status'] == 'paid' && !isFreelance) {
      return Padding(
        padding: const EdgeInsets.only(top: 14),
        child: _reviewed.contains(id)
            ? const SuccessBanner('Vous avez noté cette mission.')
            : OutlinedButton.icon(
                onPressed: () => _review(m),
                icon: const Icon(Icons.star_outline_rounded),
                label: const Text('Noter le freelance')),
      );
    }
    final approved = m['payment_approved_by_id'] != null;
    final next = switch ((m['status'], isFreelance)) {
      ('pending', true) => (
          'deliver',
          'Marquer comme livrée',
          'Confirmer la livraison de cette mission ?',
          'Mission marquée comme livrée.'
        ),
      ('delivered', false) => (
          'confirm',
          'Confirmer la livraison',
          'Confirmer que le travail a bien été livré ?',
          'Livraison confirmée.'
        ),
      ('confirmed' || 'invoiced', false) when !approved => (
          'approve-payment',
          'Approuver le paiement (finance)',
          'Approuver le paiement de cette mission ?',
          'Paiement approuvé.'
        ),
      _ => null,
    };
    if (next == null) return const SizedBox.shrink();
    final (action, label, question, success) = next;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: SubmitButton(label,
          loading: _busyId == id,
          onPressed: () => _run(id, action, question, success, reload)),
    );
  }
}

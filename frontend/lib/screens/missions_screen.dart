import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../services/missions_api.dart';
import '../theme/app_theme.dart';
import '../widgets/ip_widgets.dart';
import '../widgets/status_chip.dart';

/// Suivi des missions (GET /missions) : celles du freelance connecté et
/// celles des organisations dont l'utilisateur est membre.
///
/// Actions proposées selon le statut ; l'API vérifie le rôle de chacun :
/// - freelance de la mission : « Marquer comme livrée »
/// - owner / manager de l'entreprise : « Confirmer la livraison »
/// - finance de l'entreprise : « Approuver le paiement »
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
            ..._actions(id, status, isFreelance, m['payment_approved_by_id'] != null),
          ])),
    );
  }

  List<Widget> _actions(String id, String status, bool isFreelance, bool approved) {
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

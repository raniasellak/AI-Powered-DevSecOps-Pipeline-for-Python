import 'package:flutter/material.dart';
import '../services/admin_api.dart';
import '../theme/app_theme.dart';

/// Interface admin (P4, EF-32) : vue d'ensemble, utilisateurs (modération),
/// transactions, alertes de fraude et journal d'audit chaîné.
/// Style sobre : cartes blanches à bordure fine, couleur réservée aux statuts.
class AdminScreen extends StatelessWidget {
  const AdminScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 5,
      child: Scaffold(
        backgroundColor: AppTheme.scaffoldBg(context),
        appBar: AppBar(
          title: const Text('Administration'),
          backgroundColor: AppTheme.surface(context),
          foregroundColor: AppTheme.textColor(context),
          elevation: 0,
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelColor: AppTheme.textColor(context),
            unselectedLabelColor: AppTheme.textMutedColor(context),
            indicatorColor: AppTheme.textColor(context),
            tabs: const [
              Tab(text: "Vue d'ensemble"),
              Tab(text: 'Utilisateurs'),
              Tab(text: 'Transactions'),
              Tab(text: 'Alertes de fraude'),
              Tab(text: "Journal d'audit"),
            ],
          ),
        ),
        body: const TabBarView(children: [
          _OverviewTab(),
          _UsersTab(),
          _PaymentsTab(alertsOnly: false),
          _PaymentsTab(alertsOnly: true),
          _AuditTab(),
        ]),
      ),
    );
  }
}

// ── Éléments communs ─────────────────────────────────────────────────────────

const _fraudLabels = {
  'montant_inhabituel': 'Montant inhabituel pour cette entreprise',
  'rafale_de_paiements': 'Plusieurs paiements en moins de 10 minutes',
  'juste_sous_le_seuil': 'Montant juste sous le seuil de double validation',
  'premier_paiement_au_freelance': 'Premier paiement à ce freelance',
};

const _paymentStatus = {
  'pending': 'En attente',
  'captured': 'Encaissé',
  'failed': 'Échoué',
};

String _money(dynamic amount, String currency) {
  final value = double.tryParse(amount.toString()) ?? 0;
  final parts = value.toStringAsFixed(2).split('.');
  final grouped = parts[0].replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ' ');
  return '$grouped,${parts[1]} $currency';
}

String _date(String? iso) {
  if (iso == null) return '—';
  final d = DateTime.tryParse(iso)?.toLocal();
  if (d == null) return '—';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
}

class _Panel extends StatelessWidget {
  final Widget child;
  const _Panel({required this.child});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppTheme.surface(context),
          border: Border.all(color: AppTheme.borderColor(context)),
          borderRadius: BorderRadius.circular(8),
        ),
        child: child,
      );
}

class _Tag extends StatelessWidget {
  final String label;
  final Color color;
  const _Tag(this.label, this.color);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(label,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color)),
      );
}

/// Charge une donnée, affiche l'erreur avec un bouton Réessayer, et
/// recharge au geste « tirer pour actualiser ».
class _Loader<T> extends StatefulWidget {
  final Future<T> Function() load;
  final Widget Function(BuildContext, T, VoidCallback reload) builder;
  const _Loader({super.key, required this.load, required this.builder});

  @override
  State<_Loader<T>> createState() => _LoaderState<T>();
}

class _LoaderState<T> extends State<_Loader<T>> {
  late Future<T> _future = widget.load();

  void _reload() => setState(() => _future = widget.load());

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(snap.error.toString().replaceFirst('Exception: ', ''),
                    style: TextStyle(color: AppTheme.textMutedColor(context))),
                const SizedBox(height: 12),
                OutlinedButton(onPressed: _reload, child: const Text('Réessayer')),
              ]),
            );
          }
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: widget.builder(context, snap.data as T, _reload),
          );
        },
      );
}

Widget _empty(BuildContext context, String text) => ListView(
      padding: const EdgeInsets.all(32),
      children: [
        Center(
          child: Text(text, style: TextStyle(color: AppTheme.textMutedColor(context))),
        ),
      ],
    );

// ── Vue d'ensemble ───────────────────────────────────────────────────────────

class _OverviewTab extends StatelessWidget {
  const _OverviewTab();

  @override
  Widget build(BuildContext context) => _Loader<Map<String, dynamic>>(
        load: AdminApi.overview,
        builder: (context, data, _) {
          final byStatus = (data['payments_by_status'] as Map).cast<String, dynamic>();
          final totals = (data['captured_totals'] as Map).cast<String, dynamic>();
          final chainOk = data['audit_chain_valid'] == true;
          final metrics = [
            ('Comptes', '${data['users_total']}',
                '${data['users_suspended']} suspendu(s)'),
            ('Paiements encaissés', '${byStatus['captured'] ?? 0}',
                totals.isEmpty
                    ? 'Aucun montant encaissé'
                    : totals.entries.map((e) => _money(e.value, e.key)).join(' · ')),
            ('Paiements en attente', '${byStatus['pending'] ?? 0}',
                '${byStatus['failed'] ?? 0} échoué(s)'),
            ('Alertes de fraude', '${data['fraud_alerts']}',
                'Score ≥ ${data['fraud_alert_threshold']} sur 100'),
          ];
          return ListView(padding: const EdgeInsets.all(16), children: [
            LayoutBuilder(builder: (context, c) {
              final perRow = c.maxWidth > 760 ? 4 : 2;
              final w = (c.maxWidth - 12 * (perRow - 1)) / perRow;
              return Wrap(spacing: 12, runSpacing: 12, children: [
                for (final (label, value, hint) in metrics)
                  SizedBox(
                    width: w,
                    child: _Panel(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(label,
                            style: TextStyle(
                                fontSize: 13, color: AppTheme.textMutedColor(context))),
                        const SizedBox(height: 6),
                        Text(value,
                            style: TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.textColor(context),
                                fontFeatures: const [FontFeature.tabularFigures()])),
                        const SizedBox(height: 4),
                        Text(hint,
                            style: TextStyle(
                                fontSize: 12, color: AppTheme.textMutedColor(context))),
                      ]),
                    ),
                  ),
              ]);
            }),
            const SizedBox(height: 12),
            _Panel(
              child: Row(children: [
                Icon(chainOk ? Icons.verified_outlined : Icons.error_outline,
                    color: chainOk ? AppTheme.success : AppTheme.accent),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    chainOk
                        ? "Journal d'audit intègre : ${data['audit_entries']} entrées vérifiées."
                        : "Journal d'audit altéré : une entrée a été modifiée ou supprimée.",
                    style: TextStyle(color: AppTheme.textColor(context)),
                  ),
                ),
              ]),
            ),
          ]);
        },
      );
}

// ── Utilisateurs et modération ───────────────────────────────────────────────

class _UsersTab extends StatefulWidget {
  const _UsersTab();
  @override
  State<_UsersTab> createState() => _UsersTabState();
}

class _UsersTabState extends State<_UsersTab> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _toggle(Map<String, dynamic> user, VoidCallback reload) async {
    final suspend = user['is_active'] == true;
    final reason = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(suspend ? 'Suspendre ce compte' : 'Réactiver ce compte'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(user['email'] as String),
          const SizedBox(height: 8),
          if (suspend)
            const Text('La personne est déconnectée tout de suite et ne peut plus se connecter.'),
          const SizedBox(height: 12),
          TextField(
            controller: reason,
            maxLength: 200,
            decoration: const InputDecoration(
              labelText: 'Motif (écrit dans le journal d\'audit)',
              border: OutlineInputBorder(),
            ),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(
            onPressed: () {
              if (reason.text.trim().length >= 3) Navigator.pop(ctx, true);
            },
            child: Text(suspend ? 'Suspendre' : 'Réactiver'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await AdminApi.setUserStatus(user['id'] as String, !suspend, reason.text.trim());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(suspend ? 'Compte suspendu' : 'Compte réactivé')));
      reload();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
    }
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: TextField(
            controller: _search,
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'nom@entreprise.ma',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            onSubmitted: (v) => setState(() => _query = v.trim()),
          ),
        ),
        Expanded(
          child: _Loader<List<Map<String, dynamic>>>(
            key: ValueKey(_query),
            load: () => AdminApi.users(q: _query),
            builder: (context, users, reload) {
              if (users.isEmpty) return _empty(context, 'Aucun compte ne correspond à cette recherche.');
              return ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: users.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, i) {
                  final u = users[i];
                  final active = u['is_active'] == true;
                  return _Panel(
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(u['display_name'] ?? u['email'],
                              style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.textColor(context))),
                          const SizedBox(height: 2),
                          Text('${u['email']} · ${u['role']} · inscrit le ${_date(u['created_at']).split(' ').first}',
                              style: TextStyle(
                                  fontSize: 12, color: AppTheme.textMutedColor(context))),
                          const SizedBox(height: 6),
                          Wrap(spacing: 6, children: [
                            active
                                ? const _Tag('Actif', AppTheme.success)
                                : const _Tag('Suspendu', AppTheme.accent),
                            if (u['totp_enabled'] == true) const _Tag('MFA', AppTheme.textMid),
                            if (u['is_email_verified'] != true)
                              const _Tag('Email non vérifié', AppTheme.warning),
                          ]),
                        ]),
                      ),
                      if (u['role'] != 'admin')
                        OutlinedButton(
                          onPressed: () => _toggle(u, reload),
                          child: Text(active ? 'Suspendre' : 'Réactiver'),
                        ),
                    ]),
                  );
                },
              );
            },
          ),
        ),
      ]);
}

// ── Transactions et alertes de fraude ────────────────────────────────────────

class _PaymentsTab extends StatelessWidget {
  final bool alertsOnly;
  const _PaymentsTab({required this.alertsOnly});

  Color _statusColor(String s) => switch (s) {
        'captured' => AppTheme.success,
        'failed' => AppTheme.accent,
        _ => AppTheme.warning,
      };

  @override
  Widget build(BuildContext context) => _Loader<List<Map<String, dynamic>>>(
        load: alertsOnly ? AdminApi.fraudAlerts : AdminApi.payments,
        builder: (context, rows, _) {
          if (rows.isEmpty) {
            return _empty(context,
                alertsOnly ? 'Aucun paiement au-dessus du seuil d\'alerte.' : 'Aucune transaction pour le moment.');
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: rows.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, i) {
              final p = rows[i];
              final score = p['fraud_score'] as int?;
              final reasons = (p['fraud_reasons'] as List).cast<String>();
              return _Panel(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(p['mission_title'] as String,
                            style: TextStyle(
                                fontWeight: FontWeight.w600, color: AppTheme.textColor(context))),
                        const SizedBox(height: 2),
                        Text('Créé le ${_date(p['created_at'])}'
                            '${p['captured_at'] != null ? ' · encaissé le ${_date(p['captured_at'])}' : ''}',
                            style: TextStyle(fontSize: 12, color: AppTheme.textMutedColor(context))),
                      ]),
                    ),
                    Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(_money(p['amount'], p['currency'] as String),
                          style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textColor(context),
                              fontFeatures: const [FontFeature.tabularFigures()])),
                      const SizedBox(height: 4),
                      _Tag(_paymentStatus[p['status']] ?? p['status'], _statusColor(p['status'])),
                    ]),
                  ]),
                  if (score != null) ...[
                    const SizedBox(height: 10),
                    Text('Score de fraude : $score / 100',
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textColor(context))),
                    for (final r in reasons)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text('• ${_fraudLabels[r] ?? r}',
                            style: TextStyle(fontSize: 12, color: AppTheme.textMutedColor(context))),
                      ),
                  ],
                ]),
              );
            },
          );
        },
      );
}

// ── Journal d'audit ──────────────────────────────────────────────────────────

class _AuditTab extends StatelessWidget {
  const _AuditTab();

  @override
  Widget build(BuildContext context) => _Loader<Map<String, dynamic>>(
        load: AdminApi.auditLog,
        builder: (context, data, _) {
          final items = (data['items'] as List).cast<Map<String, dynamic>>();
          final ok = data['chain_valid'] == true;
          return ListView(padding: const EdgeInsets.all(16), children: [
            _Panel(
              child: Text(
                ok
                    ? 'Chaîne vérifiée : ${data['entries']} entrées, aucune modification détectée.'
                    : 'Chaîne rompue : une entrée a été modifiée, supprimée ou insérée hors application.',
                style: TextStyle(
                    fontWeight: FontWeight.w600, color: ok ? AppTheme.success : AppTheme.accent),
              ),
            ),
            const SizedBox(height: 12),
            if (items.isEmpty)
              Text('Aucune action enregistrée pour le moment.',
                  style: TextStyle(color: AppTheme.textMutedColor(context))),
            for (final e in items)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: AppTheme.borderColor(context))),
                ),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(
                    width: 48,
                    child: Text('#${e['seq']}',
                        style: TextStyle(color: AppTheme.textMutedColor(context))),
                  ),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${e['action']} · ${e['resource']}',
                          style: TextStyle(
                              fontWeight: FontWeight.w600, color: AppTheme.textColor(context))),
                      Text('${e['actor_email'] ?? 'inconnu'} · ${_date(e['created_at'])}',
                          style: TextStyle(fontSize: 12, color: AppTheme.textMutedColor(context))),
                      if (e['detail'] != null)
                        Text(e['detail'] as String,
                            style: TextStyle(fontSize: 12, color: AppTheme.textColor(context))),
                    ]),
                  ),
                ]),
              ),
          ]);
        },
      );
}

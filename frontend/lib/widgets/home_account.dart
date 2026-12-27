import 'package:flutter/material.dart';

import '../screens/company_offers_screen.dart';
import '../screens/create_organisation_screen.dart';
import '../screens/invoices_screen.dart';
import '../screens/job_detail_screen.dart';
import '../screens/jobs_screen.dart';
import '../screens/missions_screen.dart';
import '../screens/my_applications_screen.dart';
import '../services/home_api.dart';
import '../services/missions_api.dart';
import '../theme/app_theme.dart';
import 'ip_widgets.dart';

/// Montant TTC, TVA arrondie au centime (comme l'écran des factures).
double invoiceTtc(Json invoice) {
  final ht = (invoice['amount'] as num?)?.toDouble() ?? 0;
  final rate = (invoice['tax_rate'] as num?)?.toDouble() ?? 0;
  return ht + (ht * rate * 100).round() / 100;
}

/// L'API renvoie les montants décimaux en texte ("950.00").
String _money(Object? value) =>
    '${(double.tryParse('$value') ?? 0).toStringAsFixed(2)} MAD';

/// Partie « Pour vous » de la page d'accueil : seulement les données du compte
/// connecté, avec les mêmes composants que le reste de la page.
class HomeAccountSection extends StatelessWidget {
  final HomeData? data;
  final bool failed;
  final VoidCallback onReload;

  /// Ouvre un écran, puis recharge les données au retour.
  final void Function(Widget screen) onOpen;

  const HomeAccountSection({
    super.key,
    required this.data,
    required this.failed,
    required this.onReload,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final d = data;
    return Container(
      width: double.infinity,
      color: AppTheme.scaffoldBg(context),
      padding: const EdgeInsets.fromLTRB(24, 56, 24, 0),
      child: d == null
          ? Center(
              child: failed
                  ? _RetryBanner('Vos données n\'ont pas pu être chargées.', onReload)
                  : const Padding(
                      padding: EdgeInsets.all(32),
                      child: CircularProgressIndicator(color: AppTheme.primary)))
          : LayoutBuilder(builder: (context, constraints) {
              final blocks = _blocks(d);
              final wide = constraints.maxWidth > 900;
              final width =
                  wide ? (constraints.maxWidth - 28) / 2 : constraints.maxWidth;
              return Wrap(spacing: 28, runSpacing: 40, children: [
                for (final b in blocks) SizedBox(width: width, child: b),
              ]);
            }),
    );
  }

  List<Widget> _blocks(HomeData d) => [
        if (d.isFreelance) ...[_openOffers(d), _applications(d)],
        if (d.organisations == null)
          _Block(
              label: 'Mes offres',
              title: 'Vos offres publiées',
              rows: null,
              empty: '',
              onReload: onReload)
        else if (d.hasCompanySide)
          _companyOffers(d),
        _missions(d),
        _invoices(d),
      ];

  Widget _openOffers(HomeData d) => _Block(
        label: 'Pour vous',
        title: d.offersMatchSkills
            ? 'Offres selon vos compétences'
            : 'Dernières offres ouvertes',
        rows: d.openOffers?.take(HomeApi.shown).map((o) => _Row(
              icon: Icons.work_outline,
              title: o['title'] as String,
              subtitle: [
                if (o['category'] != null) o['category'],
                '${o['delivery_days']} jours',
              ].join(' · '),
              trailing: _money(o['budget']),
              onTap: () => onOpen(JobDetailScreen(offer: o)),
            )),
        empty: 'Aucune nouvelle offre ouverte pour le moment.',
        action: 'Voir toutes les offres',
        onAction: () => onOpen(const JobsScreen()),
        onReload: onReload,
      );

  Widget _applications(HomeData d) => _Block(
        label: 'Mes candidatures',
        title: 'Suivi de vos candidatures',
        rows: d.applications?.take(HomeApi.shown).map((a) => _Row(
              icon: Icons.send_outlined,
              title: a['offer_title'] as String? ?? 'Offre',
              subtitle: 'Envoyée le ${shortDate(a['created_at'] as String?)}'
                  ' · ${_money(a['proposed_amount'])}',
              status: a['status'] as String?,
              onTap: () => onOpen(const MyApplicationsScreen()),
            )),
        empty: 'Vous n\'avez pas encore postulé.',
        action: 'Voir mes candidatures',
        onAction: () => onOpen(const MyApplicationsScreen()),
        onReload: onReload,
      );

  Widget _companyOffers(HomeData d) {
    final orgs = d.organisations!;
    if (orgs.isEmpty) {
      return _Block(
        label: 'Mes offres',
        title: 'Vos offres publiées',
        rows: const [],
        empty: 'Créez votre entreprise pour publier votre première offre.',
        action: 'Créer mon entreprise',
        onAction: () => onOpen(const CreateOrganisationScreen()),
        onReload: onReload,
      );
    }
    final names = {for (final o in orgs) o['id']: o['name'] as String};
    return _Block(
      label: 'Mes offres',
      title: 'Offres de votre entreprise',
      rows: d.companyOffers?.take(HomeApi.shown).map((o) {
        final n = o['applications_count'] as int?;
        return _Row(
          icon: Icons.post_add,
          title: o['title'] as String,
          subtitle: [
            if (orgs.length > 1) names[o['organization_id']],
            if (n != null)
              n == 0
                  ? 'Aucune candidature'
                  : '$n candidature${n > 1 ? 's' : ''} reçue${n > 1 ? 's' : ''}',
            _money(o['budget']),
          ].join(' · '),
          status: o['status'] as String?,
          onTap: () =>
              onOpen(CompanyOffersScreen(orgId: o['organization_id'] as String)),
        );
      }),
      empty: 'Aucune offre publiée pour le moment.',
      action: 'Gérer les offres',
      onAction: () =>
          onOpen(CompanyOffersScreen(orgId: orgs.first['id'] as String)),
      onReload: onReload,
    );
  }

  Widget _missions(HomeData d) {
    // Missions en cours d'abord, puis les missions payées
    final all = d.missions;
    final sorted = all == null
        ? null
        : [
            ...all.where((m) => m['status'] != 'paid'),
            ...all.where((m) => m['status'] == 'paid'),
          ];
    return _Block(
      label: 'Mes missions',
      title: 'Vos missions',
      rows: sorted?.take(HomeApi.shown).map((m) => _Row(
            icon: Icons.assignment_outlined,
            title: m['title'] as String,
            subtitle: '${_money(m['amount'])} HT',
            status: m['status'] as String?,
            onTap: () => onOpen(const MissionsScreen()),
          )),
      empty: 'Aucune mission pour le moment.',
      action: 'Voir mes missions',
      onAction: () => onOpen(const MissionsScreen()),
      onReload: onReload,
    );
  }

  Widget _invoices(HomeData d) => _Block(
        label: d.isAdmin ? 'Factures' : 'Mes factures',
        title: d.isAdmin ? 'Factures de la plateforme' : 'Vos dernières factures',
        rows: d.invoices?.take(HomeApi.shown).map((i) => _Row(
              icon: Icons.receipt_long,
              title: i['number'] as String? ?? '—',
              subtitle: [
                if (!d.isAdmin) i['issued'] == true ? 'Émise' : 'Reçue',
                i['mission_title'],
                '${_money(invoiceTtc(i))} TTC',
              ].join(' · '),
              status: i['mission_status'] == 'paid' ? 'paid' : 'pending',
              onTap: () => onOpen(const InvoicesScreen()),
            )),
        empty: 'Aucune facture pour le moment.',
        action: 'Voir mes factures',
        onAction: () => onOpen(const InvoicesScreen()),
        onReload: onReload,
      );
}

class _RetryBanner extends StatelessWidget {
  final String message;
  final VoidCallback onReload;
  const _RetryBanner(this.message, this.onReload);

  @override
  Widget build(BuildContext context) => Column(children: [
        ErrorBanner(message),
        TextButton(onPressed: onReload, child: const Text('Réessayer')),
      ]);
}

/// Un bloc : étiquette, titre, cartes et lien. [rows] null = échec.
class _Block extends StatelessWidget {
  final String label, title, empty;
  final Iterable<Widget>? rows;
  final String? action;
  final VoidCallback? onAction;
  final VoidCallback onReload;

  const _Block({
    required this.label,
    required this.title,
    required this.rows,
    required this.empty,
    required this.onReload,
    this.action,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionLabel(label),
          const SizedBox(height: 10),
          Text(title,
              style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textColor(context),
                  height: 1.2)),
          const SizedBox(height: 14),
          if (rows == null)
            _RetryBanner('Chargement impossible.', onReload)
          else if (rows!.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(empty,
                  style: TextStyle(
                      fontSize: 13, color: AppTheme.textMutedColor(context))),
            )
          else
            ...rows!,
          if (action != null)
            OutlinedButton(
              onPressed: onAction,
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: AppTheme.primary),
                foregroundColor: AppTheme.primary,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20)),
              ),
              child: Text(action!),
            ),
        ],
      );
}

class _Row extends StatelessWidget {
  final IconData icon;
  final String title, subtitle;
  final String? trailing, status;
  final VoidCallback onTap;

  const _Row({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailing,
    this.status,
  });

  static Color _statusColor(String status) => switch (status) {
        'paid' || 'accepted' || 'published' || 'confirmed' => AppTheme.success,
        'rejected' || 'cancelled' || 'expired' => AppTheme.accent,
        'pending' || 'draft' => AppTheme.warning,
        _ => AppTheme.primary,
      };

  @override
  Widget build(BuildContext context) {
    final color = status == null ? AppTheme.primary : _statusColor(status!);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: IPCard(
            padding: const EdgeInsets.all(16),
            borderRadius: 14,
            child: Row(children: [
              Icon(icon, color: AppTheme.primary, size: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                            color: AppTheme.textColor(context))),
                    const SizedBox(height: 2),
                    Text(subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 11.5,
                            color: AppTheme.textMutedColor(context))),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: status == null
                      ? AppTheme.primaryLight
                      : color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(trailing ?? statusLabel(status),
                    style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: color)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

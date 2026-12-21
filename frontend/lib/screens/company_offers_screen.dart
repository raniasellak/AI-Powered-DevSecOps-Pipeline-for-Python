import 'package:flutter/material.dart';
import '../services/missions_api.dart';
import '../theme/app_theme.dart';
import '../widgets/ip_widgets.dart';
import '../widgets/status_chip.dart';
import 'create_offer_screen.dart';
import 'offer_applications_screen.dart';

/// Offres de l'organisation (GET /organisations/{id}/offers), brouillons
/// compris. Depuis cet écran, l'owner ou le manager :
/// - crée une offre (bouton « Nouvelle offre ») ;
/// - publie un brouillon (POST /offers/{id}/publish) ;
/// - ouvre les candidatures reçues sur une offre publiée ou attribuée.
/// Les rôles sont vérifiés par l'API : un membre finance voit la liste mais
/// reçoit 403 s'il tente de créer, publier ou lire les candidatures.
class CompanyOffersScreen extends StatefulWidget {
  final String orgId;
  const CompanyOffersScreen({super.key, required this.orgId});
  @override
  State<CompanyOffersScreen> createState() => _CompanyOffersScreenState();
}

class _CompanyOffersScreenState extends State<CompanyOffersScreen> {
  List<Map<String, dynamic>> _offers = [];
  bool _loading = true;
  String? _error;
  String? _busyId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final offers = await MissionsApi.organisationOffers(widget.orgId);
      if (!mounted) return;
      setState(() => _offers = offers);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _create() async {
    final created = await Navigator.push<bool>(context,
        MaterialPageRoute(builder: (_) => CreateOfferScreen(orgId: widget.orgId)));
    if (created == true) _load();
  }

  Future<void> _publish(String id) async {
    setState(() => _busyId = id);
    try {
      final updated = await MissionsApi.publishOffer(id);
      if (!mounted) return;
      setState(() {
        final i = _offers.indexWhere((o) => o['id'] == id);
        if (i >= 0) _offers[i] = updated;
      });
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Offre publiée : les freelances peuvent postuler.')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppTheme.accent, content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _openApplications(Map<String, dynamic> offer) async {
    await Navigator.push(context,
        MaterialPageRoute(builder: (_) => OfferApplicationsScreen(offer: offer)));
    // Une candidature retenue fait passer l'offre à « Attribuée »
    _load();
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
        title: Text('Offres de mon entreprise',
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
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppTheme.primary,
        foregroundColor: Colors.white,
        onPressed: _create,
        icon: const Icon(Icons.add),
        label: const Text('Nouvelle offre', style: TextStyle(fontWeight: FontWeight.w700)),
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
    if (_offers.isEmpty) {
      return EmptyState(
        icon: Icons.post_add,
        title: 'Aucune offre',
        subtitle: 'Créez une offre pour recevoir des candidatures de freelances.',
        actionLabel: 'Créer une offre',
        onAction: _create,
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        // Marge basse : la liste ne passe pas sous le bouton flottant
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        itemCount: _offers.length,
        itemBuilder: (_, i) => _card(context, _offers[i]),
      ),
    );
  }

  Widget _card(BuildContext context, Map<String, dynamic> o) {
    final id = o['id'] as String;
    final status = o['status'] as String;
    final muted = AppTheme.textMutedColor(context);
    final deadline = o['application_deadline'] as String?;
    final busy = _busyId == id;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: IPCard(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
                child: Text(o['title'] as String,
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14.5,
                        color: AppTheme.textColor(context)))),
            StatusChip(label: statusLabel(status), status: status),
          ]),
          const SizedBox(height: 8),
          Text(
              '${o['budget']} MAD · ${o['delivery_days']} jours'
              '${o['category'] != null ? ' · ${o['category']}' : ''}',
              style: TextStyle(fontSize: 12.5, color: muted)),
          const SizedBox(height: 2),
          Text(
              'Créée le ${shortDate(o['created_at'] as String?)}'
              '${deadline != null ? ' · candidatures jusqu\'au ${shortDate(deadline)}' : ''}',
              style: TextStyle(fontSize: 12, color: muted)),
          if (status == 'draft') ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: busy ? null : () => _publish(id),
                icon: busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.publish, size: 18),
                label: const Text('Publier'),
              ),
            ),
          ],
          if (status == 'published' || status == 'assigned' || status == 'expired') ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                onPressed: () => _openApplications(o),
                icon: const Icon(Icons.people_outline, size: 18),
                label: Text(status == 'published' ? 'Voir les candidatures' : 'Candidatures'),
              ),
            ),
          ],
        ]),
      ),
    );
  }
}

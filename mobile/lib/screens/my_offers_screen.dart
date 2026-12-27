import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../services/organisation_store.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/auth_widgets.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/ip_widgets.dart';
import '../widgets/load_view.dart';
import '../widgets/status_chip.dart';
import 'members_screen.dart';
import 'offer_form_screen.dart';
import 'offers_screen.dart';
import 'received_applications_screen.dart';

typedef _Data = ({
  Map<String, dynamic> organisation,
  List<Map<String, dynamic>> offers
});

/// Offres de l'organisation ouverte : en créer une, la publier, choisir un
/// freelance.
class MyOffersScreen extends StatefulWidget {
  final ApiService api;
  final String userId;
  const MyOffersScreen(
      {super.key, this.api = const ApiService(), required this.userId});

  @override
  State<MyOffersScreen> createState() => _MyOffersScreenState();
}

class _MyOffersScreenState extends State<MyOffersScreen> {
  int _version = 0; // change pour tout recharger
  String? _busyId;

  void _refresh() {
    if (mounted) setState(() => _version++);
  }

  void _toast(String message, {bool error = false}) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          backgroundColor: error ? AppTheme.accent : null,
          content: Text(message)));

  /// Dernière organisation ouverte, sinon la première de l'utilisateur.
  /// null : il n'appartient à aucune organisation.
  Future<_Data?> _load() async {
    var id = await OrganisationStore.last(widget.userId);
    if (id == null) {
      final mine = await widget.api.getMyOrganisations();
      if (mine.isEmpty) return null;
      id = mine.first['id'] as String;
      await OrganisationStore.save(widget.userId, id);
    }
    return (
      organisation: await widget.api.getOrganisation(id),
      offers: await widget.api.getOrganisationOffers(id),
    );
  }

  Future<void> _openOrganisations() async {
    await Navigator.push(
        context,
        MaterialPageRoute<void>(
            builder: (_) =>
                MembersScreen(api: widget.api, userId: widget.userId)));
    _refresh();
  }

  Future<void> _create(String organisationId) async {
    final message = await Navigator.push<String>(
        context,
        MaterialPageRoute(
            builder: (_) => OfferFormScreen(
                organisationId: organisationId, api: widget.api)));
    if (message == null || !mounted) return;
    _toast(message);
    _refresh();
  }

  Future<void> _publish(String id) async {
    if (_busyId != null ||
        !await confirm(context, 'Publier cette offre ? Tous les freelances '
            'pourront la voir.', action: 'Publier') ||
        !mounted) {
      return;
    }
    setState(() => _busyId = id);
    try {
      await widget.api.publishOffer(id);
      if (mounted) _toast('Offre publiée.');
    } on ApiException catch (e) {
      if (mounted) _toast(e.message, error: true);
    }
    _busyId = null;
    _refresh();
  }

  Future<void> _openApplications(Map<String, dynamic> offer) async {
    await Navigator.push(
        context,
        MaterialPageRoute<void>(
            builder: (_) =>
                ReceivedApplicationsScreen(offer: offer, api: widget.api)));
    _refresh(); // l'offre a pu être attribuée
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppTheme.scaffoldBg(context),
        appBar: AppBar(title: const Text('Mes offres'), actions: [
          IconButton(
              tooltip: 'Changer d\'organisation',
              icon: const Icon(Icons.business),
              onPressed: _openOrganisations),
        ]),
        // La liste est vide ou contient l'organisation : LoadView attend une
        // donnée non nulle.
        body: LoadView<List<_Data>>(
          key: ValueKey(_version),
          load: () async => [
            for (final data in [await _load()])
              if (data != null) data
          ],
          builder: (data, _) => data.isEmpty
              ? [
                  const EmptyState(
                      icon: Icons.business,
                      title: 'Aucune organisation ouverte',
                      subtitle: 'Une offre est publiée au nom d\'une '
                          'organisation : ouvrez la vôtre ou créez-la.'),
                  const SizedBox(height: 16),
                  SubmitButton('Choisir une organisation',
                      loading: false, onPressed: _openOrganisations),
                ]
              : _content(data.first),
        ),
      );

  List<Widget> _content(_Data data) => [
        Semantics(
          container: true,
          child: Text(data.organisation['name'] as String,
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textColor(context))),
        ),
        const SizedBox(height: 12),
        SubmitButton('Nouvelle offre',
            loading: false,
            onPressed: () => _create(data.organisation['id'] as String)),
        const SizedBox(height: 16),
        if (data.offers.isEmpty)
          const EmptyState(
              icon: Icons.work_outline,
              title: 'Aucune offre',
              subtitle: 'Créez votre première offre de mission.'),
        for (final offer in data.offers) _card(offer),
      ];

  Widget _card(Map<String, dynamic> offer) {
    final id = offer['id'] as String;
    final status = offer['status'] as String;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: IPCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Expanded(
                child: Text(offer['title'] as String,
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textColor(context))),
              ),
              StatusChip(label: statusLabel(status), status: status),
            ]),
            const SizedBox(height: 4),
            Text(formatAmount(offer['budget']),
                style: const TextStyle(
                    fontWeight: FontWeight.w800, color: AppTheme.primary)),
            const SizedBox(height: 10),
            OfferMeta(offer),
            const SizedBox(height: 14),
            if (status == 'draft')
              SubmitButton('Publier',
                  loading: _busyId == id, onPressed: () => _publish(id))
            else
              OutlinedButton(
                  onPressed: () => _openApplications(offer),
                  child: const Text('Voir les candidatures')),
          ],
        ),
      ),
    );
  }
}

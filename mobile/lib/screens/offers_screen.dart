import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/ip_widgets.dart';
import '../widgets/load_view.dart';
import 'offer_detail_screen.dart';

/// Offres publiées, avec recherche et catégories.
class OffersScreen extends StatefulWidget {
  final ApiService api;
  const OffersScreen({super.key, this.api = const ApiService()});

  @override
  State<OffersScreen> createState() => _OffersScreenState();
}

class _OffersScreenState extends State<OffersScreen> {
  static const _all = 'Toutes';
  final _search = TextEditingController();
  String _category = _all;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppTheme.scaffoldBg(context),
        appBar: AppBar(title: const Text('Offres de missions')),
        body: LoadView<List<Map<String, dynamic>>>(
            load: widget.api.getOffers, builder: _list),
      );

  List<Widget> _list(
      List<Map<String, dynamic>> offers, Future<void> Function() reload) {
    final categories = {
      for (final o in offers)
        if ((o['category'] ?? '') != '') o['category'] as String
    }.toList()
      ..sort();
    // La catégorie choisie a pu disparaître après une actualisation.
    final category = categories.contains(_category) ? _category : _all;
    final query = _search.text.trim().toLowerCase();
    final shown = offers.where((o) =>
        (category == _all || o['category'] == category) &&
        '${o['title']} ${o['description']} ${o['category'] ?? ''}'
            .toLowerCase()
            .contains(query)).toList();

    return [
      IPTextField(
        controller: _search,
        label: 'Titre, compétence, catégorie…',
        icon: Icons.search,
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 12),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final c in [_all, ...categories])
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(c),
                showCheckmark: false,
                selected: c == category,
                selectedColor: AppTheme.primary,
                backgroundColor: AppTheme.cardBg(context),
                side: BorderSide(
                    color: c == category
                        ? AppTheme.primary
                        : AppTheme.borderColor(context)),
                labelStyle: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: c == category
                        ? Colors.white
                        : AppTheme.textMutedColor(context)),
                onSelected: (_) => setState(() => _category = c),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 12),
      if (shown.isEmpty)
        const EmptyState(
            icon: Icons.work_off_outlined,
            title: 'Aucune offre',
            subtitle: 'Aucune offre publiée ne correspond à votre recherche.')
      else
        Text('${shown.length} offre${shown.length > 1 ? 's' : ''}',
            style: TextStyle(
                fontWeight: FontWeight.w700,
                color: AppTheme.textColor(context))),
      const SizedBox(height: 8),
      for (final offer in shown) _card(offer, reload),
    ];
  }

  Widget _card(Map<String, dynamic> o, Future<void> Function() reload) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: GestureDetector(
          onTap: () async {
            // La recherche oublie le focus, sinon le clavier se rouvre au retour.
            FocusManager.instance.primaryFocus?.unfocus(
                disposition: UnfocusDisposition.previouslyFocusedChild);
            await Navigator.push(
                context,
                MaterialPageRoute<void>(
                    builder: (_) =>
                        OfferDetailScreen(offer: o, api: widget.api)));
            if (mounted) reload();
          },
          child: IPCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(o['title'] as String,
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textColor(context))),
                const SizedBox(height: 4),
                Text(formatAmount(o['budget']),
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, color: AppTheme.primary)),
                const SizedBox(height: 8),
                Text(o['description'] as String,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 12.5,
                        height: 1.4,
                        color: AppTheme.textMutedColor(context))),
                const SizedBox(height: 10),
                OfferMeta(o),
              ],
            ),
          ),
        ),
      );
}

/// Catégorie, délai et date limite d'une offre.
class OfferMeta extends StatelessWidget {
  final Map<String, dynamic> offer;
  const OfferMeta(this.offer, {super.key});

  @override
  Widget build(BuildContext context) {
    final category = offer['category'] as String? ?? '';
    final deadline = offer['application_deadline'] as String?;
    return Wrap(spacing: 14, runSpacing: 6, children: [
      if (category.isNotEmpty) MetaText(Icons.sell_outlined, category),
      MetaText(Icons.timer_outlined, '${offer['delivery_days']} jours'),
      if (deadline != null)
        MetaText(Icons.event_outlined, 'Avant le ${formatDate(deadline)}'),
    ]);
  }
}

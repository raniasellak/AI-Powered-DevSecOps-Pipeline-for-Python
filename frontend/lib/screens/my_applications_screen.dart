import 'package:flutter/material.dart';
import '../services/missions_api.dart';
import '../theme/app_theme.dart';
import '../widgets/ip_widgets.dart';
import '../widgets/status_chip.dart';
import 'jobs_screen.dart';

/// Candidatures du freelance connecté (GET /applications/me).
class MyApplicationsScreen extends StatefulWidget {
  const MyApplicationsScreen({super.key});
  @override
  State<MyApplicationsScreen> createState() => _MyApplicationsScreenState();
}

class _MyApplicationsScreenState extends State<MyApplicationsScreen> {
  List<Map<String, dynamic>> _apps = [];
  final Map<String, String> _offerTitles = {};
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final apps = await MissionsApi.myApplications();
      apps.sort((a, b) => (b['created_at'] as String).compareTo(a['created_at'] as String));
      // Titre de l'offre : une offre attribuée ou annulée n'est plus publique,
      // l'API renvoie alors 404 et on garde un libellé générique.
      for (final a in apps) {
        final id = a['offer_id'] as String;
        if (_offerTitles.containsKey(id)) continue;
        try {
          _offerTitles[id] = (await MissionsApi.getOffer(id))['title'] as String;
        } on ApiException {
          _offerTitles[id] = 'Offre clôturée';
        }
      }
      if (!mounted) return;
      setState(() => _apps = apps);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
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
        title: Text('Mes candidatures',
            style: TextStyle(fontWeight: FontWeight.w800, color: AppTheme.textColor(context))),
        actions: const [ThemeToggleBtn(), SizedBox(width: 16)],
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
    if (_apps.isEmpty) {
      return EmptyState(
        icon: Icons.send_outlined,
        title: 'Aucune candidature',
        subtitle: 'Parcourez les offres publiées et postulez.',
        actionLabel: 'Voir les offres',
        onAction: () =>
            Navigator.push(context, MaterialPageRoute(builder: (_) => const JobsScreen())),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _apps.length,
        itemBuilder: (_, i) {
          final a = _apps[i];
          final status = a['status'] as String;
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            child: IPCard(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(
                        child: Text(_offerTitles[a['offer_id']] ?? 'Offre',
                            style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 14.5,
                                color: AppTheme.textColor(context)))),
                    StatusChip(label: statusLabel(status), status: status),
                  ]),
                  const SizedBox(height: 8),
                  Text('${a['proposed_amount']} MAD · ${a['delivery_days']} jours · '
                      'envoyée le ${shortDate(a['created_at'] as String?)}',
                      style: TextStyle(fontSize: 12.5, color: AppTheme.textMutedColor(context))),
                  if (status == 'accepted') ...[
                    const SizedBox(height: 10),
                    const SuccessBanner('Candidature retenue : la mission est dans « Mes missions ».'),
                  ],
                ])),
          );
        },
      ),
    );
  }
}

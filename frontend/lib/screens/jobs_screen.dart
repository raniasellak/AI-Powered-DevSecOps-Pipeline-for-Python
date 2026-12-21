import 'package:flutter/material.dart';
import '../services/missions_api.dart';
import '../theme/app_theme.dart';
import '../widgets/ip_widgets.dart';
import 'job_detail_screen.dart';
import 'login_screen.dart';

/// Liste des offres publiÃ©es (GET /offers).
class JobsScreen extends StatefulWidget {
  const JobsScreen({super.key});
  @override
  State<JobsScreen> createState() => _JobsScreenState();
}

class _JobsScreenState extends State<JobsScreen> {
  final _searchCtrl = TextEditingController();
  List<Map<String, dynamic>> _offers = [];
  String _category = 'Toutes';
  bool _loading = true;
  bool _needsLogin = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; _needsLogin = false; });
    try {
      final offers = await MissionsApi.listOffers();
      if (!mounted) return;
      setState(() => _offers = offers);
    } on NotLoggedInException {
      if (!mounted) return;
      setState(() => _needsLogin = true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<String> get _categories {
    final cats = _offers
        .map((o) => (o['category'] as String?) ?? '')
        .where((c) => c.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    return ['Toutes', ...cats];
  }

  List<Map<String, dynamic>> get _filtered {
    final q = _searchCtrl.text.trim().toLowerCase();
    return _offers.where((o) {
      final cat = (o['category'] as String?) ?? '';
      final text = '${o['title']} ${o['description']} $cat'.toLowerCase();
      return (_category == 'Toutes' || cat == _category) && (q.isEmpty || text.contains(q));
    }).toList();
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
        title: Text('Offres de missions',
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
      body: _body(context, dark),
    );
  }

  Widget _body(BuildContext context, bool dark) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_needsLogin) {
      return EmptyState(
        icon: Icons.lock_outline,
        title: 'Connexion requise',
        subtitle: 'Connectez-vous pour consulter les offres et postuler.',
        actionLabel: 'Se connecter',
        onAction: () => Navigator.push(
            context, MaterialPageRoute(builder: (_) => const LoginScreen())),
      );
    }
    if (_error != null) {
      return EmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'Chargement impossible',
        subtitle: _error!,
        actionLabel: 'RÃ©essayer',
        onAction: _load,
      );
    }

    final filtered = _filtered;
    return Column(children: [
      // Recherche
      Container(
        color: dark ? AppTheme.dbgWhite : AppTheme.bgWhite,
        padding: const EdgeInsets.all(16),
        child: Container(
          decoration: BoxDecoration(
              color: dark ? AppTheme.dbgCard : AppTheme.bgCard,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.borderColor(context))),
          child: Row(children: [
            const SizedBox(width: 12),
            Icon(Icons.search, color: AppTheme.textMutedColor(context), size: 18),
            const SizedBox(width: 8),
            Expanded(
                child: TextField(
              controller: _searchCtrl,
              onChanged: (_) => setState(() {}),
              style: TextStyle(color: AppTheme.textColor(context), fontSize: 14),
              decoration: InputDecoration(
                  hintText: 'Titre, compÃ©tence, catÃ©gorieâ€¦',
                  hintStyle: TextStyle(color: AppTheme.textMutedColor(context), fontSize: 13),
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 11)),
            )),
          ]),
        ),
      ),
      // CatÃ©gories
      Container(
        height: 48,
        color: dark ? AppTheme.dbgWhite : AppTheme.bgWhite,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          children: _categories.map((c) {
            final sel = _category == c;
            return GestureDetector(
              onTap: () => setState(() => _category = c),
              child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                  decoration: BoxDecoration(
                    color: sel ? AppTheme.text : (dark ? AppTheme.dbgCard : AppTheme.bgCard),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: sel ? AppTheme.text : AppTheme.borderColor(context)),
                  ),
                  child: Text(c,
                      style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: sel ? Colors.white : AppTheme.textMutedColor(context)))),
            );
          }).toList(),
        ),
      ),
      Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
          child: Row(children: [
            Text('${filtered.length} offre${filtered.length > 1 ? 's' : ''}',
                style: TextStyle(
                    fontWeight: FontWeight.w700, fontSize: 14, color: AppTheme.textColor(context))),
          ])),
      Expanded(
          child: filtered.isEmpty
              ? const EmptyState(
                  icon: Icons.work_off_outlined,
                  title: 'Aucune offre',
                  subtitle: 'Aucune offre publiÃ©e ne correspond Ã  votre recherche.')
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    itemCount: filtered.length,
                    itemBuilder: (_, i) => _card(context, filtered[i]),
                  ))),
    ]);
  }

  Widget _card(BuildContext ctx, Map<String, dynamic> o) {
    final category = (o['category'] as String?) ?? '';
    final deadline = o['application_deadline'] as String?;
    return GestureDetector(
      onTap: () async {
        await Navigator.push(ctx, MaterialPageRoute(builder: (_) => JobDetailScreen(offer: o)));
        if (mounted) _load();
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        child: IPCard(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                        color: AppTheme.primaryLight, borderRadius: BorderRadius.circular(10)),
                    child: const Icon(Icons.work_outline, color: AppTheme.primary, size: 22)),
                const SizedBox(width: 12),
                Expanded(
                    child: Text(o['title'] as String,
                        style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14.5,
                            color: AppTheme.textColor(ctx)))),
                Text('${o['budget']} MAD',
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 13, color: AppTheme.primary)),
              ]),
              const SizedBox(height: 8),
              Text(o['description'] as String,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: AppTheme.textMutedColor(ctx), height: 1.4)),
              const SizedBox(height: 10),
              Wrap(spacing: 14, runSpacing: 6, children: [
                if (category.isNotEmpty) _meta(ctx, Icons.sell_outlined, category),
                _meta(ctx, Icons.timer_outlined, '${o['delivery_days']} jours'),
                if (deadline != null) _meta(ctx, Icons.event_outlined, 'Avant le ${shortDate(deadline)}'),
              ]),
            ])),
      ),
    );
  }

  Widget _meta(BuildContext ctx, IconData icon, String text) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 13, color: AppTheme.textMutedColor(ctx)),
        const SizedBox(width: 3),
        Text(text, style: TextStyle(fontSize: 12, color: AppTheme.textMutedColor(ctx))),
      ]);
}



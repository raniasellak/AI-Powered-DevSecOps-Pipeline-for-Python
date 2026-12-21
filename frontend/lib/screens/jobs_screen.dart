import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/missions_api.dart';
import '../theme/app_theme.dart';
import '../widgets/ip_widgets.dart';
import 'job_detail_screen.dart';
import 'login_screen.dart';

/// Offres publiées (GET /offers), avec recherche et filtres appliqués par
/// l'API : texte (titre ou description), catégorie, budget minimum et
/// maximum. Résultats par pages de [_pageSize], bouton « Charger plus ».
class JobsScreen extends StatefulWidget {
  const JobsScreen({super.key});
  @override
  State<JobsScreen> createState() => _JobsScreenState();
}

class _JobsScreenState extends State<JobsScreen> {
  static const _pageSize = 20;
  static const _all = 'Toutes';
  // Mêmes règles que l'API : montant positif, au plus 2 décimales
  static final _amountPattern = RegExp(r'^\d{1,8}(\.\d{1,2})?$');

  final _searchCtrl = TextEditingController();
  Timer? _debounce;
  List<Map<String, dynamic>> _offers = [];
  // Catégories vues dans les résultats : la liste des pastilles ne rétrécit
  // pas quand un filtre est actif.
  final Set<String> _knownCategories = {};
  String _category = _all;
  String? _budgetMin;
  String? _budgetMax;
  bool _firstLoad = true;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  bool _needsLogin = false;
  String? _error;
  int _requestId = 0;

  bool get _hasFilters =>
      _searchCtrl.text.trim().isNotEmpty ||
      _category != _all ||
      _budgetMin != null ||
      _budgetMax != null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _fetch(int offset) => MissionsApi.listOffers(
        q: _searchCtrl.text.trim(),
        category: _category == _all ? null : _category,
        budgetMin: _budgetMin,
        budgetMax: _budgetMax,
        limit: _pageSize,
        offset: offset,
      );

  /// Recharge la première page avec les filtres courants.
  Future<void> _load() async {
    final id = ++_requestId;
    setState(() { _loading = true; _error = null; _needsLogin = false; });
    try {
      final offers = await _fetch(0);
      // Une réponse plus ancienne que la dernière recherche est ignorée.
      if (!mounted || id != _requestId) return;
      setState(() {
        _offers = offers;
        _hasMore = offers.length == _pageSize;
        _knownCategories.addAll(_categoriesOf(offers));
      });
    } on NotLoggedInException {
      if (mounted && id == _requestId) setState(() => _needsLogin = true);
    } catch (e) {
      if (mounted && id == _requestId) setState(() => _error = e.toString());
    } finally {
      if (mounted && id == _requestId) {
        setState(() { _loading = false; _firstLoad = false; });
      }
    }
  }

  Future<void> _loadMore() async {
    final id = _requestId;
    setState(() => _loadingMore = true);
    try {
      final more = await _fetch(_offers.length);
      if (!mounted || id != _requestId) return;
      setState(() {
        _offers = [..._offers, ...more];
        _hasMore = more.length == _pageSize;
        _knownCategories.addAll(_categoriesOf(more));
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppTheme.accent, content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  static Iterable<String> _categoriesOf(List<Map<String, dynamic>> offers) => offers
      .map((o) => (o['category'] as String?) ?? '')
      .where((c) => c.isNotEmpty);

  List<String> get _categories {
    final cats = {..._knownCategories, if (_category != _all) _category}.toList()..sort();
    return [_all, ...cats];
  }

  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _load);
    setState(() {}); // affiche ou masque le bouton d'effacement
  }

  void _clearFilters() {
    _debounce?.cancel();
    _searchCtrl.clear();
    setState(() { _category = _all; _budgetMin = null; _budgetMax = null; });
    _load();
  }

  String get _budgetLabel {
    if (_budgetMin != null && _budgetMax != null) return '$_budgetMin – $_budgetMax MAD';
    if (_budgetMin != null) return '≥ $_budgetMin MAD';
    if (_budgetMax != null) return '≤ $_budgetMax MAD';
    return 'Budget';
  }

  Future<void> _editBudget() async {
    final minCtrl = TextEditingController(text: _budgetMin ?? '');
    final maxCtrl = TextEditingController(text: _budgetMax ?? '');
    final formKey = GlobalKey<FormState>();
    String? check(String? v) {
      final s = (v ?? '').trim();
      if (s.isEmpty) return null;
      return _amountPattern.hasMatch(s) ? null : 'Montant invalide (ex. 1500).';
    }

    final result = await showModalBottomSheet<List<String?>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surface(context),
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Form(
          key: formKey,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Budget (MAD)',
                style: TextStyle(
                    fontWeight: FontWeight.w800, fontSize: 16, color: AppTheme.textColor(ctx))),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                child: IPTextField(
                  controller: minCtrl,
                  label: 'Minimum',
                  icon: Icons.south_east,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                  validator: check,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: IPTextField(
                  controller: maxCtrl,
                  label: 'Maximum',
                  icon: Icons.north_east,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                  validator: (v) {
                    final err = check(v);
                    if (err != null) return err;
                    final lo = double.tryParse(minCtrl.text.trim());
                    final hi = double.tryParse((v ?? '').trim());
                    if (lo != null && hi != null && hi < lo) return 'Inférieur au minimum.';
                    return null;
                  },
                ),
              ),
            ]),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(ctx, <String?>[null, null]),
                  child: const Text('Effacer'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: () {
                    if (!formKey.currentState!.validate()) return;
                    String? val(TextEditingController c) =>
                        c.text.trim().isEmpty ? null : c.text.trim();
                    Navigator.pop(ctx, <String?>[val(minCtrl), val(maxCtrl)]);
                  },
                  child: const Text('Appliquer'),
                ),
              ),
            ]),
          ]),
        ),
      ),
    );
    // Contrôleurs non libérés ici : la feuille peut encore s'en servir pendant
    // son animation de fermeture.
    if (result == null || !mounted) return; // feuille fermée sans choix
    setState(() { _budgetMin = result[0]; _budgetMax = result[1]; });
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
    if (_firstLoad && _loading) return const Center(child: CircularProgressIndicator());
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
    final muted = AppTheme.textMutedColor(context);
    final budgetActive = _budgetMin != null || _budgetMax != null;
    return Column(children: [
      // Recherche + budget
      Container(
        color: dark ? AppTheme.dbgWhite : AppTheme.bgWhite,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Row(children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                  color: dark ? AppTheme.dbgCard : AppTheme.bgCard,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.borderColor(context))),
              child: Row(children: [
                const SizedBox(width: 12),
                Icon(Icons.search, color: muted, size: 18),
                const SizedBox(width: 8),
                Expanded(
                    child: TextField(
                  controller: _searchCtrl,
                  onChanged: _onSearchChanged,
                  onSubmitted: (_) { _debounce?.cancel(); _load(); },
                  textInputAction: TextInputAction.search,
                  maxLength: 100,
                  style: TextStyle(color: AppTheme.textColor(context), fontSize: 14),
                  decoration: InputDecoration(
                      hintText: 'Titre, compétence, mot-clé…',
                      hintStyle: TextStyle(color: muted, fontSize: 13),
                      border: InputBorder.none,
                      counterText: '',
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 11)),
                )),
                if (_searchCtrl.text.isNotEmpty)
                  IconButton(
                    tooltip: 'Effacer la recherche',
                    icon: Icon(Icons.close, size: 18, color: muted),
                    onPressed: () { _searchCtrl.clear(); _onSearchChanged(''); },
                  ),
              ]),
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton.icon(
            onPressed: _editBudget,
            style: OutlinedButton.styleFrom(
              foregroundColor: budgetActive ? AppTheme.primary : muted,
              side: BorderSide(color: budgetActive ? AppTheme.primary : AppTheme.borderColor(context)),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            ),
            icon: const Icon(Icons.tune, size: 18),
            label: Text(_budgetLabel, style: const TextStyle(fontSize: 12.5)),
          ),
        ]),
      ),
      // Catégories
      Container(
        height: 48,
        color: dark ? AppTheme.dbgWhite : AppTheme.bgWhite,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          children: _categories.map((c) {
            final sel = _category == c;
            return GestureDetector(
              onTap: () {
                if (sel) return;
                setState(() => _category = c);
                _load();
              },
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
                          color: sel ? Colors.white : muted))),
            );
          }).toList(),
        ),
      ),
      Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
          child: Row(children: [
            Text(
                '${_offers.length}${_hasMore ? '+' : ''} offre${_offers.length > 1 ? 's' : ''}',
                style: TextStyle(
                    fontWeight: FontWeight.w700, fontSize: 14, color: AppTheme.textColor(context))),
            if (_loading && !_firstLoad) ...[
              const SizedBox(width: 10),
              const SizedBox(
                  width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
            ],
            const Spacer(),
            if (_hasFilters)
              TextButton(onPressed: _clearFilters, child: const Text('Effacer les filtres')),
          ])),
      Expanded(child: _results(context)),
    ]);
  }

  Widget _results(BuildContext context) {
    if (_error != null) {
      return EmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'Chargement impossible',
        subtitle: _error!,
        actionLabel: 'Réessayer',
        onAction: _load,
      );
    }
    if (_offers.isEmpty && !_loading) {
      return EmptyState(
        icon: Icons.work_off_outlined,
        title: 'Aucune offre',
        subtitle: _hasFilters
            ? 'Aucune offre publiée ne correspond à votre recherche.'
            : 'Aucune offre publiée pour le moment.',
        actionLabel: _hasFilters ? 'Effacer les filtres' : null,
        onAction: _hasFilters ? _clearFilters : null,
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        itemCount: _offers.length + (_hasMore ? 1 : 0),
        itemBuilder: (_, i) {
          if (i < _offers.length) return _card(context, _offers[i]);
          return Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Center(
              child: _loadingMore
                  ? const CircularProgressIndicator()
                  : OutlinedButton.icon(
                      onPressed: _loadMore,
                      icon: const Icon(Icons.expand_more, size: 18),
                      label: const Text('Charger plus'),
                    ),
            ),
          );
        },
      ),
    );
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



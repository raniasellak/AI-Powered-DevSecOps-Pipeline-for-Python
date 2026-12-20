import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/ip_widgets.dart';
import 'freelancer_profile_screen.dart';

/// Écran Freelances — données réelles depuis GET /auth/freelancers
class FreelancersScreen extends StatefulWidget {
  const FreelancersScreen({super.key});
  @override
  State<FreelancersScreen> createState() => _FreelancersScreenState();
}

class _FreelancersScreenState extends State<FreelancersScreen> {
  final _search = TextEditingController();
  String _selected = 'Tous';
  List<Map<String, dynamic>> _all = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({String? q}) async {
    setState(() { _loading = true; _error = null; });
    try {
      final data = await ApiService.getFreelancers(q: q);
      if (!mounted) return;
      setState(() {
        _all = data.cast<Map<String, dynamic>>();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString().replaceFirst('Exception: ', ''); _loading = false; });
    }
  }

  List<String> get _categories {
    final cats = _all
        .map((f) => (f['skills'] as String? ?? '').split(',').first.trim())
        .where((c) => c.isNotEmpty)
        .toSet()
        .toList()..sort();
    return ['Tous', ...cats];
  }

  List<Map<String, dynamic>> get _filtered {
    return _all.where((f) {
      final name  = (f['display_name'] as String? ?? f['email'] as String? ?? '').toLowerCase();
      final bio   = (f['bio'] as String? ?? '').toLowerCase();
      final skill = (f['skills'] as String? ?? '').toLowerCase();
      final loc   = (f['location'] as String? ?? '').toLowerCase();
      final q     = _search.text.toLowerCase();
      final matchQ = q.isEmpty || name.contains(q) || bio.contains(q) || skill.contains(q) || loc.contains(q);
      final matchCat = _selected == 'Tous' || skill.contains(_selected.toLowerCase());
      return matchQ && matchCat;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final filtered = _filtered;

    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg(context),
      appBar: AppBar(
        backgroundColor: AppTheme.surface(context),
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        title: Text('Freelances', style: TextStyle(fontWeight: FontWeight.w800, color: AppTheme.textColor(context))),
        actions: [
          IconButton(
            icon: Icon(Icons.refresh, color: AppTheme.textMutedColor(context)),
            onPressed: () => _load(q: _search.text.isEmpty ? null : _search.text),
          ),
          const ThemeToggleBtn(),
          const SizedBox(width: 8),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: AppTheme.borderColor(context)),
        ),
      ),
      body: Column(children: [
        // Barre de recherche
        Container(
          color: AppTheme.surface(context),
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: AppTheme.cardBg(context),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.borderColor(context)),
                ),
                child: Row(children: [
                  const SizedBox(width: 12),
                  Icon(Icons.search, color: AppTheme.textMutedColor(context), size: 18),
                  const SizedBox(width: 8),
                  Expanded(child: TextField(
                    controller: _search,
                    onSubmitted: (v) => _load(q: v.isEmpty ? null : v),
                    onChanged: (v) { if (v.isEmpty) _load(); },
                    style: TextStyle(color: AppTheme.textColor(context), fontSize: 14),
                    decoration: InputDecoration(
                      hintText: 'Nom, compétence, ville…',
                      hintStyle: TextStyle(color: AppTheme.textMutedColor(context), fontSize: 13),
                      border: InputBorder.none, isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 11),
                    ),
                  )),
                  if (_search.text.isNotEmpty)
                    GestureDetector(
                      onTap: () { _search.clear(); _load(); },
                      child: Padding(padding: const EdgeInsets.all(10),
                          child: Icon(Icons.close, size: 16, color: AppTheme.textMutedColor(context))),
                    ),
                ]),
              ),
            ),
          ]),
        ),
        // Filtres catégories
        if (_categories.length > 1)
          Container(
            height: 48,
            color: AppTheme.surface(context),
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              itemCount: _categories.length,
              itemBuilder: (_, i) {
                final cat = _categories[i];
                final sel = _selected == cat;
                return GestureDetector(
                  onTap: () => setState(() => _selected = cat),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    margin: const EdgeInsets.only(right: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                    decoration: BoxDecoration(
                      color: sel ? AppTheme.textColor(context) : AppTheme.cardBg(context),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: sel ? AppTheme.textColor(context) : AppTheme.borderColor(context)),
                    ),
                    child: Text(cat, style: TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w600,
                      color: sel ? Colors.white : AppTheme.textMutedColor(context),
                    )),
                  ),
                );
              },
            ),
          ),
        // Contenu
        Expanded(child: _buildBody(filtered)),
      ]),
    );
  }

  Widget _buildBody(List<Map<String, dynamic>> items) {
    if (_loading) return const Center(child: CircularProgressIndicator(color: AppTheme.primary));
    if (_error != null) return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.error_outline, color: AppTheme.accent, size: 40),
        const SizedBox(height: 10),
        Text(_error!, style: const TextStyle(color: AppTheme.accent)),
        const SizedBox(height: 14),
        IPButton(onPressed: _load, height: 40,
            child: const Text('Réessayer', style: TextStyle(color: Colors.white))),
      ]),
    );
    if (items.isEmpty) return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.people_outline, color: AppTheme.textMuted, size: 48),
        const SizedBox(height: 10),
        Text(
          _all.isEmpty
            ? 'Aucun freelance inscrit pour le moment.\nCréez un compte freelance pour apparaître ici !'
            : 'Aucun résultat pour cette recherche.',
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppTheme.textMuted, height: 1.5),
        ),
      ]),
    );

    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: MediaQuery.of(context).size.width > 900 ? 3
            : MediaQuery.of(context).size.width > 600 ? 2 : 1,
        crossAxisSpacing: 12, mainAxisSpacing: 12, childAspectRatio: 1.5,
      ),
      itemCount: items.length,
      itemBuilder: (_, i) => _buildCard(items[i]),
    );
  }

  Widget _buildCard(Map<String, dynamic> u) {
    final rawEmail = u['email'] as String?;
    final name    = (u['display_name'] as String?)?.isNotEmpty == true
        ? u['display_name'] as String
        : (rawEmail != null && rawEmail.contains('@')
            ? rawEmail.split('@').first
            : 'Freelance');
    final title   = u['bio'] as String? ?? u['role'] as String? ?? 'Freelance';
    final avatar  = u['avatar_url'] as String? ?? '';
    final skills  = (u['skills'] as String? ?? '').split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).take(3).toList();
    final loc     = u['location'] as String? ?? '';
    final rate    = u['hourly_rate'] as String? ?? '';

    return GestureDetector(
      onTap: () => Navigator.push(context, MaterialPageRoute(
        builder: (_) => FreelancerProfileScreen(fl: {
          'name': name,
          'title': title.length > 50 ? '${title.substring(0, 47)}…' : title,
          'photo': avatar,
          'rating': 5.0,
          'reviews': 0,
          'rate': rate.isNotEmpty ? rate : '—',
          'cat': skills.isNotEmpty ? skills.first : '',
          'location': loc.isNotEmpty ? loc : '—',
          'skills': skills.isNotEmpty ? skills : [u['role'] as String? ?? 'Freelance'],
          'badge': 'Inscrit',
          'bio': u['bio'] as String? ?? '',
          'email': u['email'] as String? ?? '',
        }),
      )),
      child: IPCard(padding: const EdgeInsets.all(14), borderRadius: 14, child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            avatar.isNotEmpty
                ? CircleAvatar(radius: 21, backgroundImage: NetworkImage(avatar),
                    onBackgroundImageError: (_, __) {})
                : CircleAvatar(radius: 21, backgroundColor: AppTheme.primary,
                    child: Text(name.substring(0, 1).toUpperCase(),
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: AppTheme.textColor(context)),
                  maxLines: 1, overflow: TextOverflow.ellipsis),
              Text(title, style: TextStyle(fontSize: 11, color: AppTheme.textMutedColor(context)),
                  maxLines: 1, overflow: TextOverflow.ellipsis),
            ])),
            if (rate.isNotEmpty)
              Text(rate, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppTheme.primary)),
          ]),
          const SizedBox(height: 6),
          if (loc.isNotEmpty)
            Row(children: [
              Icon(Icons.location_on, size: 11, color: AppTheme.textMutedColor(context)),
              const SizedBox(width: 3),
              Text(loc, style: TextStyle(fontSize: 11, color: AppTheme.textMutedColor(context))),
            ]),
          const SizedBox(height: 6),
          if (skills.isNotEmpty)
            Wrap(spacing: 4, runSpacing: 4, children: skills.map((s) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(color: AppTheme.primaryLight, borderRadius: BorderRadius.circular(10)),
              child: Text(s, style: const TextStyle(fontSize: 10, color: AppTheme.primary, fontWeight: FontWeight.w600)),
            )).toList()),
          const Spacer(),
          Row(children: [
            const Icon(Icons.verified_outlined, size: 13, color: AppTheme.success),
            const SizedBox(width: 4),
            Text('Inscrit sur InvoicePay',
                style: TextStyle(fontSize: 10, color: AppTheme.textMutedColor(context))),
          ]),
        ],
      )),
    );
  }
}

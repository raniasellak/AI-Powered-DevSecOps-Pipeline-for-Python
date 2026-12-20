import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../widgets/ip_widgets.dart';
import 'freelancer_profile_screen.dart';

class FreelancersScreen extends StatefulWidget {
  const FreelancersScreen({super.key});
  @override State<FreelancersScreen> createState() => _FreelancersScreenState();
}

class _FreelancersScreenState extends State<FreelancersScreen> {
  String _selected = 'All';
  final _search = TextEditingController();

  final _categories = ['All','Design','Architecture','Tech','Photography','Writing','Business','Education'];

  final _all = [
    _FL('Sofia Benali','Architecte d\'Intérieur','https://images.unsplash.com/photo-1573496359142-b8d87734a5a2?w=100&h=100&fit=crop&crop=face',4.9,127,'\$85/h','Architecture','Marrakech 🇲🇦',['AutoCAD','SketchUp','3ds Max'],'Available'),
    _FL('Thomas Durand','Développeur Full-Stack','https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=100&h=100&fit=crop&crop=face',4.8,203,'\$95/h','Tech','Paris 🇫🇷',['React','FastAPI','PostgreSQL'],'Top Rated'),
    _FL('Amina Khaldi','Designer UX/UI','https://images.unsplash.com/photo-1619895862022-09114b41f16f?w=100&h=100&fit=crop&crop=face',5.0,89,'\$70/h','Design','Casablanca 🇲🇦',['Figma','Adobe XD','Prototyping'],'Pro'),
    _FL('Lucas Martin','Photographe Commercial','https://images.unsplash.com/photo-1500648767791-00dcc994a43e?w=100&h=100&fit=crop&crop=face',4.7,156,'\$60/h','Photography','Lyon 🇫🇷',['Studio','Fashion','Product'],'Available'),
    _FL('Nadia Osei','Consultante Business','https://images.unsplash.com/photo-1573497019940-1c28c88b4f3e?w=100&h=100&fit=crop&crop=face',4.9,312,'\$120/h','Business','Dubai 🇦🇪',['Strategy','Finance','M&A'],'Top Rated'),
    _FL('Karim Tazi','Rédacteur SEO','https://images.unsplash.com/photo-1472099645785-5658abf4ff4e?w=100&h=100&fit=crop&crop=face',4.6,88,'\$45/h','Writing','Rabat 🇲🇦',['SEO','Copywriting','Content'],'Available'),
    _FL('Marie Chen','Professeure de Design','https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=100&h=100&fit=crop&crop=face',5.0,44,'\$55/h','Education','Montréal 🇨🇦',['Adobe CC','Branding','Typography'],'Pro'),
    _FL('Omar Diallo','Ingénieur Civil','https://images.unsplash.com/photo-1506794778202-cad84cf45f1d?w=100&h=100&fit=crop&crop=face',4.8,67,'\$90/h','Architecture','Dakar 🇸🇳',['BIM','Structure','Infra'],'Available'),
  ];

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final filtered = _all.where((f) =>
      (_selected == 'All' || f.cat == _selected) &&
      (_search.text.isEmpty || f.name.toLowerCase().contains(_search.text.toLowerCase()) || f.title.toLowerCase().contains(_search.text.toLowerCase()))
    ).toList();

    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg(context),
      appBar: _appBar(context, dark),
      body: Column(children: [
        _buildDemoBanner(context),
        _buildSearch(context, dark),
        _buildCategoryFilter(context, dark),
        Expanded(child: filtered.isEmpty
            ? const EmptyState(icon: Icons.search_off, title: 'No freelancers found',
                subtitle: 'Try adjusting your search or filters')
            : GridView.builder(
                padding: const EdgeInsets.all(16),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: MediaQuery.of(context).size.width > 900 ? 3 : MediaQuery.of(context).size.width > 600 ? 2 : 1,
                  crossAxisSpacing: 12, mainAxisSpacing: 12, childAspectRatio: 1.6,
                ),
                itemCount: filtered.length,
                itemBuilder: (_, i) => _buildCard(context, filtered[i]),
              )),
      ]),
    );
  }

  PreferredSizeWidget _appBar(BuildContext ctx, bool dark) => AppBar(
    backgroundColor: dark ? AppTheme.dbgWhite : AppTheme.bgWhite,
    leading: IconButton(icon: Icon(Icons.arrow_back, color: AppTheme.textColor(ctx)),
        onPressed: () => Navigator.pop(ctx)),
    title: Text('Explore Freelancers', style: TextStyle(fontWeight: FontWeight.w800, color: AppTheme.textColor(ctx))),
    actions: [const ThemeToggleBtn(), const SizedBox(width: 16)],
    bottom: PreferredSize(preferredSize: const Size.fromHeight(1),
        child: Divider(height: 1, color: AppTheme.borderColor(ctx))),
  );

  Widget _buildDemoBanner(BuildContext ctx) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    color: AppTheme.warning.withValues(alpha: 0.12),
    child: Row(children: [
      Icon(Icons.info_outline, size: 16, color: AppTheme.warning),
      const SizedBox(width: 8),
      Expanded(child: Text(
        'Vitrine de démonstration — profils illustratifs, non connectés à l\'API.',
        style: TextStyle(fontSize: 11.5, color: AppTheme.warning, fontWeight: FontWeight.w600),
      )),
    ]),
  );

  Widget _buildSearch(BuildContext ctx, bool dark) => Container(
    color: dark ? AppTheme.dbgWhite : AppTheme.bgWhite,
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
    child: Row(children: [
      Expanded(child: Container(
        decoration: BoxDecoration(
          color: dark ? AppTheme.dbgCard : AppTheme.bgCard,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppTheme.borderColor(ctx)),
        ),
        child: Row(children: [
          const SizedBox(width: 12),
          Icon(Icons.search, color: AppTheme.textMutedColor(ctx), size: 18),
          const SizedBox(width: 8),
          Expanded(child: TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            style: TextStyle(color: AppTheme.textColor(ctx), fontSize: 14),
            decoration: InputDecoration(
              hintText: 'Search freelancers, skills...',
              hintStyle: TextStyle(color: AppTheme.textMutedColor(ctx), fontSize: 13),
              border: InputBorder.none, isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 11),
            ),
          )),
          if (_search.text.isNotEmpty)
            GestureDetector(onTap: () { _search.clear(); setState(() {}); },
              child: Padding(padding: const EdgeInsets.all(10),
                child: Icon(Icons.close, size: 16, color: AppTheme.textMutedColor(ctx)))),
        ]),
      )),
    ]),
  );

  Widget _buildCategoryFilter(BuildContext ctx, bool dark) => Container(
    height: 48,
    color: dark ? AppTheme.dbgWhite : AppTheme.bgWhite,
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
              color: sel ? AppTheme.text : (dark ? AppTheme.dbgCard : AppTheme.bgCard),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: sel ? AppTheme.text : AppTheme.borderColor(ctx)),
            ),
            child: Text(cat, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600,
                color: sel ? Colors.white : AppTheme.textMutedColor(ctx))),
          ),
        );
      },
    ),
  );

  Widget _buildCard(BuildContext ctx, _FL f) {
    return GestureDetector(
      onTap: () => Navigator.push(ctx, MaterialPageRoute(builder: (_) => FreelancerProfileScreen(fl: f.toMap()))),
      child: IPCard(padding: const EdgeInsets.all(14), borderRadius: 14, child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            IPAvatar(imageUrl: f.photo, name: f.name, size: 42),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(f.name, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: AppTheme.textColor(ctx))),
              Text(f.title, style: TextStyle(fontSize: 11, color: AppTheme.textMutedColor(ctx))),
            ])),
            Container(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: f.badge == 'Top Rated' ? AppTheme.warning.withValues(alpha: 0.1)
                    : f.badge == 'Pro' ? AppTheme.primaryLight : AppTheme.success.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(f.badge, style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700,
                  color: f.badge == 'Top Rated' ? AppTheme.warning : f.badge == 'Pro' ? AppTheme.primary : AppTheme.success))),
          ]),
          const SizedBox(height: 8),
          Text(f.location, style: TextStyle(fontSize: 11, color: AppTheme.textMutedColor(ctx))),
          const SizedBox(height: 6),
          Wrap(spacing: 4, children: f.skills.take(2).map((s) => Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(color: AppTheme.primaryLight, borderRadius: BorderRadius.circular(10)),
            child: Text(s, style: const TextStyle(fontSize: 10, color: AppTheme.primary, fontWeight: FontWeight.w600)),
          )).toList()),
          const Spacer(),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Row(children: [
              const Icon(Icons.star_rounded, color: Color(0xFFF59E0B), size: 14),
              const SizedBox(width: 3),
              Text('${f.rating} (${f.reviews})', style: TextStyle(fontSize: 11, color: AppTheme.textMutedColor(ctx))),
            ]),
            Text(f.rate, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppTheme.primary)),
          ]),
        ],
      )),
    );
  }
}

class _FL {
  final String name, title, photo, rate, cat, location, badge;
  final double rating;
  final int reviews;
  final List<String> skills;
  const _FL(this.name, this.title, this.photo, this.rating, this.reviews,
      this.rate, this.cat, this.location, this.skills, this.badge);
  Map<String, dynamic> toMap() => {
    'name': name, 'title': title, 'photo': photo, 'rating': rating,
    'reviews': reviews, 'rate': rate, 'cat': cat, 'location': location,
    'skills': skills, 'badge': badge,
  };
}

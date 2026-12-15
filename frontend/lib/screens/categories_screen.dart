import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../widgets/ip_widgets.dart';
import 'freelancers_screen.dart';

class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});

  static const _cats = [
    _Cat('Design & Art', Icons.palette_outlined, '2,400 talents',
        'https://images.unsplash.com/photo-1561070791-2526d30994b5?w=400&h=240&fit=crop&q=80',
        'Graphic design, illustration, branding, UI/UX, motion design'),
    _Cat('Photo & Video', Icons.camera_alt_outlined, '1,900 talents',
        'https://images.unsplash.com/photo-1452587925148-ce544e77e70d?w=400&h=240&fit=crop&q=80',
        'Photography, videography, editing, drone, studio'),
    _Cat('Architecture', Icons.architecture, '1,800 talents',
        'https://images.unsplash.com/photo-1503387762-592deb58ef4e?w=400&h=240&fit=crop&q=80',
        'Architecture, interior design, 3D visualization, BIM'),
    _Cat('Writing & Translation', Icons.edit_note, '3,100 talents',
        'https://images.unsplash.com/photo-1455390582262-044cdead277a?w=400&h=240&fit=crop&q=80',
        'Copywriting, SEO, translation, editing, content strategy'),
    _Cat('Marketing & Growth', Icons.trending_up, '2,900 talents',
        'https://images.unsplash.com/photo-1460925895917-afdab827c52f?w=400&h=240&fit=crop&q=80',
        'Digital marketing, SEO, social media, ads, analytics'),
    _Cat('Tech & Development', Icons.code, '5,200 talents',
        'https://images.unsplash.com/photo-1555066931-4365d14bab8c?w=400&h=240&fit=crop&q=80',
        'Web dev, mobile apps, cybersecurity, data, cloud'),
    _Cat('Business & Finance', Icons.business_center_outlined, '2,100 talents',
        'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=400&h=240&fit=crop&q=80',
        'Consulting, accounting, finance, strategy, project management'),
    _Cat('Education', Icons.school_outlined, '1,500 talents',
        'https://images.unsplash.com/photo-1503676260728-1c00da094a0b?w=400&h=240&fit=crop&q=80',
        'Tutoring, training, e-learning, coaching, academic consulting'),
    _Cat('Crafts & Creative Arts', Icons.brush_outlined, '980 talents',
        'https://images.unsplash.com/photo-1513364776144-60967b0f800f?w=400&h=240&fit=crop&q=80',
        'Fashion design, ceramics, jewellery, textile, fine arts'),
    _Cat('Legal & Finance', Icons.gavel_outlined, '1,200 talents',
        'https://images.unsplash.com/photo-1589829545856-d10d557cf95f?w=400&h=240&fit=crop&q=80',
        'Legal consulting, contracts, compliance, tax, audit'),
  ];

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg(context),
      appBar: AppBar(
        backgroundColor: dark ? AppTheme.dbgWhite : AppTheme.bgWhite,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: AppTheme.textColor(context)),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text('All Categories',
            style: TextStyle(fontWeight: FontWeight.w800, color: AppTheme.textColor(context))),
        actions: [const ThemeToggleBtn(), const SizedBox(width: 16)],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: AppTheme.borderColor(context)),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // Header
          Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SectionLabel('Explore by Category'),
              const SizedBox(height: 8),
              Text('Built for Every Profession',
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900,
                      color: AppTheme.textColor(context))),
              const SizedBox(height: 6),
              Text('${_cats.length} categories · 24,000+ professionals worldwide',
                  style: TextStyle(fontSize: 14, color: AppTheme.textMutedColor(context))),
            ]),
          ),
          // Grid
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: MediaQuery.of(context).size.width > 900 ? 3
                  : MediaQuery.of(context).size.width > 600 ? 2 : 1,
              crossAxisSpacing: 14, mainAxisSpacing: 14,
              childAspectRatio: 1.5,
            ),
            itemCount: _cats.length,
            itemBuilder: (_, i) => _buildCatCard(context, _cats[i]),
          ),
        ]),
      ),
    );
  }

  Widget _buildCatCard(BuildContext ctx, _Cat cat) {
    return GestureDetector(
      onTap: () => Navigator.push(ctx, MaterialPageRoute(builder: (_) => const FreelancersScreen())),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          boxShadow: AppTheme.shadowSm,
          border: Border.all(color: AppTheme.borderColor(ctx), width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(fit: StackFit.expand, children: [
          // Image
          Image.network(cat.imageUrl, fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(
                color: AppTheme.cardBg(ctx),
                child: Icon(cat.icon, color: AppTheme.primary, size: 40))),
          // Dark overlay
          Container(decoration: BoxDecoration(gradient: LinearGradient(
            begin: Alignment.topCenter, end: Alignment.bottomCenter,
            colors: [Colors.transparent, Colors.black.withValues(alpha: 0.75)]))),
          // Content
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Container(padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8)),
                    child: Icon(cat.icon, color: Colors.white, size: 16)),
                  const SizedBox(width: 8),
                  Text(cat.name, style: const TextStyle(color: Colors.white,
                      fontSize: 14, fontWeight: FontWeight.w800)),
                ]),
                const SizedBox(height: 4),
                Text(cat.subtitle, style: TextStyle(color: Colors.white.withValues(alpha: 0.65),
                    fontSize: 10.5, height: 1.4), maxLines: 2, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 8),
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: AppTheme.primary, borderRadius: BorderRadius.circular(20)),
                    child: Text(cat.count, style: const TextStyle(color: Colors.white,
                        fontSize: 10, fontWeight: FontWeight.w700))),
                  const Icon(Icons.arrow_forward, color: Colors.white70, size: 16),
                ]),
              ],
            ),
          ),
        ]),
      ),
    );
  }
}

class _Cat {
  final String name, count, imageUrl, subtitle;
  final IconData icon;
  const _Cat(this.name, this.icon, this.count, this.imageUrl, this.subtitle);
}

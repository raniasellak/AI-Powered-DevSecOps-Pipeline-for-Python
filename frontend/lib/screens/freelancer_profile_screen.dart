import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../widgets/ip_widgets.dart';
import 'login_screen.dart';

class FreelancerProfileScreen extends StatelessWidget {
  final Map<String, dynamic> fl;
  const FreelancerProfileScreen({super.key, required this.fl});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    // skills peut arriver comme List<String> (données locales) ou String CSV (API)
    final rawSkills = fl['skills'];
    final skills = rawSkills is List
        ? rawSkills.cast<String>()
        : (rawSkills as String? ?? '').split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
    final bio = fl['bio'] as String? ?? '';
    final email = fl['email'] as String? ?? '';
    final portfolio = [
      'https://images.unsplash.com/photo-1561070791-2526d30994b5?w=300&h=200&fit=crop&q=70',
      'https://images.unsplash.com/photo-1503387762-592deb58ef4e?w=300&h=200&fit=crop&q=70',
      'https://images.unsplash.com/photo-1460925895917-afdab827c52f?w=300&h=200&fit=crop&q=70',
    ];
    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg(context),
      body: CustomScrollView(slivers: [
        // Hero
        SliverAppBar(
          expandedHeight: 200,
          pinned: true,
          backgroundColor: dark ? AppTheme.dbgWhite : AppTheme.bgWhite,
          leading: IconButton(icon: Icon(Icons.arrow_back, color: AppTheme.textColor(context)),
              onPressed: () => Navigator.pop(context)),
          actions: [const ThemeToggleBtn(), const SizedBox(width: 16)],
          flexibleSpace: FlexibleSpaceBar(
            background: Stack(fit: StackFit.expand, children: [
              Container(decoration: const BoxDecoration(gradient: AppTheme.darkBgGradient)),
              Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                const SizedBox(height: 40),
                IPAvatar(imageUrl: fl['photo'] as String? ?? '', name: fl['name'] as String? ?? 'F', size: 72),
                const SizedBox(height: 10),
                Text(fl['name'] as String? ?? '', style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                Text(fl['title'] as String? ?? '', style: const TextStyle(color: Colors.white70, fontSize: 13)),
                const SizedBox(height: 6),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  const Icon(Icons.star_rounded, color: Color(0xFFF59E0B), size: 14),
                  const SizedBox(width: 4),
                  Text('${fl['rating']} (${fl['reviews']} reviews)', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                ]),
              ])),
            ]),
          ),
        ),

        SliverPadding(
          padding: const EdgeInsets.all(16),
          sliver: SliverList(delegate: SliverChildListDelegate([
            // Stats
            Row(children: [
              Expanded(child: _statTile(context, fl['rate'] as String? ?? '—', 'Hourly Rate', Icons.attach_money, AppTheme.success)),
              const SizedBox(width: 10),
              Expanded(child: _statTile(context, '${fl['reviews'] ?? 0} missions', 'Réalisées', Icons.check_circle_outline, AppTheme.primary)),
              const SizedBox(width: 10),
              Expanded(child: _statTile(context, fl['location'] as String? ?? '—', 'Localisation', Icons.place_outlined, AppTheme.secondary)),
            ]),
            const SizedBox(height: 20),

            // About — bio réelle si disponible
            IPCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('À propos', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppTheme.textColor(context))),
              const SizedBox(height: 10),
              Text(
                bio.isNotEmpty ? bio : 'Professionnel inscrit sur InvoicePay.',
                style: TextStyle(fontSize: 13.5, color: AppTheme.textMutedColor(context), height: 1.65),
              ),
              if (email.isNotEmpty) ...[
                const SizedBox(height: 8),
                Row(children: [
                  const Icon(Icons.email_outlined, size: 14, color: AppTheme.primary),
                  const SizedBox(width: 6),
                  Text(email, style: const TextStyle(fontSize: 12, color: AppTheme.primary)),
                ]),
              ],
            ])),
            const SizedBox(height: 14),

            // Skills
            IPCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Skills & Expertise', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppTheme.textColor(context))),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: skills.map((s) => Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(color: AppTheme.primaryLight, borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppTheme.primary.withValues(alpha: 0.2))),
                child: Text(s, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppTheme.primary)),
              )).toList()),
            ])),
            const SizedBox(height: 14),

            // Portfolio
            IPCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Portfolio', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppTheme.textColor(context))),
              const SizedBox(height: 12),
              SizedBox(height: 130, child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: portfolio.length,
                itemBuilder: (_, i) => Container(
                  width: 180, margin: EdgeInsets.only(right: i < portfolio.length-1 ? 10 : 0),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(10),
                      boxShadow: AppTheme.shadowSm),
                  clipBehavior: Clip.antiAlias,
                  child: Image.network(portfolio[i], fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(color: AppTheme.primaryLight,
                          child: const Icon(Icons.image_outlined, color: AppTheme.primary, size: 32))),
                ),
              )),
            ])),
            const SizedBox(height: 14),

            // Reviews
            IPCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Client Reviews', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppTheme.textColor(context))),
              const SizedBox(height: 12),
              ..._reviews(context),
            ])),
            const SizedBox(height: 20),

            // CTA
            IPButton(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LoginScreen())),
              height: 52,
              child: const Text('Contact & Hire', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
            ),
            const SizedBox(height: 8),
            IPButton(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LoginScreen())),
              height: 48, outlined: true,
              child: Text('Send Message', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: AppTheme.textColor(context))),
            ),
            const SizedBox(height: 32),
          ])),
        ),
      ]),
    );
  }

  Widget _statTile(BuildContext ctx, String val, String label, IconData icon, Color color) {
    return IPCard(padding: const EdgeInsets.all(12), child: Column(children: [
      Icon(icon, color: color, size: 20),
      const SizedBox(height: 6),
      Text(val, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: AppTheme.textColor(ctx)), textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis),
      Text(label, style: TextStyle(fontSize: 10, color: AppTheme.textMutedColor(ctx))),
    ]));
  }

  List<Widget> _reviews(BuildContext ctx) => [
    _reviewTile(ctx, 'Jean-Pierre L.', 'Exceptional work, very professional and delivered ahead of schedule.', 5.0),
    _reviewTile(ctx, 'Fatima Z.', 'Creative, responsive, and technically skilled. Would hire again!', 4.9),
    _reviewTile(ctx, 'Mark T.', 'Outstanding quality, understood the brief perfectly.', 5.0),
  ];

  Widget _reviewTile(BuildContext ctx, String reviewer, String comment, double rating) {
    return Padding(padding: const EdgeInsets.only(bottom: 14), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(width: 36, height: 36, decoration: BoxDecoration(color: AppTheme.primaryLight, shape: BoxShape.circle),
          child: Center(child: Text(reviewer[0], style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primary)))),
      const SizedBox(width: 10),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(reviewer, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: AppTheme.textColor(ctx))),
          Row(children: List.generate(5, (i) => Icon(Icons.star_rounded, size: 12,
              color: i < rating.round() ? const Color(0xFFF59E0B) : AppTheme.borderColor(ctx)))),
        ]),
        const SizedBox(height: 4),
        Text(comment, style: TextStyle(fontSize: 12, color: AppTheme.textMutedColor(ctx), height: 1.4)),
      ])),
    ]));
  }
}

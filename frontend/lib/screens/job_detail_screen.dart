import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../widgets/ip_widgets.dart';
import 'login_screen.dart';

class JobDetailScreen extends StatelessWidget {
  final Map<String, dynamic> job;
  const JobDetailScreen({super.key, required this.job});

  @override
  Widget build(BuildContext context) {
    final skills = (job['skills'] as List).cast<String>();
    final dark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg(context),
      appBar: AppBar(
        backgroundColor: dark ? AppTheme.dbgWhite : AppTheme.bgWhite,
        leading: IconButton(icon: Icon(Icons.arrow_back, color: AppTheme.textColor(context)),
            onPressed: () => Navigator.pop(context)),
        title: Text('Job Details', style: TextStyle(fontWeight: FontWeight.w700, color: AppTheme.textColor(context))),
        actions: [
          IconButton(icon: Icon(Icons.bookmark_border, color: AppTheme.textColor(context)), onPressed: () {}),
          IconButton(icon: Icon(Icons.share_outlined, color: AppTheme.textColor(context)), onPressed: () {}),
          const ThemeToggleBtn(), const SizedBox(width: 12),
        ],
        bottom: PreferredSize(preferredSize: const Size.fromHeight(1),
            child: Divider(height: 1, color: AppTheme.borderColor(context))),
      ),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        decoration: BoxDecoration(color: dark ? AppTheme.dbgWhite : AppTheme.bgWhite,
            border: Border(top: BorderSide(color: AppTheme.borderColor(context)))),
        child: Row(children: [
          Expanded(child: IPButton(height: 50,
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LoginScreen())),
            child: const Text('Apply Now', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)))),
          const SizedBox(width: 10),
          Container(width: 50, height: 50,
            decoration: BoxDecoration(border: Border.all(color: AppTheme.borderColor(context)),
                borderRadius: BorderRadius.circular(25)),
            child: Icon(Icons.chat_bubble_outline, color: AppTheme.textMutedColor(context), size: 20)),
        ]),
      ),
      body: SingleChildScrollView(padding: const EdgeInsets.all(16), child: Column(children: [
        // Header
        IPCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            ClipRRect(borderRadius: BorderRadius.circular(12),
              child: Image.network(job['logo'] as String, width: 56, height: 56, fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(width: 56, height: 56, color: AppTheme.primaryLight,
                      child: const Icon(Icons.business, color: AppTheme.primary, size: 28)))),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(job['title'] as String, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: AppTheme.textColor(context))),
              const SizedBox(height: 2),
              Text(job['company'] as String, style: TextStyle(fontSize: 13, color: AppTheme.textMutedColor(context))),
            ])),
            Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(gradient: AppTheme.primaryGradient, borderRadius: BorderRadius.circular(20)),
              child: Text(job['salary'] as String, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13))),
          ]),
          const SizedBox(height: 16),
          Wrap(spacing: 10, runSpacing: 8, children: [
            _chip(context, Icons.place_outlined, job['location'] as String),
            _chip(context, Icons.work_outline, job['type'] as String),
            _chip(context, Icons.access_time_outlined, job['posted'] as String),
            _chip(context, Icons.people_outline, '${job['applicants']} applicants'),
          ]),
        ])),
        const SizedBox(height: 14),

        // Description
        IPCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Job Description', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppTheme.textColor(context))),
          const SizedBox(height: 10),
          Text(job['description'] as String, style: TextStyle(fontSize: 13.5, color: AppTheme.textMutedColor(context), height: 1.65)),
          const SizedBox(height: 14),
          Text('What You\'ll Do', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: AppTheme.textColor(context))),
          const SizedBox(height: 8),
          ..._bulletPoints(context, [
            'Lead and mentor a team of junior professionals',
            'Collaborate with cross-functional stakeholders',
            'Deliver high-quality work on time and within budget',
            'Participate in client presentations and reviews',
            'Contribute to company culture and processes',
          ]),
        ])),
        const SizedBox(height: 14),

        // Requirements
        IPCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Requirements', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppTheme.textColor(context))),
          const SizedBox(height: 10),
          ..._bulletPoints(context, [
            '5+ years of professional experience',
            'Strong portfolio showcasing relevant work',
            'Excellent communication and presentation skills',
            'Ability to work in a fast-paced environment',
          ]),
          const SizedBox(height: 14),
          Text('Skills Required', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: AppTheme.textColor(context))),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: skills.map((s) => Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(color: AppTheme.primaryLight, borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppTheme.primary.withValues(alpha: 0.2))),
            child: Text(s, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppTheme.primary)),
          )).toList()),
        ])),
        const SizedBox(height: 14),

        // Benefits
        IPCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Benefits & Perks', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppTheme.textColor(context))),
          const SizedBox(height: 12),
          Wrap(spacing: 10, runSpacing: 10, children: [
            _benefitChip(context, '🏖️', 'Flexible Hours'),
            _benefitChip(context, '🌍', 'Remote Friendly'),
            _benefitChip(context, '📚', 'Learning Budget'),
            _benefitChip(context, '💰', 'Competitive Pay'),
            _benefitChip(context, '🏥', 'Health Insurance'),
            _benefitChip(context, '🤝', 'Great Team'),
          ]),
        ])),
        const SizedBox(height: 20),
      ])),
    );
  }

  Widget _chip(BuildContext ctx, IconData icon, String label) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(color: AppTheme.cardBg(ctx), borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.borderColor(ctx))),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 13, color: AppTheme.textMutedColor(ctx)),
      const SizedBox(width: 5),
      Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppTheme.textMutedColor(ctx))),
    ]),
  );

  Widget _benefitChip(BuildContext ctx, String emoji, String label) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(color: AppTheme.cardBg(ctx), borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.borderColor(ctx))),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Text(emoji, style: const TextStyle(fontSize: 14)),
      const SizedBox(width: 6),
      Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.textColor(ctx))),
    ]),
  );

  List<Widget> _bulletPoints(BuildContext ctx, List<String> items) => items.map((item) =>
    Padding(padding: const EdgeInsets.only(bottom: 8), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(margin: const EdgeInsets.only(top: 6), width: 6, height: 6,
          decoration: const BoxDecoration(color: AppTheme.primary, shape: BoxShape.circle)),
      const SizedBox(width: 10),
      Expanded(child: Text(item, style: TextStyle(fontSize: 13.5, color: AppTheme.textMutedColor(ctx), height: 1.5))),
    ]))
  ).toList();
}

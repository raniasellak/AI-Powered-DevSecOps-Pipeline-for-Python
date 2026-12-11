import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../widgets/ip_widgets.dart';
import 'job_detail_screen.dart';
import 'login_screen.dart';

class JobsScreen extends StatefulWidget {
  const JobsScreen({super.key});
  @override State<JobsScreen> createState() => _JobsScreenState();
}

class _JobsScreenState extends State<JobsScreen> {
  String _filter = 'All';
  final _searchCtrl = TextEditingController();

  final _filters = ['All', 'Full-time', 'Part-time', 'Freelance', 'Remote'];

  final _jobs = [
    _Job('Senior UX/UI Designer', 'TechCorp Digital', '\$80-120/h', 'Remote', 'Design',
        'We are looking for a Senior UX/UI Designer to lead our product design team.',
        ['Figma', 'User Research', 'Prototyping'], '2 days ago', 'Full-time',
        'https://images.unsplash.com/photo-1561070791-2526d30994b5?w=60&h=60&fit=crop&q=70', 15),
    _Job('Architecte Principal', 'BuildMax Group', '\$90-130/h', 'Paris, FR', 'Architecture',
        'Join our prestigious architecture firm working on landmark projects across Europe.',
        ['AutoCAD', 'BIM', 'Project Management'], '1 day ago', 'Full-time',
        'https://images.unsplash.com/photo-1503387762-592deb58ef4e?w=60&h=60&fit=crop&q=70', 8),
    _Job('Full-Stack Developer', 'StartupX', '\$70-100/h', 'Remote', 'Tech',
        'Build scalable web applications using modern tech stack in an agile environment.',
        ['React', 'Node.js', 'PostgreSQL'], '3 hours ago', 'Freelance',
        'https://images.unsplash.com/photo-1555066931-4365d14bab8c?w=60&h=60&fit=crop&q=70', 42),
    _Job('Photographe Produit', 'LuxBrands', '\$50-80/h', 'Casablanca, MA', 'Photography',
        'Seeking a talented product photographer for our premium fashion and lifestyle brand.',
        ['Studio Lighting', 'Post-Processing', 'Fashion'], '5 days ago', 'Part-time',
        'https://images.unsplash.com/photo-1452587925148-ce544e77e70d?w=60&h=60&fit=crop&q=70', 6),
    _Job('Content Strategist', 'MediaFlow', '\$55-75/h', 'Remote', 'Writing',
        'Develop and execute content strategies that drive engagement and brand growth.',
        ['SEO', 'Content Marketing', 'Analytics'], '1 week ago', 'Remote',
        'https://images.unsplash.com/photo-1455390582262-044cdead277a?w=60&h=60&fit=crop&q=70', 23),
    _Job('Financial Analyst', 'CapVest Partners', '\$100-150/h', 'Dubai, AE', 'Business',
        'Senior financial analyst for investment analysis and portfolio management.',
        ['Excel', 'Bloomberg', 'Financial Modeling'], '2 days ago', 'Full-time',
        'https://images.unsplash.com/photo-1460925895917-afdab827c52f?w=60&h=60&fit=crop&q=70', 11),
  ];

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final filtered = _jobs.where((j) =>
      (_filter == 'All' || j.type == _filter) &&
      (_searchCtrl.text.isEmpty || j.title.toLowerCase().contains(_searchCtrl.text.toLowerCase()))
    ).toList();

    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg(context),
      appBar: AppBar(
        backgroundColor: dark ? AppTheme.dbgWhite : AppTheme.bgWhite,
        leading: IconButton(icon: Icon(Icons.arrow_back, color: AppTheme.textColor(context)),
            onPressed: () => Navigator.pop(context)),
        title: Text('Find a Job', style: TextStyle(fontWeight: FontWeight.w800, color: AppTheme.textColor(context))),
        actions: [
          IconButton(icon: const Icon(Icons.bookmark_outline), onPressed: () {}),
          const ThemeToggleBtn(), const SizedBox(width: 16),
        ],
        bottom: PreferredSize(preferredSize: const Size.fromHeight(1),
            child: Divider(height: 1, color: AppTheme.borderColor(context))),
      ),
      body: Column(children: [
        // Search + post job
        Container(color: dark ? AppTheme.dbgWhite : AppTheme.bgWhite, padding: const EdgeInsets.all(16),
          child: Row(children: [
            Expanded(child: Container(
              decoration: BoxDecoration(color: dark ? AppTheme.dbgCard : AppTheme.bgCard,
                  borderRadius: BorderRadius.circular(10), border: Border.all(color: AppTheme.borderColor(context))),
              child: Row(children: [
                const SizedBox(width: 12),
                Icon(Icons.work_outline, color: AppTheme.textMutedColor(context), size: 18),
                const SizedBox(width: 8),
                Expanded(child: TextField(
                  controller: _searchCtrl, onChanged: (_) => setState(() {}),
                  style: TextStyle(color: AppTheme.textColor(context), fontSize: 14),
                  decoration: InputDecoration(hintText: 'Search job titles, skills...',
                      hintStyle: TextStyle(color: AppTheme.textMutedColor(context), fontSize: 13),
                      border: InputBorder.none, isDense: true, contentPadding: const EdgeInsets.symmetric(vertical: 11)),
                )),
              ]),
            )),
            const SizedBox(width: 10),
            IPButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LoginScreen())),
              height: 42,
              child: const Padding(padding: EdgeInsets.symmetric(horizontal: 4),
                child: Text('Post a Job', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)))),
          ]),
        ),
        // Filters
        Container(
          height: 48, color: dark ? AppTheme.dbgWhite : AppTheme.bgWhite,
          child: ListView.builder(
            scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            itemCount: _filters.length,
            itemBuilder: (_, i) {
              final sel = _filter == _filters[i];
              return GestureDetector(
                onTap: () => setState(() => _filter = _filters[i]),
                child: AnimatedContainer(duration: const Duration(milliseconds: 180),
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                  decoration: BoxDecoration(
                    color: sel ? AppTheme.text : (dark ? AppTheme.dbgCard : AppTheme.bgCard),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: sel ? AppTheme.text : AppTheme.borderColor(context)),
                  ),
                  child: Text(_filters[i], style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600,
                      color: sel ? Colors.white : AppTheme.textMutedColor(context)))),
              );
            },
          ),
        ),
        // Count
        Padding(padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text('${filtered.length} opportunities', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: AppTheme.textColor(context))),
            Text('Sorted by: Recent', style: TextStyle(fontSize: 12, color: AppTheme.textMutedColor(context))),
          ])),
        // List
        Expanded(child: filtered.isEmpty
            ? const EmptyState(icon: Icons.work_off_outlined, title: 'No jobs found', subtitle: 'Adjust your filters or search terms')
            : ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                itemCount: filtered.length,
                itemBuilder: (_, i) => _buildJobCard(context, filtered[i]),
              )),
      ]),
    );
  }

  Widget _buildJobCard(BuildContext ctx, _Job j) {
    return GestureDetector(
      onTap: () => Navigator.push(ctx, MaterialPageRoute(builder: (_) => JobDetailScreen(job: j.toMap()))),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        child: IPCard(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            ClipRRect(borderRadius: BorderRadius.circular(10),
              child: Image.network(j.logo, width: 44, height: 44, fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(width: 44, height: 44, color: AppTheme.primaryLight,
                    child: const Icon(Icons.business, color: AppTheme.primary, size: 22)))),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(j.title, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, color: AppTheme.textColor(ctx))),
              Text(j.company, style: TextStyle(fontSize: 12, color: AppTheme.textMutedColor(ctx))),
            ])),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(j.salary, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: AppTheme.primary)),
              Container(margin: const EdgeInsets.only(top: 4),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(color: AppTheme.primaryLight, borderRadius: BorderRadius.circular(20)),
                child: Text(j.type, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppTheme.primary))),
            ]),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Icon(Icons.place_outlined, size: 13, color: AppTheme.textMutedColor(ctx)),
            const SizedBox(width: 3),
            Text(j.location, style: TextStyle(fontSize: 12, color: AppTheme.textMutedColor(ctx))),
            const SizedBox(width: 14),
            Icon(Icons.access_time, size: 13, color: AppTheme.textMutedColor(ctx)),
            const SizedBox(width: 3),
            Text(j.posted, style: TextStyle(fontSize: 12, color: AppTheme.textMutedColor(ctx))),
            const Spacer(),
            Text('${j.applicants} applicants', style: TextStyle(fontSize: 11, color: AppTheme.textMutedColor(ctx))),
          ]),
          const SizedBox(height: 10),
          Wrap(spacing: 6, children: j.skills.take(3).map((s) => Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(color: Theme.of(ctx).brightness == Brightness.dark ? AppTheme.dbgCard : AppTheme.bgCard,
                borderRadius: BorderRadius.circular(8), border: Border.all(color: AppTheme.borderColor(ctx))),
            child: Text(s, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: AppTheme.textMutedColor(ctx))),
          )).toList()),
        ])),
      ),
    );
  }
}

class _Job {
  final String title, company, salary, location, cat, description, posted, type, logo;
  final int applicants;
  final List<String> skills;
  const _Job(this.title, this.company, this.salary, this.location, this.cat,
      this.description, this.skills, this.posted, this.type, this.logo, this.applicants);
  Map<String, dynamic> toMap() => {
    'title': title, 'company': company, 'salary': salary, 'location': location,
    'cat': cat, 'description': description, 'skills': skills, 'posted': posted,
    'type': type, 'logo': logo, 'applicants': applicants,
  };
}

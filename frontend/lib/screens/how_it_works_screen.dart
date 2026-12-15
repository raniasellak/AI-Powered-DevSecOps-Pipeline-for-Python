import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../widgets/ip_widgets.dart';
import 'register_screen.dart';
import 'freelancers_screen.dart';

class HowItWorksScreen extends StatelessWidget {
  const HowItWorksScreen({super.key});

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
        title: Text('How It Works', style: TextStyle(fontWeight: FontWeight.w800, color: AppTheme.textColor(context))),
        actions: [const ThemeToggleBtn(), const SizedBox(width: 16)],
        bottom: PreferredSize(preferredSize: const Size.fromHeight(1),
            child: Divider(height: 1, color: AppTheme.borderColor(context))),
      ),
      body: SingleChildScrollView(
        child: Column(children: [
          // Hero banner
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(32),
            decoration: const BoxDecoration(gradient: AppTheme.darkBgGradient),
            child: Column(children: [
              const SectionLabel('How InvoicePay Works'),
              const SizedBox(height: 12),
              const Text('Simple. Secure. Professional.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 32, fontWeight: FontWeight.w900, color: Colors.white)),
              const SizedBox(height: 10),
              Text('From first contact to final payment — everything in one platform.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, color: Colors.white.withValues(alpha: 0.65), height: 1.5)),
            ]),
          ),

          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(children: [
              // For Clients
              _sectionHeader(context, '🏢 For Clients — Hire Top Talent', 'Post a project, receive proposals, and pay securely.'),
              const SizedBox(height: 16),
              ..._clientSteps(context),
              const SizedBox(height: 32),

              // For Freelancers
              _sectionHeader(context, '💼 For Freelancers — Find Great Work', 'Showcase your skills, land clients, get paid on time.'),
              const SizedBox(height: 16),
              ..._freelancerSteps(context),
              const SizedBox(height: 32),

              // Trust & Security
              _sectionHeader(context, '🔒 Trust & Security', 'Your money and work are protected at every step.'),
              const SizedBox(height: 16),
              _buildTrustGrid(context),
              const SizedBox(height: 32),

              // FAQ
              _sectionHeader(context, '❓ Frequently Asked Questions', ''),
              const SizedBox(height: 16),
              ..._faqs(context),
              const SizedBox(height: 32),

              // CTA
              Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                      colors: [AppTheme.primary, Color(0xFF3B82F6)],
                      begin: Alignment.topLeft, end: Alignment.bottomRight),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(children: [
                  const Text('Ready to get started?',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Colors.white)),
                  const SizedBox(height: 8),
                  const Text('Join 50,000+ professionals on InvoicePay today.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white70, fontSize: 14)),
                  const SizedBox(height: 20),
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    IPButton(
                      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RegisterScreen())),
                      height: 48, colors: [AppTheme.secondary, const Color(0xFFFF8C42)],
                      child: const Padding(padding: EdgeInsets.symmetric(horizontal: 8),
                          child: Text('Post a Job', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14))),
                    ),
                    const SizedBox(width: 12),
                    IPButton(
                      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const FreelancersScreen())),
                      height: 48, colors: [Colors.white.withValues(alpha: 0.2), Colors.white.withValues(alpha: 0.1)],
                      child: const Padding(padding: EdgeInsets.symmetric(horizontal: 8),
                          child: Text('Find Work', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14))),
                    ),
                  ]),
                ]),
              ),
              const SizedBox(height: 32),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _sectionHeader(BuildContext ctx, String title, String subtitle) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppTheme.textColor(ctx))),
      if (subtitle.isNotEmpty) ...[
        const SizedBox(height: 4),
        Text(subtitle, style: TextStyle(fontSize: 13, color: AppTheme.textMutedColor(ctx))),
      ],
    ]);
  }

  List<Widget> _clientSteps(BuildContext ctx) {
    final steps = [
      _Step('1', '📋 Post Your Project', 'Describe what you need — budget, timeline, required skills. It takes just 2 minutes.',
          AppTheme.primary),
      _Step('2', '📬 Receive Proposals', 'Get responses from qualified freelancers within hours. Review portfolios and profiles.',
          AppTheme.secondary),
      _Step('3', '🤝 Choose & Collaborate', 'Pick the best match, agree on terms, and start working together in our secure workspace.',
          AppTheme.success),
      _Step('4', '💳 Pay with Confidence', 'Release payment only when you\'re satisfied. Escrow protection on every transaction.',
          AppTheme.teal),
    ];
    return steps.map((s) => _stepCard(ctx, s)).toList();
  }

  List<Widget> _freelancerSteps(BuildContext ctx) {
    final steps = [
      _Step('1', '👤 Build Your Profile', 'Showcase your skills, portfolio, and experience. Stand out with a professional presence.',
          AppTheme.primary),
      _Step('2', '🔍 Browse Opportunities', 'Explore hundreds of projects across all industries. Filter by budget, location, and type.',
          AppTheme.secondary),
      _Step('3', '📝 Submit Proposals', 'Write compelling proposals. Use our templates to respond faster and win more clients.',
          AppTheme.success),
      _Step('4', '💰 Get Paid Securely', 'Automatic invoicing, secure payments, and instant transfers to your preferred account.',
          AppTheme.teal),
    ];
    return steps.map((s) => _stepCard(ctx, s)).toList();
  }

  Widget _stepCard(BuildContext ctx, _Step s) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: IPCard(padding: const EdgeInsets.all(16), child: Row(children: [
        Container(width: 42, height: 42,
          decoration: BoxDecoration(color: s.color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
          child: Center(child: Text(s.emoji, style: const TextStyle(fontSize: 20)))),        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(s.title, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: AppTheme.textColor(ctx))),
          const SizedBox(height: 3),
          Text(s.desc, style: TextStyle(fontSize: 12.5, color: AppTheme.textMutedColor(ctx), height: 1.45)),
        ])),
        Container(width: 28, height: 28, decoration: BoxDecoration(color: s.color, shape: BoxShape.circle),
            child: Center(child: Text(s.num, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12)))),
      ])),
    );
  }

  Widget _buildTrustGrid(BuildContext ctx) {
    final items = [
      _Trust('🔐', 'Escrow Payments', 'Funds held securely until work is approved'),
      _Trust('✅', 'Verified Profiles', 'All freelancers pass identity verification'),
      _Trust('⭐', 'Rating System', 'Transparent reviews from real clients'),
      _Trust('🛡️', 'Dispute Resolution', '24/7 support team to resolve any issue'),
      _Trust('🔒', 'Data Security', 'End-to-end encryption on all communications'),
      _Trust('📄', 'Smart Contracts', 'Legally binding agreements on every project'),
    ];
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: MediaQuery.of(ctx).size.width > 600 ? 3 : 2,
        crossAxisSpacing: 10, mainAxisSpacing: 10, childAspectRatio: 1.4,
      ),
      itemCount: items.length,
      itemBuilder: (_, i) => IPCard(padding: const EdgeInsets.all(14), child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(items[i].emoji, style: const TextStyle(fontSize: 24)),
          const SizedBox(height: 6),
          Text(items[i].title, textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: AppTheme.textColor(ctx))),
          const SizedBox(height: 4),
          Text(items[i].desc, textAlign: TextAlign.center,
              style: TextStyle(fontSize: 10.5, color: AppTheme.textMutedColor(ctx), height: 1.3)),
        ],
      )),
    );
  }

  List<Widget> _faqs(BuildContext ctx) {
    final faqs = [
      ['How does escrow work?', 'The client funds the project upfront. The money is held securely and only released when the client approves the deliverables. This protects both parties.'],
      ['What fees does InvoicePay charge?', 'We charge a 10% service fee on the project total. This covers payment processing, platform security, and customer support.'],
      ['How do I get paid?', 'Once a client releases payment, funds are transferred to your InvoicePay wallet. You can withdraw to your bank, PayPal, or crypto at any time.'],
      ['What if I have a dispute?', 'Our dispute resolution team reviews all evidence and makes a fair decision within 5 business days. We always aim for a mutually agreeable outcome.'],
      ['Is my data safe?', 'Yes. We use AES-256 encryption, GDPR-compliant data practices, and never sell your personal information to third parties.'],
    ];
    return faqs.map((f) => _faqItem(ctx, f[0], f[1])).toList();
  }

  Widget _faqItem(BuildContext ctx, String q, String a) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      child: Theme(
        data: Theme.of(ctx).copyWith(dividerColor: Colors.transparent),
        child: IPCard(padding: EdgeInsets.zero, child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          title: Text(q, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: AppTheme.textColor(ctx))),
          iconColor: AppTheme.primary,
          collapsedIconColor: AppTheme.textMutedColor(ctx),
          children: [Text(a, style: TextStyle(fontSize: 13, color: AppTheme.textMutedColor(ctx), height: 1.55))],
        )),
      ),
    );
  }
}

class _Step {
  final String num, title, desc;
  final Color color;
  const _Step(this.num, this.title, this.desc, this.color);
  String get emoji => title.split(' ').first;
  String get cleanTitle => title.split(' ').skip(1).join(' ');
}
class _Trust { final String emoji, title, desc; const _Trust(this.emoji, this.title, this.desc); }

import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../services/home_api.dart';
import '../services/missions_api.dart' show NotLoggedInException;
import '../theme/app_theme.dart';
import '../widgets/home_account.dart';
import '../widgets/ip_widgets.dart';
import 'login_screen.dart';
import 'register_screen.dart';
import 'freelancers_screen.dart';
import 'jobs_screen.dart';
import 'freelancer_profile_screen.dart';
import 'categories_screen.dart';
import 'how_it_works_screen.dart';
import 'invoices_screen.dart';
import 'profile_screen.dart' show AppShell;

/// Page d'accueil unique, à deux états : publique, ou remplie avec les
/// données du compte quand une session est ouverte.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _searchCtrl = TextEditingController();
  String _selectedIndustry = 'All Industries';
  final _scrollCtrl = ScrollController();
  bool _navScrolled = false;
  List<Map<String, dynamic>> _apiFreelancers = [];

  bool _connected = false;
  HomeData? _account;
  bool _accountFailed = false;

  /// Augmente à chaque chargement ou changement de session : une réponse
  /// tardive de l'ancien compte est ignorée.
  int _accountRequest = 0;

  final List<String> _industries = [
    'All Industries', 'Design & Creative', 'Architecture',
    'Technology', 'Writing', 'Business', 'Education', 'Photography', 'Finance',
  ];

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(() {
      final scrolled = _scrollCtrl.offset > 20;
      if (scrolled != _navScrolled) setState(() => _navScrolled = scrolled);
    });
    _loadFreelancers();
    ApiService.connected.addListener(_onSessionChanged);
    _connected = ApiService.connected.value;
    if (_connected) _loadAccount();
  }

  void _onSessionChanged() {
    final connected = ApiService.connected.value;
    if (!mounted || connected == _connected) return;
    setState(() {
      _connected = connected;
      _account = null; // rien ne reste de l'ancien compte
      _accountFailed = false;
      _accountRequest++;
    });
    if (connected) _loadAccount();
  }

  Future<void> _loadAccount() async {
    final request = ++_accountRequest;
    bool current() => mounted && request == _accountRequest;
    if (_accountFailed) setState(() => _accountFailed = false);
    try {
      final data = await HomeApi.load();
      if (current()) setState(() => _account = data);
    } on NotLoggedInException {
      if (current()) await ApiService.clearTokens(); // retour à la page publique
    } catch (_) {
      if (current()) {
        setState(() {
          _account = null;
          _accountFailed = true;
        });
      }
    }
  }

  /// Ouvre un écran du compte, puis recharge : une candidature ou un paiement
  /// a pu changer les données.
  Future<void> _open(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    if (mounted && _connected) _loadAccount();
  }

  Future<void> _logout() async {
    await ApiService.logout();
    if (mounted && _scrollCtrl.hasClients) _scrollCtrl.jumpTo(0);
  }

  Future<void> _loadFreelancers() async {
    try {
      final data = await ApiService.getFreelancers();
      if (!mounted) return;
      setState(() => _apiFreelancers = data.cast<Map<String, dynamic>>());
    } catch (_) {}
  }

  @override
  void dispose() {
    ApiService.connected.removeListener(_onSessionChanged);
    _searchCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg(context),
      body: Column(
        children: [
          // ── Sticky Navbar ─────────────────────────────────────
          _buildNavbar(),
          // ── Scrollable content ────────────────────────────────
          Expanded(
            child: SingleChildScrollView(
              controller: _scrollCtrl,
              child: Column(
                children: [
                  _buildHero(),
                  _buildStatsBar(),
                  if (_connected)
                    HomeAccountSection(
                      data: _account,
                      failed: _accountFailed,
                      onReload: _loadAccount,
                      onOpen: _open,
                    ),
                  _buildMainSections(),
                  _buildFooter(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── NAVBAR ────────────────────────────────────────────────────────────────
  Widget _buildNavbar() {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: AppTheme.surface(context),
        border: Border(bottom: BorderSide(color: AppTheme.borderColor(context))),
        boxShadow: _navScrolled ? AppTheme.shadowSm : [],
      ),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 64,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              children: [
                // Logo
                const IPLogo(size: 32),
                const Spacer(),
                // Nav links (desktop only — hidden on small screens)
                if (MediaQuery.of(context).size.width > 900) ...[
                  _navLink('Home', true, () => {}),
                  _navLink('Explore Freelancers', false, () => Navigator.push(context, MaterialPageRoute(builder: (_) => const FreelancersScreen()))),
                  _navLink('Find a Job', false, () => Navigator.push(context, MaterialPageRoute(builder: (_) => const JobsScreen()))),
                  _navLink('Categories', false, () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CategoriesScreen()))),
                  _navLink('How It Works', false, () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HowItWorksScreen()))),
                  const SizedBox(width: 16),
                ],
                // Right buttons
                const ThemeToggleBtn(), const SizedBox(width: 8),
                if (_connected) ..._accountNav() else ...[
                TextButton(
                  onPressed: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => const LoginScreen())),
                  child: Text('Login',
                      style: TextStyle(fontWeight: FontWeight.w600, color: AppTheme.textMutedColor(context), fontSize: 14)),
                ),
                const SizedBox(width: 8),
                IPButton(
                  onPressed: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => const RegisterScreen())),
                  height: 38,
                  child: const Text('Get Started',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
                ),
                if (MediaQuery.of(context).size.width > 1000) ...[
                  const SizedBox(width: 12),
                  Container(width: 1, height: 20, color: AppTheme.border),
                  const SizedBox(width: 12),
                  TextButton(
                    onPressed: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => const RegisterScreen())),
                    child: Text('Hire Talent',
                        style: TextStyle(fontSize: 12, color: AppTheme.textMutedColor(context), fontWeight: FontWeight.w600)),
                  ),
                  TextButton(
                    onPressed: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => const RegisterScreen())),
                    child: Text('Work as Freelancer',
                        style: TextStyle(fontSize: 12, color: AppTheme.textMutedColor(context), fontWeight: FontWeight.w600)),
                  ),
                ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// À la place de Login / Get Started : le compte, son espace, la sortie.
  List<Widget> _accountNav() {
    final width = MediaQuery.of(context).size.width;
    final name = _account?.fullName ?? '';
    return [
      Tooltip(
        message: 'Mon profil',
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => _open(const AppShell(initialTab: 3)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            IPAvatar(
                imageUrl: _account?.me['avatar_url'] as String? ?? '',
                name: name, size: 32),
            if (width > 1100 && name.isNotEmpty) ...[
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 130),
                child: Text(name,
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w600, color: AppTheme.textColor(context), fontSize: 13.5)),
              ),
            ],
          ]),
        ),
      ),
      const SizedBox(width: 12),
      if (width > 480) ...[
        IPButton(
          onPressed: () => _open(const AppShell()),
          height: 38,
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 14),
            child: Text('Mon espace',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
          ),
        ),
        const SizedBox(width: 8),
      ],
      if (width > 1000)
        TextButton(
          onPressed: _logout,
          child: Text('Déconnexion',
              style: TextStyle(fontSize: 12, color: AppTheme.textMutedColor(context), fontWeight: FontWeight.w600)),
        )
      else
        IconButton(
          onPressed: _logout,
          tooltip: 'Déconnexion',
          icon: Icon(Icons.logout, size: 18, color: AppTheme.textMutedColor(context)),
        ),
    ];
  }

  Widget _navLink(String label, bool active, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          backgroundColor: active ? AppTheme.primaryLight : Colors.transparent,
        ),
        child: Text(label,
            style: TextStyle(
              fontSize: 13.5, fontWeight: FontWeight.w500,
              color: active ? AppTheme.primary : AppTheme.textMid,
            )),
      ),
    );
  }

  // ── HERO ──────────────────────────────────────────────────────────────────
  Widget _buildHero() {
    return Container(
      color: AppTheme.surface(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: LayoutBuilder(builder: (ctx, constraints) {
          final wide = constraints.maxWidth > 760;
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 56),
            child: wide
                ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(flex: 55, child: _buildHeroLeft()),
                    const SizedBox(width: 40),
                    Expanded(flex: 45, child: _buildHeroPanels()),
                  ])
                : Column(children: [
                    _buildHeroLeft(),
                    const SizedBox(height: 40),
                    _buildHeroPanels(),
                  ]),
          );
        }),
      ),
    );
  }

  Widget _buildHeroLeft() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Badge
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: AppTheme.secondaryLight,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppTheme.secondary.withValues(alpha: 0.2)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Text('✦', style: TextStyle(fontSize: 10, color: AppTheme.secondary)),
            const SizedBox(width: 6),
            const Text('THE ALL-IN-ONE FREELANCE PLATFORM',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700,
                    letterSpacing: 0.06, color: AppTheme.secondary)),
          ]),
        ),
        const SizedBox(height: 22),
        // Headline
        Text(
          _connected ? 'Bonjour' : 'One Platform.',
          style: TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w900,
              fontSize: 52, height: 1.08, letterSpacing: -1.5, color: AppTheme.textColor(context)),
        ),
        ShaderMask(
          shaderCallback: (bounds) => const LinearGradient(
            colors: [AppTheme.primary, AppTheme.secondary],
          ).createShader(bounds),
          child: Text(
            !_connected ? 'Infinite Talents.' : '${_account?.firstName ?? '…'}.',
            maxLines: _connected ? 1 : null,
            overflow: _connected ? TextOverflow.ellipsis : null,
            style: const TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w900,
                fontSize: 52, height: 1.08, letterSpacing: -1.5, color: Colors.white),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          _connected
              ? _accountSummary()
              : 'Discover exceptional professionals, explore opportunities,\nand manage your freelance journey across every industry\n— all in one place.',
          style: TextStyle(fontSize: 15, color: AppTheme.textMutedColor(context), height: 1.65),
        ),
        const SizedBox(height: 32),
        // Search bar
        _buildSearchBar(),
        const SizedBox(height: 14),
        // Popular tags
        Wrap(
          spacing: 6,
          children: [
            const Text('Popular:', style: TextStyle(fontSize: 12, color: AppTheme.textMuted)),
            ...[' Photography', ' Interior Design', ' Brand Strategy', ' Architecture', ' Copywriting']
                .map((t) => GestureDetector(
                  onTap: () {},
                  child: Text(t,
                      style: const TextStyle(fontSize: 12, color: AppTheme.textMid,
                          fontWeight: FontWeight.w500,
                          decoration: TextDecoration.underline)),
                )),
          ],
        ),
        const SizedBox(height: 28),
        // CTAs
        Row(children: [
          IPButton(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const FreelancersScreen())),
            dark: true,
            height: 48,
            child: const Text('Explore Freelancers',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14)),
          ),
          const SizedBox(width: 12),
          _buildWatchButton(),
        ]),
      ],
    );
  }

  /// Phrase du hero, faite avec les seules données du compte.
  String _accountSummary() {
    final d = _account;
    if (d == null) {
      return _accountFailed
          ? 'Vos données n\'ont pas pu être chargées.'
          : 'Chargement de votre espace…';
    }
    final kind = switch (d.role) {
      'entreprise' => 'Compte entreprise',
      'admin' => 'Compte administrateur',
      _ => 'Compte freelance',
    };
    final orgs = (d.organisations ?? []).map((o) => o['name']).join(', ');
    final active = d.missions?.where((m) => m['status'] != 'paid').length;
    final unpaid = d.invoices?.where((i) => i['mission_status'] != 'paid').length;
    return [
      '$kind · ${d.me['email']}',
      if (orgs.isNotEmpty) orgs,
      [
        if (active != null) 'Missions en cours : $active',
        if (unpaid != null) 'Factures en attente : $unpaid',
      ].join(' · '),
    ].join('\n');
  }

  Widget _buildSearchBar() {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface(context),
          border: Border.all(color: AppTheme.borderColor(context), width: 1.5),
        borderRadius: BorderRadius.circular(50),
        boxShadow: AppTheme.shadowSm,
      ),
      child: Row(
        children: [
          const SizedBox(width: 18),
          const Icon(Icons.search, color: AppTheme.textMuted, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: _searchCtrl,
              style: const TextStyle(fontSize: 14, color: AppTheme.text),
              decoration: const InputDecoration(
                hintText: 'What service are you looking for?',
                hintStyle: TextStyle(color: AppTheme.textMuted, fontSize: 14),
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
          Container(width: 1, height: 24, color: AppTheme.border),
          const SizedBox(width: 10),
          DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: _selectedIndustry,
              items: _industries.map((i) => DropdownMenuItem(
                value: i,
                child: Text(i, style: const TextStyle(fontSize: 13, color: AppTheme.textMid)),
              )).toList(),
              onChanged: (v) => setState(() => _selectedIndustry = v!),
              style: const TextStyle(fontSize: 13, color: AppTheme.textMid, fontFamily: 'Inter'),
              icon: const Icon(Icons.keyboard_arrow_down, size: 18, color: AppTheme.textMuted),
            ),
          ),
          const SizedBox(width: 6),
          Padding(
            padding: const EdgeInsets.all(5),
            child: IPButton(
              onPressed: () {},
              height: 40,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 6),
                child: Text('Search Talent',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWatchButton() {
    return GestureDetector(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HowItWorksScreen())),
      child: Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          border: Border.all(color: AppTheme.borderColor(context), width: 1.5),
          borderRadius: BorderRadius.circular(50),
          color: AppTheme.surface(context),
        ),
        child: Row(children: [
          Container(
            width: 28, height: 28,
            decoration: BoxDecoration(
              color: AppTheme.text, shape: BoxShape.circle,
            ),
            child: const Icon(Icons.play_arrow, color: Colors.white, size: 16),
          ),
          const SizedBox(width: 10),
          Text('Watch How It Works', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: AppTheme.textMutedColor(context))),
        ]),
      ),
    );
  }

  // ── PORTRAIT PANELS ───────────────────────────────────────────────────────
  Widget _buildHeroPanels() {
    final panels = [
      _PanelData('https://images.unsplash.com/photo-1506794778202-cad84cf45f1d?w=300&h=500&fit=crop&crop=faces,top&q=80',
          'Senior Architect', '✅ Verified Pro', 148, 420, -10.0),
      _PanelData('https://images.unsplash.com/photo-1500648767791-00dcc994a43e?w=300&h=550&fit=crop&crop=faces,top&q=80',
          'Editorial Photographer', '\$120/hr', 165, 490, -30.0),
      _PanelData('https://images.unsplash.com/photo-1573496359142-b8d87734a5a2?w=300&h=500&fit=crop&crop=faces,top&q=80',
          'Fashion Designer', '⭐ Top Rated', 150, 455, -15.0),
      _PanelData('https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=300&h=550&fit=crop&crop=faces,top&q=80',
          'Business Consultant', '👑 Pro Member', 160, 500, -40.0),
      _PanelData('https://images.unsplash.com/photo-1573497019940-1c28c88b4f3e?w=300&h=460&fit=crop&crop=faces,top&q=80',
          'UX/UI Designer', '🎨 Design & Art', 138, 400, 0.0),
    ];

    return SizedBox(
      height: 520,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Floating badge — top left
          Positioned(
            top: 24, left: 0,
            child: _floatingBadge('🏆 Verified Pro · Architecture'),
          ),
          // Floating badge — middle
          Positioned(
            top: 160, left: 100,
            child: _floatingBadge('🔒 Escrow Protected'),
          ),
          // Floating badge — top right
          if (_paidBadge() case final badge?)
            Positioned(
              top: 32, right: 0,
              child: _floatingBadge(badge, isGreen: true),
            ),
          // Panels row
          Positioned(
            top: 60, left: 0, right: 0, bottom: 0,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: panels.asMap().entries.map((e) {
                final p = e.value;
                return _buildPanel(p, e.key);
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  /// Exemple sur la page publique ; vraie dernière facture payée du compte
  /// (ou rien) quand on est connecté.
  String? _paidBadge() {
    if (!_connected) return '💰 Invoice Paid · \$2,850';
    final paid = _account?.invoices?.where((i) => i['mission_status'] == 'paid');
    if (paid == null || paid.isEmpty) return null;
    return '💰 Facture payée · ${invoiceTtc(paid.first).toStringAsFixed(2)} MAD';
  }

  Widget _buildPanel(_PanelData p, int idx) {
    return Expanded(
      child: Padding(
        padding: EdgeInsets.only(
          top: p.topOffset < 0 ? p.topOffset.abs() : 0,
          bottom: p.topOffset > 0 ? p.topOffset : 0,
          left: idx > 0 ? 5 : 0, right: 5,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Container(
            height: p.height.toDouble(),
            decoration: BoxDecoration(boxShadow: AppTheme.shadowMd),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.network(
                  p.imageUrl,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          AppTheme.primary.withValues(alpha: 0.6),
                          AppTheme.primaryDark,
                        ],
                      ),
                    ),
                    child: Center(child: Icon(
                      [Icons.architecture, Icons.camera_alt, Icons.palette,
                       Icons.business_center, Icons.design_services][idx % 5],
                      color: Colors.white.withValues(alpha: 0.6), size: 36,
                    )),
                  ),
                ),
                // Gradient overlay
                Positioned(
                  bottom: 0, left: 0, right: 0,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(10, 32, 10, 12),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [Color(0xCC000000), Colors.transparent],
                      ),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.9),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(p.badge,
                            style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: AppTheme.text)),
                      ),
                      const SizedBox(height: 4),
                      Text(p.title,
                          style: const TextStyle(fontSize: 10, color: Colors.white70, fontWeight: FontWeight.w500)),
                    ]),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _floatingBadge(String text, {bool isGreen = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: AppTheme.surface(context),
      borderRadius: BorderRadius.circular(10),
      boxShadow: AppTheme.shadowMd,
      border: Border.all(color: AppTheme.borderColor(context)),
      ),
      child: Text(text,
          style: TextStyle(
            fontSize: 11, fontWeight: FontWeight.w700,
            color: isGreen ? AppTheme.success : AppTheme.text,
          )),
    );
  }

  // ── STATS BAR ─────────────────────────────────────────────────────────────
  Widget _buildStatsBar() {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface(context),
      border: Border(
        top: BorderSide(color: AppTheme.borderColor(context)),
        bottom: BorderSide(color: AppTheme.borderColor(context)),
      ),
      ),
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 24),
      child: Row(
        children: [
          for (final (i, s) in _stats().indexed) ...[
            if (i > 0) _divider(),
            _statItem(s.$1, s.$2),
          ],
        ],
      ),
    );
  }

  List<(String, String)> _stats() {
    if (!_connected) {
      return const [
        ('50K+', 'Active Talents'),
        ('120+', 'Countries'),
        ('1M+', 'Projects Done'),
        ('98%', 'Satisfaction'),
      ];
    }
    final d = _account;
    // Les listes sont demandées par pages de 100 au plus.
    String count(List<Json>? list) => d == null && !_accountFailed
        ? '…'
        : list == null ? '—' : list.length >= 100 ? '100+' : '${list.length}';
    return [
      if (d == null || d.isFreelance) (count(d?.applications), 'Candidatures'),
      if (d != null && d.hasCompanySide) (count(d.companyOffers), 'Offres'),
      (count(d?.missions), 'Missions'),
      (count(d?.invoices), 'Factures'),
      (count(d?.invoices?.where((i) => i['mission_status'] == 'paid').toList()), 'Payées'),
    ];
  }

  Widget _statItem(String num, String label) {
    return Expanded(
      child: Column(children: [
        ShaderMask(
          shaderCallback: (b) => AppTheme.primaryGradient.createShader(b),
          child: Text(num,
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: Colors.white)),
        ),
        const SizedBox(height: 2),
        Text(label, style: TextStyle(fontSize: 12, color: AppTheme.textMutedColor(context))),
      ]),
    );
  }

  Widget _divider() => Container(width: 1, height: 36, color: AppTheme.borderColor(context));

  // ── MAIN 3-COL SECTIONS ───────────────────────────────────────────────────
  Widget _buildMainSections() {
    return Container(
      color: AppTheme.scaffoldBg(context),
      padding: const EdgeInsets.symmetric(vertical: 56, horizontal: 24),
      child: LayoutBuilder(builder: (ctx, constraints) {
        final wide = constraints.maxWidth > 900;
        if (wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 280, child: _buildCategories()),
              const SizedBox(width: 28),
              Expanded(child: _buildFeaturedFreelancers()),
              const SizedBox(width: 28),
              SizedBox(width: 300, child: _buildHowItWorks()),
            ],
          );
        }
        return Column(children: [
          _buildCategories(),
          const SizedBox(height: 40),
          _buildFeaturedFreelancers(),
          const SizedBox(height: 40),
          _buildHowItWorks(),
        ]);
      }),
    );
  }

  // ── CATEGORIES ────────────────────────────────────────────────────────────
  Widget _buildCategories() {
    final cats = [
      _CatData('Design & Art', Icons.palette_outlined, 'https://images.unsplash.com/photo-1561070791-2526d30994b5?w=120&h=80&fit=crop&q=70'),
      _CatData('Photo & Video', Icons.camera_alt_outlined, 'https://images.unsplash.com/photo-1452587925148-ce544e77e70d?w=120&h=80&fit=crop&q=70'),
      _CatData('Architecture', Icons.architecture, 'https://images.unsplash.com/photo-1503387762-592deb58ef4e?w=120&h=80&fit=crop&q=70'),
      _CatData('Writing', Icons.edit_note, 'https://images.unsplash.com/photo-1455390582262-044cdead277a?w=120&h=80&fit=crop&q=70'),
      _CatData('Marketing', Icons.trending_up, 'https://images.unsplash.com/photo-1460925895917-afdab827c52f?w=120&h=80&fit=crop&q=70'),
      _CatData('Tech & Dev', Icons.code, 'https://images.unsplash.com/photo-1555066931-4365d14bab8c?w=120&h=80&fit=crop&q=70'),
      _CatData('Business', Icons.business_center_outlined, 'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=120&h=80&fit=crop&q=70'),
      _CatData('Crafts & Arts', Icons.brush_outlined, 'https://images.unsplash.com/photo-1513364776144-60967b0f800f?w=120&h=80&fit=crop&q=70'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionLabel('Explore Professional Categories'),
        const SizedBox(height: 10),
        Text('Built for Every\nProfession',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppTheme.textColor(context), height: 1.2)),
        const SizedBox(height: 6),
        Text('Hire specialized experts or find\nprojects across diverse industries',
            style: TextStyle(fontSize: 13, color: AppTheme.textMutedColor(context), height: 1.5)),
        const SizedBox(height: 18),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2, crossAxisSpacing: 8, mainAxisSpacing: 8, childAspectRatio: 1.5,
          ),
          itemCount: cats.length,
          itemBuilder: (_, i) => _buildCatCard(cats[i]),
        ),
      ],
    );
  }

  Widget _buildCatCard(_CatData cat) {
    return GestureDetector(
      onTap: () {},
      child: Container(
        decoration: BoxDecoration(
          color: AppTheme.surface(context),
          border: Border.all(color: AppTheme.borderColor(context), width: 1.5),
          borderRadius: BorderRadius.circular(12),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(fit: StackFit.expand, children: [
          Image.network(cat.imageUrl, fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(color: AppTheme.cardBg(context),
                  child: Icon(cat.icon, color: AppTheme.primary, size: 28))),
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter, end: Alignment.topCenter,
                colors: [Colors.black.withValues(alpha: 0.6), Colors.transparent],
              ),
            ),
          ),
          Positioned(
            bottom: 8, left: 8, right: 8,
            child: Text(cat.name,
                style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
          ),
        ]),
      ),
    );
  }

  // ── FEATURED FREELANCERS ──────────────────────────────────────────────────
  Widget _buildFeaturedFreelancers() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionLabel('Freelancers inscrits'),
        const SizedBox(height: 10),
        Text('Talents disponibles\nsur InvoicePay',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppTheme.textColor(context), height: 1.2)),
        const SizedBox(height: 14),
        if (_apiFreelancers.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: Column(children: [
                Icon(Icons.people_outline, size: 40, color: AppTheme.textMutedColor(context)),
                const SizedBox(height: 8),
                Text('Aucun freelance inscrit pour le moment.',
                    style: TextStyle(color: AppTheme.textMutedColor(context), fontSize: 13)),
                const SizedBox(height: 6),
                Text('Inscrivez-vous comme freelance pour apparaître ici !',
                    style: TextStyle(color: AppTheme.textMutedColor(context), fontSize: 11.5)),
              ]),
            ),
          )
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2, crossAxisSpacing: 12, mainAxisSpacing: 12, childAspectRatio: 1.5,
            ),
            itemCount: _apiFreelancers.length.clamp(0, 6),
            itemBuilder: (_, i) {
              final u = _apiFreelancers[i];
              final rawEmail = u['email'] as String?;
              final name   = (u['display_name'] as String?)?.isNotEmpty == true
                  ? u['display_name'] as String
                  : (rawEmail != null && rawEmail.contains('@')
                      ? rawEmail.split('@').first
                      : 'Freelance');
              final title  = (u['bio'] as String? ?? '').isNotEmpty
                  ? (u['bio'] as String).split('\n').first
                  : 'Freelance';
              final avatar = u['avatar_url'] as String? ?? '';
              final rate   = u['hourly_rate'] as String? ?? '—';
              final skills = (u['skills'] as String? ?? '').split(',')
                  .map((s) => s.trim()).where((s) => s.isNotEmpty).toList();

              return FreelancerCard(
                name: name,
                title: title.length > 42 ? '${title.substring(0, 39)}…' : title,
                imageUrl: avatar,
                rating: 5.0,
                reviews: 0,
                rate: rate,
                onTap: () => Navigator.push(context, MaterialPageRoute(
                  builder: (_) => FreelancerProfileScreen(fl: {
                    'name': name,
                    'title': title,
                    'photo': avatar,
                    'rating': 5.0,
                    'reviews': 0,
                    'rate': rate,
                    'cat': skills.isNotEmpty ? skills.first : '',
                    'location': u['location'] as String? ?? '—',
                    'skills': skills.isNotEmpty ? skills : ['Freelance'],
                    'badge': 'Inscrit',
                    'bio': u['bio'] as String? ?? '',
                    'email': u['email'] as String? ?? '',
                  }),
                )),
              );
            },
          ),
        const SizedBox(height: 10),
        Center(
          child: OutlinedButton.icon(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const FreelancersScreen())),
            icon: const Icon(Icons.people_outlined, size: 16),
            label: const Text('Voir tous les freelances'),
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: AppTheme.primary),
              foregroundColor: AppTheme.primary,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            ),
          ),
        ),
      ],
    );
  }

  // ── HOW IT WORKS + CTA ────────────────────────────────────────────────────
  Widget _buildHowItWorks() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionLabel('How InvoicePay Works'),
        const SizedBox(height: 10),
        Text('Streamlined from First\nPitch to Final Payment',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppTheme.textColor(context), height: 1.2)),
        const SizedBox(height: 20),
        _hiwStep('1', 'Post or Find a Project',
            'Browse thousands of profiles or list your project and receive proposals.'),
        _hiwStep('2', 'Collaborate & Track',
            'Communicate, share files, set milestones in one secure workspace.'),
        _hiwStep('3', 'Secure Instant Payments',
            'Pay with confidence using escrow-protected transactions. Auto invoicing included.'),
        const SizedBox(height: 20),
        // CTA dark card
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF1A1A2E), Color(0xFF16213E), AppTheme.primaryDark],
              begin: Alignment.topLeft, end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Ready to elevate your\nfreelance business?',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800,
                      color: Colors.white, height: 1.3)),
              const SizedBox(height: 8),
              const Text('Join the global network trusted by thousands of independent creators.',
                  style: TextStyle(fontSize: 12, color: Colors.white60, height: 1.5)),
              const SizedBox(height: 18),
              Row(children: [
                Expanded(
                  child: IPButton(
                    onPressed: () => _connected
                        ? _open(const InvoicesScreen())
                        : Navigator.push(context,
                            MaterialPageRoute(builder: (_) => const RegisterScreen())),
                    height: 42,
                    colors: [AppTheme.secondary, const Color(0xFFFF8C42)],
                    child: Text(_connected ? 'Mes factures' : 'Hire Top Talent',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: IPButton(
                    onPressed: () => _connected
                        ? _open(const AppShell())
                        : Navigator.push(context,
                            MaterialPageRoute(builder: (_) => const RegisterScreen())),
                    height: 42,
                    child: Text(_connected ? 'Mon espace' : 'Join as Freelancer',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
                  ),
                ),
              ]),
              const SizedBox(height: 10),
              Row(children: const [
                Icon(Icons.lock_outline, color: Colors.white38, size: 12),
                SizedBox(width: 5),
                Expanded(child: Text('Trusted by 50K+ businesses · Secure escrow & payments',
                    style: TextStyle(fontSize: 10, color: Colors.white38))),
              ]),
            ],
          ),
        ),
      ],
    );
  }

  Widget _hiwStep(String num, String title, String desc) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 28, height: 28,
          decoration: BoxDecoration(color: AppTheme.primary, shape: BoxShape.circle),
          child: Center(child: Text(num,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12))),
        ),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: AppTheme.textColor(context))),
          const SizedBox(height: 2),
          Text(desc, style: TextStyle(fontSize: 12, color: AppTheme.textMutedColor(context), height: 1.5)),
        ])),
      ]),
    );
  }

  // ── FOOTER ────────────────────────────────────────────────────────────────
  Widget _buildFooter() {
    return Container(
      color: AppTheme.bgDark,
      padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
      child: Column(children: [
        // Footer grid
        LayoutBuilder(builder: (ctx, constraints) {
          final wide = constraints.maxWidth > 700;
          return wide
              ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(flex: 2, child: _footerBrand()),
                  Expanded(child: _footerCol('Platform', ['Home', 'Explore', 'Find a Job', 'How It Works', 'Pricing'])),
                  Expanded(child: _footerCol('For Talent', ['Create Profile', 'Find Clients', 'Resources', 'Blog'])),
                  Expanded(child: _footerCol('Support', ['Help Center', 'Contact Us', 'Terms', 'Privacy'])),
                ])
              : Column(children: [
                  _footerBrand(),
                  const SizedBox(height: 28),
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(child: _footerCol('Platform', ['Home', 'Explore', 'Find a Job', 'How It Works'])),
                    Expanded(child: _footerCol('Support', ['Help Center', 'Contact', 'Terms', 'Privacy'])),
                  ]),
                ]);
        }),
        const SizedBox(height: 32),
        Container(height: 1, color: Colors.white.withValues(alpha: 0.08)),
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('© 2026 InvoicePay. All rights reserved.',
                style: TextStyle(fontSize: 12, color: Colors.white38)),
            RichText(text: const TextSpan(
              style: TextStyle(fontSize: 12, color: Colors.white38),
              children: [
                TextSpan(text: 'Made with '),
                TextSpan(text: '❤️', style: TextStyle(fontSize: 13)),
                TextSpan(text: ' for talent worldwide'),
              ],
            )),
          ],
        ),
      ]),
    );
  }

  Widget _footerBrand() {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const IPLogo(size: 30, textDark: false),
      const SizedBox(height: 14),
      const Text('A global platform connecting the\nworld\'s best talent with professional\nopportunities across every industry.',
          style: TextStyle(fontSize: 13, color: Colors.white54, height: 1.6)),
      const SizedBox(height: 16),
      Row(children: [
        _socialIcon('in'),
        const SizedBox(width: 8),
        _socialIcon('𝕏'),
        const SizedBox(width: 8),
        _socialIcon('◎'),
      ]),
    ]);
  }

  Widget _socialIcon(String label) {
    return Container(
      width: 34, height: 34,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Center(child: Text(label,
          style: const TextStyle(fontSize: 13, color: Colors.white60))),
    );
  }

  Widget _footerCol(String title, List<String> items) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
        const SizedBox(height: 14),
        ...items.map((item) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: GestureDetector(
            onTap: () {},
            child: Text(item,
                style: const TextStyle(fontSize: 13, color: Colors.white54)),
          ),
        )),
      ],
    );
  }
}

// ── Data classes ─────────────────────────────────────────────────────────────

class _PanelData {
  final String imageUrl, title, badge;
  final int width, height;
  final double topOffset;
  _PanelData(this.imageUrl, this.title, this.badge, this.width, this.height, this.topOffset);
}

class _CatData {
  final String name, imageUrl;
  final IconData icon;
  _CatData(this.name, this.icon, this.imageUrl);
}

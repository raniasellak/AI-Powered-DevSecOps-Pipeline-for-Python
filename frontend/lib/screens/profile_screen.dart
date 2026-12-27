import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/ip_widgets.dart';
import 'login_screen.dart';
import 'members_screen.dart';
import 'invoices_screen.dart';
import 'stats_screen.dart';
import 'admin_screen.dart';
import 'payout_account_screen.dart';
import 'security_screen.dart';
import 'jobs_screen.dart';
import 'my_applications_screen.dart';
import 'missions_screen.dart';
import 'create_organisation_screen.dart';
import 'company_offers_screen.dart';
import 'edit_profile_screen.dart';
import 'freelancers_screen.dart';
import 'categories_screen.dart';

// ===========================================================================
// AppShell — layout principal après connexion avec BottomNavigationBar
// ===========================================================================
class AppShell extends StatefulWidget {
  const AppShell({super.key, this.initialTab = 0});
  final int initialTab;
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  late int _tab;

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab;
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final barBg = dark ? AppTheme.dbgWhite : AppTheme.bgWhite;
    final bdr   = dark ? AppTheme.dborder  : AppTheme.border;

    final tabs = [
      const HomeConnectedScreen(),
      const JobsScreen(),
      const FreelancersScreen(),
      const ProfileScreen(),
    ];

    return Scaffold(
      body: IndexedStack(index: _tab, children: tabs),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: barBg,
          border: Border(top: BorderSide(color: bdr, width: 1)),
          boxShadow: AppTheme.shadowMd,
        ),
        child: SafeArea(
          top: false,
          child: Row(
            children: [
              _tabBtn(context, 0, Icons.home_outlined, Icons.home, 'Accueil'),
              _tabBtn(context, 1, Icons.work_outline, Icons.work, 'Offres'),
              _tabBtn(context, 2, Icons.people_outline, Icons.people, 'Freelances'),
              _tabBtn(context, 3, Icons.person_outline, Icons.person, 'Profil'),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tabBtn(BuildContext ctx, int idx, IconData off, IconData on, String label) {
    final active = _tab == idx;
    final dark   = Theme.of(ctx).brightness == Brightness.dark;
    final clr    = active ? AppTheme.primary : (dark ? AppTheme.dtextMuted : AppTheme.textMuted);
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _tab = idx),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(active ? on : off, color: clr, size: 24),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(fontSize: 10, fontWeight: active ? FontWeight.w700 : FontWeight.w500, color: clr)),
          ]),
        ),
      ),
    );
  }
}

// ===========================================================================
// HomeConnectedScreen — accueil après connexion (offres réelles + navigation)
// ===========================================================================
class HomeConnectedScreen extends StatefulWidget {
  const HomeConnectedScreen({super.key});
  @override
  State<HomeConnectedScreen> createState() => _HomeConnectedScreenState();
}

class _HomeConnectedScreenState extends State<HomeConnectedScreen> {
  List<Map<String, dynamic>> _offers = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadOffers();
  }

  Future<void> _loadOffers() async {
    try {
      final data = await _fetchOffers();
      if (!mounted) return;
      setState(() { _offers = data; _loading = false; });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  static Future<List<Map<String, dynamic>>> _fetchOffers() async {
    try {
      final headers = await ApiService.authHeaders();
      final r = await http.get(
          Uri.parse('${ApiService.baseUrl}/offers'), headers: headers);
      if (r.statusCode == 200) {
        return (jsonDecode(r.body) as List).cast<Map<String, dynamic>>();
      }
    } catch (_) {}
    return [];
  }

  @override
  Widget build(BuildContext context) {
    final bg   = AppTheme.scaffoldBg(context);
    final surf = AppTheme.surface(context);
    final txt  = AppTheme.textColor(context);
    final mut  = AppTheme.textMutedColor(context);

    return Scaffold(
      backgroundColor: bg,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            floating: true,
            backgroundColor: surf,
            elevation: 0,
            title: ShaderMask(
              shaderCallback: (b) => AppTheme.primaryGradient.createShader(b),
              child: const Text('InvoicePay',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Colors.white)),
            ),
            actions: [
              const ThemeToggleBtn(),
              const SizedBox(width: 16),
            ],
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Bonjour 👋', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: txt)),
                const SizedBox(height: 4),
                Text('Trouvez des missions ou recrutez des talents', style: TextStyle(fontSize: 13, color: mut)),
                const SizedBox(height: 20),
                // Accès rapide
                Row(children: [
                  _quickCard(context, Icons.work, 'Offres', 'Toutes les missions', const Color(0xFF6C63FF),
                      () => _goTab(context, 1)),
                  const SizedBox(width: 12),
                  _quickCard(context, Icons.people, 'Freelances', 'Explorer les profils', const Color(0xFFFF6B35),
                      () => _goTab(context, 2)),
                  const SizedBox(width: 12),
                  _quickCard(context, Icons.category_outlined, 'Catégories', 'Par domaine', const Color(0xFF10B981),
                      () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CategoriesScreen()))),
                ]),
              ]),
            ),
          ),
          // Offres récentes depuis la DB
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
              child: Row(children: [
                Text('Offres récentes', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: txt)),
                const Spacer(),
                TextButton(
                  onPressed: () => _goTab(context, 1),
                  child: const Text('Voir tout', style: TextStyle(color: AppTheme.primary, fontSize: 12)),
                ),
              ]),
            ),
          ),
          if (_loading)
            const SliverToBoxAdapter(
              child: Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator(color: AppTheme.primary))),
            )
          else if (_offers.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Center(child: Text('Aucune offre pour le moment.', style: TextStyle(color: mut))),
              ),
            )
          else
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (_, i) => Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: _offerCard(context, _offers[i], txt, mut),
                ),
                childCount: _offers.length.clamp(0, 6),
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 20)),
        ],
      ),
    );
  }

  static void _goTab(BuildContext ctx, int tab) {
    final shell = ctx.findAncestorStateOfType<_AppShellState>();
    if (shell != null) shell.setState(() => shell._tab = tab);
  }

  Widget _quickCard(BuildContext ctx, IconData icon, String label, String sub, Color color, VoidCallback onTap) {
    final surf = AppTheme.surface(ctx);
    final bdr  = AppTheme.borderColor(ctx);
    final txt  = AppTheme.textColor(ctx);
    final mut  = AppTheme.textMutedColor(ctx);
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: surf,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: bdr),
            boxShadow: AppTheme.shadowSm,
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 36, height: 36,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(height: 8),
            Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: txt)),
            Text(sub, style: TextStyle(fontSize: 10, color: mut)),
          ]),
        ),
      ),
    );
  }

  Widget _offerCard(BuildContext ctx, Map<String, dynamic> o, Color txt, Color mut) {
    final surf = AppTheme.surface(ctx);
    final bdr  = AppTheme.borderColor(ctx);
    return GestureDetector(
      onTap: () => _goTab(ctx, 1),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: surf,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: bdr),
          boxShadow: AppTheme.shadowSm,
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: AppTheme.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(o['category'] as String? ?? 'Général',
                  style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppTheme.primary)),
            ),
            const Spacer(),
            Text('${o['budget'] ?? '—'} MAD', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppTheme.primary)),
          ]),
          const SizedBox(height: 8),
          Text(o['title'] as String? ?? '', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: txt)),
          if ((o['description'] as String?)?.isNotEmpty == true) ...[
            const SizedBox(height: 4),
            Text(o['description'] as String, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: mut, height: 1.4)),
          ],
        ]),
      ),
    );
  }
}

// ===========================================================================
// ProfileScreen — espace personnel (thème adaptatif, photo, navigation)
// ===========================================================================
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  Map<String, dynamic>? _user;
  bool _loading = true;
  String? _error;
  String? _orgId;
  bool _createPromptShown = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final user = await ApiService.getMe();
      if (!mounted) return;
      setState(() => _user = user);
      if (user['role'] == 'entreprise') {
        final orgs = await ApiService.getMyOrganisations();
        if (!mounted) return;
        setState(() => _orgId = orgs.isNotEmpty ? orgs.first['id'] as String : null);
        if (orgs.isEmpty && !_createPromptShown) {
          _createPromptShown = true;
          Navigator.push(context,
              MaterialPageRoute(builder: (_) => const CreateOrganisationScreen()));
        }
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _logout() async {
    await ApiService.logout();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(context,
        MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg   = dark ? AppTheme.dbg   : AppTheme.bg;
    if (_loading) return Scaffold(backgroundColor: bg, body: const Center(child: CircularProgressIndicator(color: AppTheme.primary)));
    if (_error != null) return _buildError(dark);
    return _buildMain(dark);
  }

  Widget _buildError(bool dark) {
    final bg  = dark ? AppTheme.dbg      : AppTheme.bg;
    final txt = dark ? AppTheme.dtext    : AppTheme.text;
    return Scaffold(
      backgroundColor: bg,
      body: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.error_outline, color: AppTheme.accent, size: 48),
          const SizedBox(height: 12),
          Text(_error!, style: const TextStyle(color: AppTheme.accent, fontSize: 14)),
          const SizedBox(height: 16),
          IPButton(onPressed: _load,
              child: Text('Réessayer', style: TextStyle(color: txt, fontWeight: FontWeight.bold))),
        ]),
      ),
    );
  }

  Widget _buildMain(bool dark) {
    final user = _user!;
    final email       = user['email'] as String;
    final role        = user['role'] as String;
    final emailVer    = user['is_email_verified'] as bool;
    final totp        = user['totp_enabled'] as bool;
    final displayName = user['display_name'] as String? ?? '';
    final avatarUrl   = user['avatar_url'] as String?;
    final bio         = user['bio'] as String?;
    final location    = user['location'] as String?;
    final skills      = user['skills'] as String?;
    final rate        = user['hourly_rate'] as String?;
    final name        = displayName.isNotEmpty ? displayName : email;
    final initial     = name.substring(0, 1).toUpperCase();

    final bg       = dark ? AppTheme.dbg      : AppTheme.bg;
    final surf     = dark ? AppTheme.dbgWhite : AppTheme.bgWhite;
    final txt      = dark ? AppTheme.dtext    : AppTheme.text;
    final mut      = dark ? AppTheme.dtextMuted : AppTheme.textMuted;
    final bdr      = dark ? AppTheme.dborder  : AppTheme.border;
    final hdrColors= role == 'entreprise'
        ? [const Color(0xFF1A1A2E), const Color(0xFF16213E)]
        : [const Color(0xFF0D2137), const Color(0xFF133153)];

    return Scaffold(
      backgroundColor: bg,
      body: SingleChildScrollView(
        child: Column(children: [
          // ── HEADER PROFIL ──────────────────────────────────────────────────
          Container(
            padding: const EdgeInsets.fromLTRB(20, 56, 20, 28),
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: hdrColors, begin: Alignment.topLeft, end: Alignment.bottomRight),
            ),
            child: Column(children: [
              // Top bar
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                ShaderMask(
                  shaderCallback: (b) => AppTheme.primaryGradient.createShader(b),
                  child: const Text('InvoicePay',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Colors.white)),
                ),
                Row(children: [
                  const ThemeToggleBtn(),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                      ),
                      child: const Icon(Icons.logout, color: Colors.white, size: 18),
                    ),
                    onPressed: _logout,
                  ),
                ]),
              ]),
              const SizedBox(height: 24),
              // Avatar cliquable
              GestureDetector(
                onTap: _openEdit,
                child: Stack(children: [
                  avatarUrl != null && avatarUrl.isNotEmpty
                      ? CircleAvatar(radius: 44, backgroundImage: NetworkImage(avatarUrl))
                      : CircleAvatar(
                          radius: 44,
                          backgroundColor: AppTheme.primary,
                          child: Text(initial,
                              style: const TextStyle(fontSize: 34, fontWeight: FontWeight.bold, color: Colors.white)),
                        ),
                  Positioned(
                    bottom: 0, right: 0,
                    child: Container(
                      padding: const EdgeInsets.all(5),
                      decoration: const BoxDecoration(color: AppTheme.primary, shape: BoxShape.circle),
                      child: const Icon(Icons.camera_alt, color: Colors.white, size: 12),
                    ),
                  ),
                ]),
              ),
              const SizedBox(height: 10),
              Text(name,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)),
              Text(email,
                  style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.6))),
              const SizedBox(height: 6),
              if (location != null && location.isNotEmpty)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.location_on, color: Colors.white54, size: 13),
                  const SizedBox(width: 3),
                  Text(location, style: const TextStyle(fontSize: 12, color: Colors.white60)),
                ]),
              const SizedBox(height: 10),
              // Badges rôle + statuts
              Wrap(spacing: 8, children: [
                _badge(role == 'admin' ? 'Admin' : role == 'entreprise' ? '🏢 Entreprise' : '💼 Freelance',
                    role == 'admin' ? AppTheme.dtext : role == 'entreprise' ? AppTheme.primary : AppTheme.teal),
                _badge(emailVer ? '✉ Vérifié' : '✉ Non vérifié',
                    emailVer ? AppTheme.success : AppTheme.warning),
                if (totp) _badge('🔐 MFA', AppTheme.success),
              ]),
              const SizedBox(height: 10),
              // Bouton Modifier profil
              OutlinedButton.icon(
                onPressed: _openEdit,
                icon: const Icon(Icons.edit, size: 15, color: Colors.white70),
                label: const Text('Modifier le profil', style: TextStyle(fontSize: 12, color: Colors.white70)),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Colors.white30),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                ),
              ),
            ]),
          ),

          // ── BIO / COMPÉTENCES ───────────────────────────────────────────────
          if ((bio != null && bio.isNotEmpty) || (skills != null && skills.isNotEmpty) || (rate != null && rate.isNotEmpty))
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: surf, borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: bdr),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (bio != null && bio.isNotEmpty) ...[
                    Text(bio, style: TextStyle(fontSize: 13, color: txt, height: 1.5)),
                    const SizedBox(height: 10),
                  ],
                  if (skills != null && skills.isNotEmpty) ...[
                    Wrap(spacing: 6, runSpacing: 6,
                        children: skills.split(',').map((s) => Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppTheme.primaryLight,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(s.trim(),
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppTheme.primary)),
                        )).toList()),
                    const SizedBox(height: 8),
                  ],
                  if (rate != null && rate.isNotEmpty)
                    Text('Tarif : $rate',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.primary)),
                ]),
              ),
            ),

          // ── STATISTIQUES ────────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Row(children: [
              Expanded(child: _statCard(surf, bdr, txt, mut, emailVer ? 'Vérifié' : 'Non vérifié',
                  'Email', emailVer ? Icons.verified : Icons.warning_amber, emailVer ? AppTheme.success : AppTheme.warning)),
              const SizedBox(width: 12),
              Expanded(child: _statCard(surf, bdr, txt, mut, totp ? 'Activé' : 'Désactivé',
                  'MFA', totp ? Icons.shield : Icons.shield_outlined, totp ? AppTheme.success : Colors.orange)),
              const SizedBox(width: 12),
              Expanded(child: _statCard(surf, bdr, txt, mut, _formatDate(user['created_at'] as String),
                  'Membre depuis', Icons.calendar_today, const Color(0xFF3B82F6))),
            ]),
          ),

          // ── ACTIONS ─────────────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
            child: Column(children: [
              // Entreprise : gestion org / membres
              if (role == 'entreprise') ...[
                _actionBtn(surf, bdr, txt, mut,
                  icon: Icons.business,
                  label: _orgId != null ? 'Gérer les membres' : 'Créer mon entreprise',
                  subtitle: _orgId != null ? 'Inviter et gérer les rôles' : 'Requis pour membres, offres et paiements',
                  colors: [AppTheme.primary, const Color(0xFF3B82F6)],
                  onTap: () async {
                    if (_orgId != null) {
                      await Navigator.push(context, MaterialPageRoute(builder: (_) => MembersScreen(orgId: _orgId)));
                    } else {
                      await Navigator.push(context, MaterialPageRoute(builder: (_) => const CreateOrganisationScreen()));
                    }
                    _load();
                  },
                ),
                const SizedBox(height: 10),
                _actionBtn(surf, bdr, txt, mut,
                  icon: Icons.post_add,
                  label: 'Offres et candidatures',
                  subtitle: 'Publier une offre, retenir un freelance',
                  colors: [AppTheme.secondary, const Color(0xFFFF8C42)],
                  onTap: () async {
                    // Les offres appartiennent à l'organisation : il faut d'abord la créer.
                    if (_orgId != null) {
                      await Navigator.push(context,
                          MaterialPageRoute(builder: (_) => CompanyOffersScreen(orgId: _orgId!)));
                    } else {
                      await Navigator.push(context,
                          MaterialPageRoute(builder: (_) => const CreateOrganisationScreen()));
                      _load();
                    }
                  },
                ),
                const SizedBox(height: 10),
              ],
              // Freelance : offres + candidatures
              if (role == 'freelance') ...[
                _actionBtn(surf, bdr, txt, mut,
                  icon: Icons.work_outline,
                  label: 'Offres de missions',
                  subtitle: 'Parcourir les offres et postuler',
                  colors: [AppTheme.primary, const Color(0xFF8B5CF6)],
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const JobsScreen())),
                ),
                const SizedBox(height: 10),
                _actionBtn(surf, bdr, txt, mut,
                  icon: Icons.send_outlined,
                  label: 'Mes candidatures',
                  subtitle: 'Suivre le statut de vos candidatures',
                  colors: [const Color(0xFF8B5CF6), const Color(0xFF3B82F6)],
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MyApplicationsScreen())),
                ),
                const SizedBox(height: 10),
                _actionBtn(surf, bdr, txt, mut,
                  icon: Icons.account_balance_outlined,
                  label: 'Compte de versement',
                  subtitle: 'IBAN protégé par MFA et délai de 48 h',
                  colors: [AppTheme.textMid, AppTheme.text],
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PayoutAccountScreen())),
                ),
                const SizedBox(height: 10),
              ],
              if (role == 'admin') ...[
                _actionBtn(surf, bdr, txt, mut,
                  icon: Icons.admin_panel_settings_outlined,
                  label: 'Administration',
                  subtitle: 'Comptes, transactions, fraude, journal d\'audit',
                  colors: [AppTheme.textMid, AppTheme.text],
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminScreen())),
                ),
                const SizedBox(height: 10),
              ],
              _actionBtn(surf, bdr, txt, mut,
                icon: Icons.assignment_outlined,
                label: 'Mes missions',
                subtitle: 'Livraison, confirmation, paiement',
                colors: [const Color(0xFFF59E0B), const Color(0xFFEF4444)],
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MissionsScreen())),
              ),
              const SizedBox(height: 10),
              _actionBtn(surf, bdr, txt, mut,
                icon: Icons.receipt_long,
                label: 'Mes factures',
                subtitle: 'Créer et suivre vos factures',
                colors: [const Color(0xFF00B09B), AppTheme.secondary],
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const InvoicesScreen())),
              ),
              const SizedBox(height: 10),
              _actionBtn(surf, bdr, txt, mut,
                icon: Icons.bar_chart,
                label: 'Statistiques',
                subtitle: 'Revenus, missions, analytics',
                colors: [const Color(0xFFf093fb), const Color(0xFFf5576c)],
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const StatsScreen())),
              ),
              const SizedBox(height: 10),
              _actionBtn(surf, bdr, txt, mut,
                icon: Icons.security,
                label: 'Sécurité',
                subtitle: 'MFA, mot de passe, sessions',
                colors: [const Color(0xFF4facfe), const Color(0xFF00f2fe)],
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SecurityScreen(user: _user!))),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  Future<void> _openEdit() async {
    final updated = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(builder: (_) => EditProfileScreen(user: _user!)),
    );
    if (updated != null) setState(() => _user = updated);
  }

  Widget _badge(String text, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.15),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: color.withValues(alpha: 0.4)),
    ),
    child: Text(text, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600)),
  );

  Widget _statCard(Color surf, Color bdr, Color txt, Color mut,
      String value, String title, IconData icon, Color color) =>
    Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: surf, borderRadius: BorderRadius.circular(14), border: Border.all(color: bdr)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(height: 8),
        Text(title, style: TextStyle(color: mut, fontSize: 10)),
        const SizedBox(height: 2),
        Text(value, style: TextStyle(color: txt, fontSize: 11, fontWeight: FontWeight.bold)),
      ]),
    );

  Widget _actionBtn(Color surf, Color bdr, Color txt, Color mut, {
    required IconData icon,
    required String label,
    required String subtitle,
    required List<Color> colors,
    required VoidCallback onTap,
  }) =>
    GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: surf,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: bdr),
          boxShadow: AppTheme.shadowSm,
        ),
        child: Row(children: [
          Container(
            width: 44, height: 44,
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: colors),
              borderRadius: BorderRadius.circular(12),
              boxShadow: [BoxShadow(color: colors[0].withValues(alpha: 0.35), blurRadius: 10)],
            ),
            child: Icon(icon, color: Colors.white, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(color: txt, fontWeight: FontWeight.bold, fontSize: 14)),
            Text(subtitle, style: TextStyle(color: mut, fontSize: 11)),
          ])),
          Icon(Icons.arrow_forward_ios, color: mut, size: 14),
        ]),
      ),
    );

  String _formatDate(String iso) {
    try {
      final d = DateTime.parse(iso).toLocal();
      return '${d.day.toString().padLeft(2,'0')}/${d.month.toString().padLeft(2,'0')}/${d.year}';
    } catch (_) { return iso; }
  }
}



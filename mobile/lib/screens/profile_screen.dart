import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/ip_widgets.dart';
import 'edit_profile_screen.dart';
import 'history_screen.dart';
import 'invoices_screen.dart';
import 'members_screen.dart';
import 'missions_screen.dart';
import 'my_applications_screen.dart';
import 'my_offers_screen.dart';
import 'offers_screen.dart';
import 'security_screen.dart';
import 'stats_screen.dart';

/// Accueil après connexion : compte et menu (repris de l'app web)
class ProfileScreen extends StatefulWidget {
  final ApiService api;
  const ProfileScreen({super.key, this.api = const ApiService()});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  Map<String, dynamic>? _user;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final user = await widget.api.getMe();
      if (mounted) setState(() { _user = user; _error = null; });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _logout() async {
    await AuthService().logout();
    if (!mounted) return;
    Navigator.pushNamedAndRemoveUntil(context, '/login', (_) => false);
  }

  Future<void> _open(Widget screen) async {
    await Navigator.push(
        context, MaterialPageRoute<void>(builder: (_) => screen));
    if (mounted) _load(); // le compte a pu changer (MFA, e-mail vérifié)
  }

  Future<void> _edit(Map<String, dynamic> user) async {
    final updated = await Navigator.push<Map<String, dynamic>>(
        context,
        MaterialPageRoute(
            builder: (_) => EditProfileScreen(api: widget.api, user: user)));
    if (updated != null && mounted) setState(() => _user = updated);
  }

  @override
  Widget build(BuildContext context) {
    final user = _user;
    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg(context),
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light, // en-tête sombre dans les deux thèmes
        child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            _header(user),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_error != null) ...[
                    ErrorBanner(_error!),
                    const SizedBox(height: 12),
                    OutlinedButton(
                        onPressed: _load, child: const Text('Réessayer')),
                  ] else if (user == null)
                    const Center(child: CircularProgressIndicator())
                  else ...[
                    ..._account(user),
                    const SizedBox(height: 12),
                    _publicProfile(user),
                    const SizedBox(height: 24),
                    ..._menu(user),
                  ],
                ],
              ),
            ),
          ],
        ),
      )),
    );
  }

  Widget _header(Map<String, dynamic>? user) {
    final email = user?['email'] as String? ?? '';
    final name = (user?['display_name'] as String?) ?? '';
    final title = name.isEmpty ? email : name;
    return Container(
      decoration: const BoxDecoration(gradient: AppTheme.darkBgGradient),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 8, 28),
          child: Column(children: [
            Row(children: [
              const IPLogo(size: 28),
              const Spacer(),
              const ThemeToggleBtn(),
              IconButton(
                icon: const Icon(Icons.logout, color: Colors.white70),
                tooltip: 'Déconnexion',
                onPressed: _logout,
              ),
            ]),
            const SizedBox(height: 20),
            Container(
              width: 76,
              height: 76,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: AppTheme.primaryGradient,
                shape: BoxShape.circle,
                boxShadow: AppTheme.shadowPrimary,
              ),
              child: Text(title.isEmpty ? '' : title[0].toUpperCase(),
                  style: const TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w800,
                      color: Colors.white)),
            ),
            const SizedBox(height: 14),
            Text(title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: Colors.white)),
            if (name.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(email,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, color: Colors.white70)),
            ],
          ]),
        ),
      ),
    );
  }

  List<Widget> _account(Map<String, dynamic> user) {
    final verified = user['is_email_verified'] == true;
    final mfa = user['totp_enabled'] == true;
    final company = user['role'] == 'entreprise';
    return [
      Row(children: [
        Expanded(
            child: _info(
                'E-mail',
                verified ? 'Vérifié' : 'Non vérifié',
                verified ? Icons.verified : Icons.warning_amber,
                verified ? AppTheme.success : AppTheme.accent)),
        const SizedBox(width: 12),
        Expanded(
            child: _info(
                'MFA',
                mfa ? 'Activée' : 'Désactivée',
                mfa ? Icons.shield : Icons.shield_outlined,
                mfa ? AppTheme.success : AppTheme.warning)),
      ]),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(
            child: _info(
                'Rôle',
                switch (user['role']) {
                  'entreprise' => 'Entreprise',
                  'admin' => 'Admin',
                  _ => 'Freelance',
                },
                company ? Icons.business : Icons.person,
                AppTheme.primary)),
        const SizedBox(width: 12),
        Expanded(
            child: _info(
                'Membre depuis',
                formatDate(user['created_at'] as String?),
                Icons.calendar_today,
                const Color(0xFF3B82F6))),
      ]),
    ];
  }

  /// Profil public : bio, ville, tarif et compétences, avec « Modifier ».
  Widget _publicProfile(Map<String, dynamic> user) {
    String text(String key) => (user[key] as String? ?? '').trim();
    final skills = text('skills')
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final details = [
      if (text('location').isNotEmpty) (Icons.location_on_outlined, text('location')),
      if (text('hourly_rate').isNotEmpty) (Icons.payments_outlined, text('hourly_rate')),
    ];
    final muted = AppTheme.textMutedColor(context);
    final empty = text('bio').isEmpty && details.isEmpty && skills.isEmpty;
    return IPCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Text('Profil public',
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textColor(context))),
            ),
            TextButton.icon(
              onPressed: () => _edit(user),
              icon: const Icon(Icons.edit_outlined, size: 16),
              label: const Text('Modifier'),
            ),
          ]),
          if (empty)
            Text('Ajoutez une bio, votre ville, vos compétences et votre tarif.',
                style: TextStyle(fontSize: 13, color: muted)),
          if (text('bio').isNotEmpty)
            Text(text('bio'),
                style: TextStyle(
                    fontSize: 13, color: AppTheme.textColor(context))),
          for (final (icon, value) in details) ...[
            const SizedBox(height: 6),
            Row(children: [
              Icon(icon, size: 16, color: AppTheme.primary),
              const SizedBox(width: 6),
              Expanded(
                  child: Text(value,
                      style: TextStyle(fontSize: 13, color: muted))),
            ]),
          ],
          if (skills.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final skill in skills)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppTheme.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(skill,
                      style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.primary)),
                ),
            ]),
          ],
        ],
      ),
    );
  }

  Widget _info(String label, String value, IconData icon, Color color) =>
      IPCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 10),
            Text(label,
                style: TextStyle(
                    fontSize: 12, color: AppTheme.textMutedColor(context))),
            const SizedBox(height: 2),
            Text(value,
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textColor(context))),
          ],
        ),
      );

  List<Widget> _menu(Map<String, dynamic> user) => [
        if (user['role'] == 'entreprise') ...[
          _entry(
            Icons.group,
            'Gérer les membres',
            'Inviter, gérer les rôles',
            const [AppTheme.primary, Color(0xFF3B82F6)],
            () => MembersScreen(api: widget.api, userId: user['id'] as String),
          ),
          _entry(
            Icons.work_outline,
            'Mes offres',
            'Publier une offre, choisir un freelance',
            const [AppTheme.primary, Color(0xFF8B5CF6)],
            () => MyOffersScreen(api: widget.api, userId: user['id'] as String),
          ),
        ],
        if (user['role'] == 'freelance') ...[
          _entry(
            Icons.work_outline,
            'Offres de missions',
            'Parcourir les offres et postuler',
            const [AppTheme.primary, Color(0xFF8B5CF6)],
            () => OffersScreen(api: widget.api),
          ),
          _entry(
            Icons.send_outlined,
            'Mes candidatures',
            'Suivre le statut de vos candidatures',
            const [Color(0xFF8B5CF6), Color(0xFF3B82F6)],
            () => MyApplicationsScreen(api: widget.api),
          ),
        ],
        _entry(
          Icons.assignment_outlined,
          'Mes missions',
          'Livraison, confirmation, paiement',
          const [Color(0xFFF59E0B), Color(0xFFEF4444)],
          () => MissionsScreen(api: widget.api, userId: user['id'] as String),
        ),
        _entry(
          Icons.receipt_long,
          'Mes factures',
          'Suivre vos factures et créer un lien de paiement',
          const [Color(0xFF00B09B), AppTheme.success],
          () => InvoicesScreen(api: widget.api),
        ),
        _entry(
          Icons.history,
          'Historique',
          'Missions payées et preuves',
          const [AppTheme.secondary, Color(0xFFFF8C42)],
          () => HistoryScreen(api: widget.api),
        ),
        _entry(
          Icons.bar_chart,
          'Statistiques',
          'Revenus et factures',
          const [Color(0xFFF093FB), Color(0xFFF5576C)],
          () => StatsScreen(api: widget.api),
        ),
        _entry(
          Icons.security,
          'Sécurité',
          'MFA, mot de passe, e-mail',
          const [Color(0xFF4FACFE), Color(0xFF00C6FB)],
          () => SecurityScreen(api: widget.api, user: user),
        ),
      ];

  Widget _entry(IconData icon, String label, String subtitle,
          List<Color> colors, Widget Function() screen) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: GestureDetector(
          onTap: () => _open(screen()),
          child: IPCard(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: colors),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label,
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textColor(context))),
                    Text(subtitle,
                        style: TextStyle(
                            fontSize: 12,
                            color: AppTheme.textMutedColor(context))),
                  ],
                ),
              ),
              Icon(Icons.arrow_forward_ios,
                  size: 14, color: AppTheme.textMutedColor(context)),
            ]),
          ),
        ),
      );
}

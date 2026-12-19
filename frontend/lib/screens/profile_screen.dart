import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/ip_widgets.dart';
import 'login_screen.dart';
import 'members_screen.dart';
import 'invoices_screen.dart';
import 'stats_screen.dart';
import 'security_screen.dart';
import 'jobs_screen.dart';
import 'my_applications_screen.dart';
import 'missions_screen.dart';
import 'create_organisation_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with SingleTickerProviderStateMixin {
  Map<String, dynamic>? _user;
  bool _loading = true;
  String? _error;
  String? _orgId;
  bool _createPromptShown = false;
  late AnimationController _fadeCtrl;
  late Animation<double> _fadeAnim;

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 600));
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
    _load();
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final user = await ApiService.getMe();
      setState(() => _user = user);
      _fadeCtrl.forward();

      // Compte entreprise : détecte l'absence d'organisation pour
      // proposer « Créer mon entreprise » dès la première connexion.
      if (user['role'] == 'entreprise') {
        final orgs = await ApiService.getMyOrganisations();
        if (!mounted) return;
        setState(() {
          _orgId = orgs.isNotEmpty ? orgs.first['id'] as String : null;
        });
        if (orgs.isEmpty && !_createPromptShown) {
          _createPromptShown = true;
          Navigator.push(context, MaterialPageRoute(
              builder: (_) => const CreateOrganisationScreen()));
        }
      }
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _logout() async {
    await ApiService.logout();
    if (!mounted) return;
    Navigator.pushReplacement(context,
        MaterialPageRoute(builder: (_) => const LoginScreen()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bg,
      body: _loading
            ? const Center(child: CircularProgressIndicator(color: AppTheme.primary))
            : _error != null
                ? _buildError()
                : FadeTransition(opacity: _fadeAnim, child: _buildDashboard()),
    );
  }

  Widget _buildError() {
    return Center(
      child: IPCard(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.error_outline, color: AppTheme.accent, size: 48),
          const SizedBox(height: 12),
          Text(_error!, style: const TextStyle(color: AppTheme.accent)),
          const SizedBox(height: 16),
          IPButton(
            onPressed: _load,
            child: const Text('RÃ©essayer',
                style: TextStyle(color: AppTheme.text, fontWeight: FontWeight.bold)),
          ),
        ]),
      ),
    );
  }

  Widget _buildDashboard() {
    final user = _user!;
    final email = user['email'] as String;
    final role = user['role'] as String;
    final emailVerified = user['is_email_verified'] as bool;
    final totpEnabled = user['totp_enabled'] as bool;
    final initial = email.substring(0, 1).toUpperCase();

    return SingleChildScrollView(
      child: Column(
        children: [
          // â”€â”€ Header â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
          Container(
            padding: const EdgeInsets.fromLTRB(24, 60, 24, 32),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF1A1A2E), Color(0xFF16213E)],
                end: Alignment.bottomCenter,
                begin: Alignment.topCenter,
              ),
            ),
            child: Column(
              children: [
                // Top bar
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    ShaderMask(
                      shaderCallback: (b) =>
                          AppTheme.primaryGradient.createShader(b),
                      child: const Text('InvoicePay',
                          style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                              color: AppTheme.text)),
                    ),
                    IconButton(
                      icon: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppTheme.textMuted,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(Icons.logout,
                            color: Colors.black.withValues(alpha: 0.7), size: 20),
                      ),
                      onPressed: _logout,
                    ),
                  ],
                ),
                const SizedBox(height: 28),
                // Avatar
                Container(
                  width: 80, height: 80,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                        colors: [AppTheme.primary, Color(0xFF3B82F6)]),
                    shape: BoxShape.circle,
                    boxShadow: [BoxShadow(
                        color: AppTheme.primary.withValues(alpha: 0.4),
                        blurRadius: 20)],
                  ),
                  child: Center(
                    child: Text(initial,
                        style: const TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.text)),
                  ),
                ),
                const SizedBox(height: 14),
                Text(email,
                    style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.text)),
                const SizedBox(height: 8),
                _roleBadge(role),
              ],
            ),
          ),

          // â”€â”€ Stats Cards â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(child: _statCard('Email', emailVerified ? 'VÃ©rifiÃ©' : 'Non vÃ©rifiÃ©',
                        emailVerified ? Icons.verified : Icons.warning_amber,
                        emailVerified ? AppTheme.secondary : AppTheme.accent)),
                    const SizedBox(width: 12),
                    Expanded(child: _statCard('MFA', totpEnabled ? 'ActivÃ©' : 'DÃ©sactivÃ©',
                        totpEnabled ? Icons.shield : Icons.shield_outlined,
                        totpEnabled ? AppTheme.secondary : Colors.orange)),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: _statCard('RÃ´le', role.toUpperCase(),
                        role == 'entreprise' ? Icons.business : Icons.person,
                        AppTheme.primary)),
                    const SizedBox(width: 12),
                    Expanded(child: _statCard('Membre depuis',
                        _formatDate(user['created_at'] as String),
                        Icons.calendar_today, const Color(0xFF3B82F6))),
                  ],
                ),

                const SizedBox(height: 24),

                // â”€â”€ Actions â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
                if (role == 'entreprise') ...[
                  if (_orgId != null)
                    _actionButton(
                      icon: Icons.group,
                      label: 'GÃ©rer les membres',
                      subtitle: 'Inviter, gÃ©rer les rÃ´les',
                      colors: [AppTheme.primary, const Color(0xFF3B82F6)],
                      onTap: () async {
                        await Navigator.push(context, MaterialPageRoute(
                            builder: (_) => MembersScreen(orgId: _orgId)));
                        _load();
                      },
                    )
                  else
                    _actionButton(
                      icon: Icons.add_business,
                      label: 'Créer mon entreprise',
                      subtitle: 'Requis pour membres, offres et paiements',
                      colors: [AppTheme.primary, const Color(0xFF3B82F6)],
                      onTap: () async {
                        await Navigator.push(context, MaterialPageRoute(
                            builder: (_) => const CreateOrganisationScreen()));
                        _load();
                      },
                    ),
                  const SizedBox(height: 12),
                ],
                if (role == 'freelance') ...[
                  _actionButton(
                    icon: Icons.work_outline,
                    label: 'Offres de missions',
                    subtitle: 'Parcourir les offres et postuler',
                    colors: [AppTheme.primary, const Color(0xFF8B5CF6)],
                    onTap: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => const JobsScreen())),
                  ),
                  const SizedBox(height: 12),
                  _actionButton(
                    icon: Icons.send_outlined,
                    label: 'Mes candidatures',
                    subtitle: 'Suivre le statut de vos candidatures',
                    colors: [const Color(0xFF8B5CF6), const Color(0xFF3B82F6)],
                    onTap: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => const MyApplicationsScreen())),
                  ),
                  const SizedBox(height: 12),
                ],
                _actionButton(
                  icon: Icons.assignment_outlined,
                  label: 'Mes missions',
                  subtitle: 'Livraison, confirmation, paiement',
                  colors: [const Color(0xFFF59E0B), const Color(0xFFEF4444)],
                  onTap: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => const MissionsScreen())),
                ),
                const SizedBox(height: 12),
                _actionButton(
                  icon: Icons.receipt_long,
                  label: 'Mes factures',
                  subtitle: 'CrÃ©er et suivre vos factures',
                  colors: [const Color(0xFF00B09B), AppTheme.secondary],
                  onTap: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => const InvoicesScreen())),
                ),
                const SizedBox(height: 12),
                _actionButton(
                  icon: Icons.bar_chart,
                  label: 'Statistiques',
                  subtitle: 'Revenus, missions, analytics',
                  colors: [const Color(0xFFf093fb), const Color(0xFFf5576c)],
                  onTap: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => const StatsScreen())),
                ),
                const SizedBox(height: 12),
                _actionButton(
                  icon: Icons.security,
                  label: 'SÃ©curitÃ©',
                  subtitle: 'MFA, mot de passe, sessions',
                  colors: [const Color(0xFF4facfe), const Color(0xFF00f2fe)],
                  onTap: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => SecurityScreen(user: _user!))),
                ),
                const SizedBox(height: 32),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _roleBadge(String role) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: role == 'entreprise'
              ? [AppTheme.primary, const Color(0xFF3B82F6)]
              : [const Color(0xFF00B09B), AppTheme.secondary],
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        role == 'entreprise' ? 'ðŸ¢ Entreprise' : 'ðŸ’¼ Freelance',
        style: const TextStyle(
            color: AppTheme.text, fontWeight: FontWeight.w600, fontSize: 13),
      ),
    );
  }

  Widget _statCard(String title, String value, IconData icon, Color color) {
    return IPCard(
      padding: const EdgeInsets.all(16),
      borderRadius: 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 10),
          Text(title,
              style: TextStyle(
                  color: AppTheme.textMuted, fontSize: 12)),
          const SizedBox(height: 2),
          Text(value,
              style: const TextStyle(
                  color: AppTheme.text,
                  fontSize: 14,
                  fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget _actionButton({
    required IconData icon,
    required String label,
    required String subtitle,
    required List<Color> colors,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: const LinearGradient(
            colors: [Color(0x33FFFFFF), Color(0x11FFFFFF)],
          ),
          border: Border.all(color: AppTheme.textMuted),
        ),
        child: Row(
          children: [
            Container(
              width: 46, height: 46,
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: colors),
                borderRadius: BorderRadius.circular(12),
                boxShadow: [BoxShadow(
                    color: colors[0].withValues(alpha: 0.4), blurRadius: 12)],
              ),
              child: Icon(icon, color: AppTheme.text, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: const TextStyle(
                          color: AppTheme.text,
                          fontWeight: FontWeight.bold,
                          fontSize: 15)),
                  Text(subtitle,
                      style: TextStyle(
                          color: AppTheme.textMuted,
                          fontSize: 12)),
                ],
              ),
            ),
            Icon(Icons.arrow_forward_ios,
                color: AppTheme.textMuted, size: 16),
          ],
        ),
      ),
    );
  }

  String _formatDate(String iso) {
    try {
      final dt = DateTime.parse(iso).toLocal();
      return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
    } catch (_) {
      return iso;
    }
  }
}

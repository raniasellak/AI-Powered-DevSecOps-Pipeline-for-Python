import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/ip_widgets.dart';

class MembersScreen extends StatefulWidget {
  final String? orgId;
  const MembersScreen({super.key, this.orgId});
  @override
  State<MembersScreen> createState() => _MembersScreenState();
}

class _MembersScreenState extends State<MembersScreen> {
  final _orgIdCtrl = TextEditingController();
  final _inviteEmailCtrl = TextEditingController();
  final _inviteFormKey = GlobalKey<FormState>();
  List<dynamic> _members = [];
  Map<String, dynamic>? _org;
  bool _loading = false;
  bool _orgLoaded = false;
  bool _inviting = false;
  String? _error;
  String _inviteRole = 'manager';

  @override
  void initState() {
    super.initState();
    // Pré-remplissage depuis l'écran « Créer mon entreprise »
    // ou depuis le profil (organisation déjà existante).
    if (widget.orgId != null && widget.orgId!.isNotEmpty) {
      _orgIdCtrl.text = widget.orgId!;
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadOrg());
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => _autoLoadMyOrg());
    }
  }

  Future<void> _autoLoadMyOrg() async {
    try {
      final orgs = await ApiService.getMyOrganisations();
      if (!mounted || orgs.isEmpty) return;
      _orgIdCtrl.text = (orgs.first['id'] as String?) ?? '';
      if (_orgIdCtrl.text.isNotEmpty) await _loadOrg();
    } catch (_) {}
  }

  Future<void> _loadOrg() async {
    final id = _orgIdCtrl.text.trim();
    if (id.isEmpty) return;
    setState(() { _loading = true; _error = null; _orgLoaded = false; });
    try {
      final org = await ApiService.getOrganisation(id);
      final members = await ApiService.getMembers(id);
      setState(() { _org = org; _members = members; _orgLoaded = true; });
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _invite() async {
    if (!_inviteFormKey.currentState!.validate()) return;
    setState(() => _inviting = true);
    try {
      await ApiService.inviteMember(
          _orgIdCtrl.text.trim(), _inviteEmailCtrl.text.trim(), _inviteRole);
      _inviteEmailCtrl.clear();
      await _loadOrg();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: const Text('âœ… Membre invitÃ©'),
          backgroundColor: AppTheme.secondary,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: AppTheme.accent,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ));
      }
    } finally {
      if (mounted) setState(() => _inviting = false);
    }
  }

  Future<void> _remove(String memberId) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: AppTheme.bgCard,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.person_remove, color: AppTheme.accent, size: 48),
            const SizedBox(height: 14),
            const Text('Retirer ce membre ?',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold,
                    color: AppTheme.text)),
            const SizedBox(height: 8),
            Text('Cette action est irrÃ©versible.',
                style: TextStyle(color: AppTheme.textMuted)),
            const SizedBox(height: 24),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: AppTheme.textMuted),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  child: Text('Annuler',
                      style: TextStyle(color: Colors.black.withValues(alpha: 0.7))),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: IPButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  height: 44,
                  colors: [AppTheme.accent, const Color(0xFFFF4081)],
                  child: const Text('Retirer',
                      style: TextStyle(color: AppTheme.text,
                          fontWeight: FontWeight.bold)),
                ),
              ),
            ]),
          ]),
        ),
      ),
    );
    if (ok != true) return;
    try {
      await ApiService.removeMember(_orgIdCtrl.text.trim(), memberId);
      await _loadOrg();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: AppTheme.accent,
        ));
      }
    }
  }

  @override
  void dispose() {
    _orgIdCtrl.dispose();
    _inviteEmailCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
          child: Column(
            children: [
              // AppBar custom
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Row(
                  children: [
                    IconButton(
                      icon: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppTheme.textMuted,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.arrow_back, color: AppTheme.text, size: 20),
                      ),
                      onPressed: () => Navigator.pop(context),
                    ),
                    const SizedBox(width: 12),
                    const Text('Gestion des membres',
                        style: TextStyle(fontSize: 20,
                            fontWeight: FontWeight.bold, color: AppTheme.text)),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      // â”€â”€ Chercher org â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
                      IPCard(
                        padding: const EdgeInsets.all(16),
                        borderRadius: 16,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Identifiant organisation',
                                style: TextStyle(
                                    color: AppTheme.textMuted,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600)),
                            const SizedBox(height: 8),
                            Row(children: [
                              Expanded(
                                child: TextField(
                                  controller: _orgIdCtrl,
                                  style: const TextStyle(color: AppTheme.text, fontSize: 13),
                                  decoration: InputDecoration(
                                    hintText: 'UUID de l\'organisation',
                                    hintStyle: TextStyle(
                                        color: AppTheme.textMuted,
                                        fontSize: 13),
                                    prefixIcon: const Icon(Icons.business,
                                        color: AppTheme.primary, size: 20),
                                    filled: true,
                                    fillColor: AppTheme.bg,
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide(
                                          color: AppTheme.border),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide(
                                          color: AppTheme.border),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: const BorderSide(
                                          color: AppTheme.primary, width: 2),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              IPButton(
                                onPressed: _loading ? null : _loadOrg,
                                height: 50,
                                child: _loading
                                    ? const SizedBox(width: 20, height: 20,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2, color: AppTheme.text))
                                    : const Icon(Icons.search, color: AppTheme.text),
                              ),
                            ]),
                            if (_error != null) ...[
                              const SizedBox(height: 8),
                              Text(_error!,
                                  style: const TextStyle(
                                      color: AppTheme.accent, fontSize: 12)),
                            ],
                          ],
                        ),
                      ),

                      if (_orgLoaded && _org != null) ...[
                        const SizedBox(height: 14),
                        // â”€â”€ Org info â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                                colors: [AppTheme.primary, Color(0xFF3B82F6)]),
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [BoxShadow(
                                color: AppTheme.primary.withValues(alpha: 0.3),
                                blurRadius: 16)],
                          ),
                          child: Row(children: [
                            const Icon(Icons.business, color: Colors.white, size: 32),
                            const SizedBox(width: 12),
                            Expanded(child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(_org!['name'] as String,
                                    style: const TextStyle(
                                        fontSize: 16, fontWeight: FontWeight.bold,
                                        color: Colors.white)),
                                Text('${_members.length} membre(s)',
                                    style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 12)),
                              ],
                            )),
                          ]),
                        ),

                        const SizedBox(height: 14),
                        // â”€â”€ Liste membres â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
                        IPCard(
                          padding: const EdgeInsets.all(16),
                          borderRadius: 16,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text('Membres',
                                      style: TextStyle(
                                          color: AppTheme.text,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16)),
                                  IconButton(
                                    icon: Icon(Icons.refresh,
                                        color: Colors.black.withValues(alpha: 0.54), size: 20),
                                    onPressed: _loadOrg,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              if (_members.isEmpty)
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 20),
                                  child: Center(child: Text('Aucun membre',
                                      style: TextStyle(
                                          color: AppTheme.textMuted))),
                                )
                              else
                                ...(_members.map((m) => _memberTile(m))),
                            ],
                          ),
                        ),

                        const SizedBox(height: 14),
                        // â”€â”€ Inviter â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
                        IPCard(
                          padding: const EdgeInsets.all(16),
                          borderRadius: 16,
                          child: Form(
                            key: _inviteFormKey,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Row(children: [
                                  Icon(Icons.person_add,
                                      color: AppTheme.secondary, size: 20),
                                  SizedBox(width: 8),
                                  Text('Inviter un membre',
                                      style: TextStyle(
                                          color: AppTheme.text,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16)),
                                ]),
                                const SizedBox(height: 14),
                                IPTextField(
                                  controller: _inviteEmailCtrl,
                                  label: 'Email du membre',
                                  icon: Icons.email_outlined,
                                  keyboardType: TextInputType.emailAddress,
                                  validator: (v) {
                                    if (v == null || v.isEmpty) return 'Requis';
                                    if (!v.contains('@')) return 'Email invalide';
                                    return null;
                                  },
                                ),
                                const SizedBox(height: 12),
                                // RÃ´le chips
                                Row(children: [
                                  _inviteRoleChip('manager', 'Manager'),
                                  const SizedBox(width: 10),
                                  _inviteRoleChip('finance', 'Finance'),
                                ]),
                                const SizedBox(height: 16),
                                IPButton(
                                  onPressed: _inviting ? null : _invite,
                                  colors: [
                                    const Color(0xFF00B09B), AppTheme.secondary],
                                  child: _inviting
                                      ? const SizedBox(width: 20, height: 20,
                                          child: CircularProgressIndicator(
                                              strokeWidth: 2, color: AppTheme.text))
                                      : const Row(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            Icon(Icons.send, color: AppTheme.text, size: 18),
                                            SizedBox(width: 8),
                                            Text('Envoyer l\'invitation',
                                                style: TextStyle(
                                                    color: AppTheme.text,
                                                    fontWeight: FontWeight.bold)),
                                          ],
                                        ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
    );
  }
  Widget _memberTile(Map<String, dynamic> m) {
    final role = (m['org_role'] as String?) ?? 'manager';
    final displayName = (m['display_name'] as String?)?.trim();
    final email = (m['email'] as String?)?.trim();
    final rawId = (m['user_id'] as String?) ?? '';
    final shortId = rawId.length >= 8 ? rawId.substring(0, 8).toUpperCase() : rawId;
    final label = (displayName != null && displayName.isNotEmpty)
        ? displayName
        : (email != null && email.isNotEmpty ? email : 'User $shortId');
    final color = role == 'owner'
        ? AppTheme.primary
        : role == 'manager'
            ? AppTheme.secondary
            : Colors.orange;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.border),
      ),
      child: Row(children: [
        Container(
          width: 40, height: 40,
          decoration: BoxDecoration(
            gradient: LinearGradient(
                colors: [color, color.withValues(alpha: 0.6)]),
            shape: BoxShape.circle,
          ),
          child: Center(child: Text(label.substring(0, 1).toUpperCase(),
              style: const TextStyle(color: Colors.white,
                  fontWeight: FontWeight.bold))),
        ),
        const SizedBox(width: 12),
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: const TextStyle(color: AppTheme.text, fontSize: 13,
                    fontWeight: FontWeight.w600)),
            if (email != null && email.isNotEmpty && email != label)
              Text(email,
                  style: const TextStyle(color: AppTheme.textMuted, fontSize: 11)),
            Text(role.toUpperCase(),
                style: TextStyle(color: color, fontSize: 11,
                    fontWeight: FontWeight.bold)),
          ],
        )),
        if (role != 'owner')
          IconButton(
            icon: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: AppTheme.accent.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.person_remove,
                  color: AppTheme.accent, size: 16),
            ),
            onPressed: () => _remove(m['id'] as String),
          ),
      ]),
    );
  }

  Widget _inviteRoleChip(String value, String label) {
    final selected = _inviteRole == value;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _inviteRole = value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            gradient: selected
                ? const LinearGradient(
                    colors: [AppTheme.secondary, Color(0xFF00B09B)])
                : null,
            color: selected ? null : AppTheme.bg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected
                  ? AppTheme.secondary
                  : AppTheme.border,
            ),
          ),
          child: Center(child: Text(label,
              style: TextStyle(
                  color: selected ? Colors.white : AppTheme.text,
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.bold : FontWeight.normal))),
        ),
      ),
    );
  }
}



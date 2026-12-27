import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../services/organisation_store.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_widgets.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/ip_widgets.dart';

const _roles = {
  'owner': ('Propriétaire', AppTheme.primary),
  'manager': ('Manager', AppTheme.success),
  'finance': ('Finance', AppTheme.warning),
};

/// Membres d'une organisation : choisir l'une de ses organisations, la créer,
/// inviter, retirer. La dernière ouverte est rouverte au retour sur l'écran.
class MembersScreen extends StatefulWidget {
  final ApiService api;
  final String userId;
  const MembersScreen(
      {super.key, this.api = const ApiService(), required this.userId});

  @override
  State<MembersScreen> createState() => _MembersScreenState();
}

class _MembersScreenState extends State<MembersScreen> {
  final _orgName = TextEditingController();
  final _email = TextEditingController();
  final _inviteKey = GlobalKey<FormState>();
  String _role = 'manager';
  List<Map<String, dynamic>> _orgs = [];
  bool _orgsLoaded = false;
  Map<String, dynamic>? _org;
  List<Map<String, dynamic>> _members = [];
  bool _loading = false;
  String? _error;

  bool get _isOwner => _org?['owner_id'] == widget.userId;

  @override
  void initState() {
    super.initState();
    _run(_loadOrganisations);
  }

  @override
  void dispose() {
    _orgName.dispose();
    _email.dispose();
    super.dispose();
  }

  /// Charge « mes organisations » et ouvre la dernière utilisée, sinon la
  /// première. [select] : organisation à ouvrir (celle qu'on vient de créer).
  Future<void> _loadOrganisations({String? select}) async {
    final orgs = await widget.api.getMyOrganisations();
    if (!mounted) return;
    setState(() { _orgs = orgs; _orgsLoaded = true; });
    if (orgs.isEmpty) return;
    final ids = orgs.map((o) => o['id'] as String).toList();
    final last = await OrganisationStore.last(widget.userId);
    await _open(select ?? (ids.contains(last) ? last! : ids.first));
  }

  /// Lance une action : une seule à la fois, erreur affichée en haut.
  Future<void> _run(Future<void> Function() action, {String? success}) async {
    if (_loading) return;
    // Le champ oublie le focus, sinon le clavier se rouvre après une fenêtre.
    FocusManager.instance.primaryFocus
        ?.unfocus(disposition: UnfocusDisposition.previouslyFocusedChild);
    setState(() { _loading = true; _error = null; });
    try {
      await action();
      if (mounted && success != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(success)));
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open(String id) async {
    final org = await widget.api.getOrganisation(id);
    final members = await widget.api.getMembers(id);
    await OrganisationStore.save(widget.userId, id);
    if (mounted) setState(() { _org = org; _members = members; });
  }


  void _create() {
    final name = _orgName.text.trim();
    if (name.length < 2) {
      setState(() => _error = 'Donnez un nom d\'au moins 2 caractères.');
      return;
    }
    _run(() async {
      final org = await widget.api.createOrganisation(name);
      _orgName.clear();
      await _loadOrganisations(select: org['id'] as String);
    }, success: 'Organisation créée');
  }

  void _invite() {
    if (!_inviteKey.currentState!.validate()) return;
    final id = _org!['id'] as String;
    _run(() async {
      await widget.api.inviteMember(id, _email.text.trim(), _role);
      _email.clear();
      await _open(id);
    }, success: 'Membre ajouté');
  }

  Future<void> _remove(String memberId) async {
    if (!await confirm(context, 'Retirer ce membre de l\'organisation ?',
            action: 'Retirer') ||
        !mounted) {
      return;
    }
    final id = _org!['id'] as String;
    await _run(() async {
      await widget.api.removeMember(id, memberId);
      await _open(id);
    }, success: 'Membre retiré');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppTheme.scaffoldBg(context),
        appBar: AppBar(title: const Text('Gestion des membres')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_error != null) ...[
              ErrorBanner(_error!),
              const SizedBox(height: 14),
            ],
            if (_orgsLoaded)
              _section('Mes organisations', [
                if (_orgs.isEmpty)
                  Text('Aucune organisation. Créez-en une ci-dessous.',
                      style: TextStyle(
                          fontSize: 13,
                          color: AppTheme.textMutedColor(context))),
                for (final o in _orgs) _orgTile(o),
              ]),
            if (_org != null) ...[
              _section('${_org!['name']} · ${_members.length} membre(s)',
                  [for (final m in _members) _memberTile(m)]),
              if (_isOwner) _inviteForm(),
            ],
            _section('Créer une organisation', [
              IPTextField(
                  controller: _orgName,
                  label: 'Nom de l\'organisation',
                  icon: Icons.add_business_outlined),
              const SizedBox(height: 12),
              SubmitButton('Créer', loading: _loading, onPressed: _create),
            ]),
          ],
        ),
      );

  Widget _section(String title, List<Widget> children) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: IPCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                container: true,
                header: true,
                child: Text(title,
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textColor(context))),
              ),
              const SizedBox(height: 12),
              ...children,
            ],
          ),
        ),
      );

  Widget _orgTile(Map<String, dynamic> org) {
    final selected = org['id'] == _org?['id'];
    final owner = org['owner_id'] == widget.userId;
    // Material transparent : l'effet du toucher reste visible sur la carte.
    return Material(
        type: MaterialType.transparency,
        child: ListTile(
      contentPadding: EdgeInsets.zero,
      selected: selected,
      leading: Icon(selected ? Icons.business : Icons.business_outlined,
          color: AppTheme.primary),
      title: Text(org['name'] as String,
          style: TextStyle(
              fontSize: 14,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: AppTheme.textColor(context))),
      subtitle: Text(owner ? 'Propriétaire' : 'Membre',
          style: TextStyle(
              fontSize: 12, color: AppTheme.textMutedColor(context))),
      trailing: selected
          ? const Icon(Icons.check_circle, color: AppTheme.primary, size: 20)
          : null,
      onTap: selected || _loading
          ? null
          : () => _run(() => _open(org['id'] as String)),
    ));
  }

  Widget _inviteForm() => _section('Inviter un membre', [
        Form(
          key: _inviteKey,
          child: IPTextField(
            controller: _email,
            label: 'E-mail du membre',
            icon: Icons.email_outlined,
            keyboardType: TextInputType.emailAddress,
            validator: (v) =>
                (v ?? '').contains('@') ? null : 'E-mail invalide',
          ),
        ),
        const SizedBox(height: 12),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'manager', label: Text('Manager')),
            ButtonSegment(value: 'finance', label: Text('Finance')),
          ],
          selected: {_role},
          onSelectionChanged: (v) => setState(() => _role = v.first),
        ),
        const SizedBox(height: 12),
        SubmitButton('Inviter', loading: _loading, onPressed: _invite),
      ]);

  Widget _memberTile(Map<String, dynamic> member) {
    final role = member['org_role'] as String;
    final (label, color) = _roles[role] ?? (role, AppTheme.textMuted);
    final userId = member['user_id'] as String;
    // L'API ne renvoie pas l'e-mail des membres, seulement leur identifiant.
    final name = userId == widget.userId
        ? 'Vous'
        : 'Utilisateur ${userId.substring(0, 8).toUpperCase()}';
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        backgroundColor: color.withValues(alpha: 0.15),
        child: Text(label[0],
            style: TextStyle(color: color, fontWeight: FontWeight.w800)),
      ),
      title: Text(name,
          style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppTheme.textColor(context))),
      subtitle: Text(label, style: TextStyle(fontSize: 12, color: color)),
      trailing: _isOwner && role != 'owner'
          ? IconButton(
              icon: const Icon(Icons.person_remove_outlined,
                  color: AppTheme.accent, size: 20),
              tooltip: 'Retirer $name',
              onPressed:
                  _loading ? null : () => _remove(member['id'] as String),
            )
          : null,
    );
  }
}

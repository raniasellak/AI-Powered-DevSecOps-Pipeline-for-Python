import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_widgets.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/ip_widgets.dart';

final _uuid = RegExp(r'^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$');

const _roles = {
  'owner': ('Propriétaire', AppTheme.primary),
  'manager': ('Manager', AppTheme.success),
  'finance': ('Finance', AppTheme.warning),
};

/// Membres d'une organisation : créer l'organisation, inviter, retirer.
///
/// L'API n'a pas de route « mes organisations » : on ouvre l'organisation par
/// son identifiant, et l'app garde le dernier pour ne pas le retaper.
class MembersScreen extends StatefulWidget {
  final ApiService api;
  final String userId;
  const MembersScreen(
      {super.key, this.api = const ApiService(), required this.userId});

  @override
  State<MembersScreen> createState() => _MembersScreenState();
}

class _MembersScreenState extends State<MembersScreen> {
  static const _storage = FlutterSecureStorage();
  final _orgId = TextEditingController();
  final _orgName = TextEditingController();
  final _email = TextEditingController();
  final _inviteKey = GlobalKey<FormState>();
  String _role = 'manager';
  Map<String, dynamic>? _org;
  List<Map<String, dynamic>> _members = [];
  bool _loading = false;
  String? _error;

  String get _storageKey => 'organisation_${widget.userId}';
  bool get _isOwner => _org?['owner_id'] == widget.userId;

  @override
  void initState() {
    super.initState();
    _openLast();
  }

  @override
  void dispose() {
    _orgId.dispose();
    _orgName.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _openLast() async {
    final id = await _storage.read(key: _storageKey);
    if (id != null && mounted && _orgId.text.isEmpty) {
      _orgId.text = id;
      await _run(() => _open(id));
    }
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
    await _storage.write(key: _storageKey, value: id);
    if (mounted) setState(() { _org = org; _members = members; });
  }

  void _search() {
    final id = _orgId.text.trim();
    if (!_uuid.hasMatch(id)) {
      setState(() => _error = 'Cet identifiant n\'est pas valide.');
      return;
    }
    setState(() { _org = null; _members = []; });
    _run(() => _open(id));
  }

  void _create() {
    final name = _orgName.text.trim();
    if (name.length < 2) {
      setState(() => _error = 'Donnez un nom d\'au moins 2 caractères.');
      return;
    }
    _run(() async {
      final org = await widget.api.createOrganisation(name);
      _orgId.text = org['id'] as String;
      _orgName.clear();
      await _open(_orgId.text);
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
            _section('Ouvrir une organisation', [
              IPTextField(
                  controller: _orgId,
                  label: 'Identifiant de l\'organisation',
                  icon: Icons.business),
              const SizedBox(height: 12),
              SubmitButton('Ouvrir', loading: _loading, onPressed: _search),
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

import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_widgets.dart';
import '../widgets/ip_widgets.dart';

/// Champs du profil public, avec la longueur maximale acceptée par l'API.
const profileFields = [
  (
    'display_name',
    'Nom affiché',
    Icons.person_outline,
    120,
    1,
    'ex : Ikram Ezziouani'
  ),
  (
    'bio',
    'Bio',
    Icons.notes_outlined,
    500,
    3,
    'Décrivez-vous en quelques lignes'
  ),
  (
    'location',
    'Ville / Pays',
    Icons.location_on_outlined,
    120,
    1,
    'ex : Rabat, Maroc'
  ),
  (
    'skills',
    'Compétences',
    Icons.auto_awesome_outlined,
    500,
    2,
    'ex : Flutter, Python (séparées par des virgules)'
  ),
  (
    'hourly_rate',
    'Tarif horaire',
    Icons.payments_outlined,
    20,
    1,
    'ex : 300 MAD/h'
  ),
];

/// Modification du profil public (nom, bio, ville, compétences, tarif).
///
/// Renvoie le compte mis à jour par le serveur, ou null si rien n'a changé.
class EditProfileScreen extends StatefulWidget {
  final ApiService api;
  final Map<String, dynamic> user;
  const EditProfileScreen(
      {super.key, this.api = const ApiService(), required this.user});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final _fields = {
    for (final (key, _, _, _, _, _) in profileFields)
      key: TextEditingController(text: widget.user[key] as String? ?? ''),
  };
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// Seuls les champs modifiés sont envoyés ; un champ vidé est effacé.
  Map<String, String?> _changes() => {
        for (final MapEntry(:key, value: c) in _fields.entries)
          if (c.text.trim() != (widget.user[key] as String? ?? ''))
            key: c.text.trim().isEmpty ? null : c.text.trim(),
      };

  Future<void> _save() async {
    if (_loading) return;
    final changes = _changes();
    if (changes.isEmpty) {
      Navigator.pop(context);
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final user = await widget.api.updateProfile(changes);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Profil enregistré')));
      Navigator.pop(context, user);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppTheme.scaffoldBg(context),
        appBar: AppBar(title: const Text('Modifier le profil')),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text('Ces informations sont visibles par les entreprises.',
                style: TextStyle(
                    fontSize: 13, color: AppTheme.textMutedColor(context))),
            const SizedBox(height: 16),
            if (_error != null) ...[
              ErrorBanner(_error!),
              const SizedBox(height: 14),
            ],
            for (final (key, label, icon, max, lines, hint)
                in profileFields) ...[
              IPTextField(
                controller: _fields[key]!,
                label: label,
                icon: icon,
                hint: hint,
                maxLength: max,
                maxLines: lines,
              ),
              const SizedBox(height: 14),
            ],
            const SizedBox(height: 6),
            SubmitButton('Enregistrer', loading: _loading, onPressed: _save),
          ],
        ),
      );
}

import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_widgets.dart';
import '../widgets/ip_widgets.dart';
import '../widgets/password_fields.dart';

/// Changement du mot de passe par l'utilisateur connecté.
///
/// Le serveur vérifie le mot de passe actuel et déconnecte toutes les autres
/// sessions ; cet appareil reçoit de nouveaux jetons et reste connecté.
class ChangePasswordScreen extends StatefulWidget {
  final ApiService api;
  const ChangePasswordScreen({super.key, this.api = const ApiService()});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _new = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loading || !_formKey.currentState!.validate()) return;
    if (_new.text == _current.text) {
      setState(
          () => _error = 'Choisissez un mot de passe différent de l\'actuel.');
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await widget.api.changePassword(_current.text, _new.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'Mot de passe modifié. Vos autres sessions sont déconnectées.')));
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      _current.clear();
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppTheme.scaffoldBg(context),
        appBar: AppBar(title: const Text('Changer de mot de passe')),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                  'Toutes vos autres sessions (web, autres appareils) seront '
                  'déconnectées.',
                  style: TextStyle(
                      fontSize: 13, color: AppTheme.textMutedColor(context))),
              const SizedBox(height: 16),
              if (_error != null) ...[
                ErrorBanner(_error!),
                const SizedBox(height: 14),
              ],
              PasswordField(
                controller: _current,
                label: 'Mot de passe actuel',
                validator: (v) => (v ?? '').isEmpty
                    ? 'Entrez votre mot de passe actuel'
                    : null,
              ),
              const SizedBox(height: 14),
              NewPasswordFields(
                  controller: _new, label: 'Nouveau mot de passe'),
              const SizedBox(height: 20),
              SubmitButton('Changer le mot de passe',
                  loading: _loading, onPressed: _submit),
            ],
          ),
        ),
      );
}

import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../widgets/auth_widgets.dart';
import '../widgets/ip_widgets.dart';

/// Deuxième étape de la connexion, pour les comptes protégés par la MFA.
class MfaScreen extends StatefulWidget {
  final String tempToken;
  final AuthService auth;
  const MfaScreen({super.key, required this.tempToken, required this.auth});

  @override
  State<MfaScreen> createState() => _MfaScreenState();
}

class _MfaScreenState extends State<MfaScreen> {
  final _code = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loading) return;
    if (_code.text.length != 6) {
      setState(() => _error = '6 digits required');
      return;
    }
    setState(() { _loading = true; _error = null; });
    try {
      await widget.auth.validateMfa(widget.tempToken, _code.text);
      if (!mounted) return;
      Navigator.pushNamedAndRemoveUntil(context, '/profile', (_) => false);
    } on AuthException catch (e) {
      _code.clear();
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => AuthPage(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const AuthTitle('Two-Factor Authentication',
                'Enter the 6-digit code from your authenticator app'),
            CodeField(controller: _code, onComplete: _submit),
            if (_error != null) ...[
              const SizedBox(height: 14),
              ErrorBanner(_error!),
            ],
            const SizedBox(height: 20),
            SubmitButton('Verify', loading: _loading, onPressed: _submit),
          ],
        ),
      );
}

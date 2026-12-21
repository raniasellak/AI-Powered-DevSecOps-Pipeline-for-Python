import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_widgets.dart';
import '../widgets/ip_widgets.dart';
import 'change_password_screen.dart';
import 'forgot_password_screen.dart';
import 'verify_email_screen.dart';

class SecurityScreen extends StatefulWidget {
  final ApiService api;
  final Map<String, dynamic> user;
  const SecurityScreen(
      {super.key, this.api = const ApiService(), required this.user});

  @override
  State<SecurityScreen> createState() => _SecurityScreenState();
}

class _SecurityScreenState extends State<SecurityScreen> {
  late bool _mfa = widget.user['totp_enabled'] == true;
  late final bool _verified = widget.user['is_email_verified'] == true;
  String get _email => widget.user['email'] as String;

  void _snack(String text) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(text)));

  void _open(Widget screen) => Navigator.push(
      context, MaterialPageRoute<void>(builder: (_) => screen));

  Future<void> _toggleMfa() async {
    String? secret;
    if (!_mfa) {
      try {
        secret = await widget.api.setupMfa();
      } on ApiException catch (e) {
        if (mounted) _snack(e.message);
        return;
      }
      if (!mounted) return;
    }
    final done = await showDialog<bool>(
      context: context,
      builder: (_) => _MfaDialog(api: widget.api, secret: secret),
    );
    if (done != true || !mounted) return;
    setState(() => _mfa = !_mfa);
    _snack(_mfa ? 'MFA activée' : 'MFA désactivée');
  }

  Future<void> _resend() async {
    try {
      await widget.api.resendVerification();
      if (!mounted) return;
      _snack('E-mail de vérification envoyé');
      _open(VerifyEmailScreen(api: widget.api));
    } on ApiException catch (e) {
      if (mounted) _snack(e.message);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppTheme.scaffoldBg(context),
        appBar: AppBar(title: const Text('Sécurité')),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            _score(),
            const SizedBox(height: 20),
            _tile(
              icon: _mfa ? Icons.shield : Icons.shield_outlined,
              color: _mfa ? AppTheme.success : AppTheme.warning,
              title: 'Application d\'authentification',
              subtitle: _mfa
                  ? 'Activée : un code est demandé à la connexion'
                  : 'Désactivée',
              onTap: _toggleMfa,
              trailing: Switch(value: _mfa, onChanged: (_) => _toggleMfa()),
            ),
            _tile(
              icon: Icons.password,
              color: AppTheme.primary,
              title: 'Changer de mot de passe',
              subtitle: 'Avec votre mot de passe actuel',
              onTap: () => _open(ChangePasswordScreen(api: widget.api)),
              trailing: const Icon(Icons.arrow_forward_ios, size: 14),
            ),
            _tile(
              icon: Icons.lock_reset,
              color: AppTheme.secondary,
              title: 'Mot de passe oublié',
              subtitle: 'Recevoir un lien par e-mail',
              onTap: () =>
                  _open(ForgotPasswordScreen(api: widget.api, email: _email)),
              trailing: const Icon(Icons.arrow_forward_ios, size: 14),
            ),
            _tile(
              icon: _verified
                  ? Icons.verified_outlined
                  : Icons.warning_amber_outlined,
              color: _verified ? AppTheme.success : AppTheme.warning,
              title: _email,
              subtitle: _verified ? 'E-mail vérifié' : 'E-mail non vérifié',
              trailing: _verified
                  ? null
                  : TextButton(
                      onPressed: _resend, child: const Text('Vérifier')),
            ),
          ],
        ),
      );

  Widget _score() {
    final points = 1 + (_verified ? 1 : 0) + (_mfa ? 1 : 0);
    final (label, color) = switch (points) {
      3 => ('Excellent', AppTheme.success),
      2 => ('Bon', AppTheme.warning),
      _ => ('Faible', AppTheme.accent),
    };
    return IPCard(
      child: Row(children: [
        SizedBox(
          width: 60,
          height: 60,
          child: Stack(fit: StackFit.expand, children: [
            CircularProgressIndicator(
                value: points / 3,
                strokeWidth: 5,
                color: color,
                backgroundColor: AppTheme.borderColor(context)),
            Center(
                child: Text('${points * 100 ~/ 3}%',
                    style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.w800,
                        fontSize: 13))),
          ]),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Niveau de sécurité : $label',
                  style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: AppTheme.textColor(context))),
              const SizedBox(height: 4),
              Text(
                  points == 3
                      ? 'Votre compte est bien protégé.'
                      : [
                          if (!_mfa) 'Activez la MFA.',
                          if (!_verified) 'Vérifiez votre e-mail.',
                        ].join(' '),
                  style: TextStyle(
                      fontSize: 12, color: AppTheme.textMutedColor(context))),
            ],
          ),
        ),
      ]),
    );
  }

  Widget _tile(
          {required IconData icon,
          required Color color,
          required String title,
          required String subtitle,
          VoidCallback? onTap,
          Widget? trailing}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: GestureDetector(
          onTap: onTap,
          child: IPCard(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                          color: AppTheme.textColor(context))),
                  Text(subtitle,
                      style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.textMutedColor(context))),
                ],
              ),
            ),
            if (trailing != null) trailing,
          ]),
        )),
      );
}

/// Activation ([secret] fourni) ou désactivation de la MFA, avec un code.
class _MfaDialog extends StatefulWidget {
  final ApiService api;
  final String? secret;
  const _MfaDialog({required this.api, this.secret});

  @override
  State<_MfaDialog> createState() => _MfaDialogState();
}

class _MfaDialogState extends State<_MfaDialog> {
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
      setState(() => _error = 'Entrez les 6 chiffres.');
      return;
    }
    setState(() { _loading = true; _error = null; });
    try {
      widget.secret == null
          ? await widget.api.disableMfa(_code.text)
          : await widget.api.confirmMfa(_code.text);
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      _code.clear();
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final secret = widget.secret;
    return AlertDialog(
      scrollable: true,
      title: Text(secret == null ? 'Désactiver la MFA' : 'Activer la MFA'),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (secret != null) ...[
            const Text('1. Ajoutez cette clé dans Google Authenticator ou Authy :'),
            Row(children: [
              Expanded(
                child: SelectableText(secret,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppTheme.primary,
                        letterSpacing: 1.5)),
              ),
              IconButton(
                icon: const Icon(Icons.copy, size: 18),
                tooltip: 'Copier la clé',
                onPressed: () => Clipboard.setData(ClipboardData(text: secret)),
              ),
            ]),
            const SizedBox(height: 8),
          ],
          Text(secret == null
              ? 'Entrez un code pour confirmer :'
              : '2. Entrez le code à 6 chiffres :'),
          const SizedBox(height: 10),
          CodeField(controller: _code, onComplete: _submit),
          if (_error != null) ...[
            const SizedBox(height: 12),
            ErrorBanner(_error!),
          ],
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler')),
        FilledButton(
            onPressed: _loading ? null : _submit,
            child: Text(secret == null ? 'Désactiver' : 'Activer')),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';
import 'ip_widgets.dart';

/// Extrait le jeton d'un lien reçu par e-mail (ou du jeton seul) ; null si
/// non reconnu. L'adresse du lien est ignorée : l'app n'appelle que son API.
String? extractEmailToken(String input) =>
    RegExp(r'(?:^|[?&]token=)([\w-]+\.[\w-]+\.[\w-]+)$')
        .firstMatch(input.trim())
        ?.group(1);

String? validateEmail(String? v) {
  if (v == null || v.trim().isEmpty) return 'Email required';
  return v.contains('@') ? null : 'Invalid email';
}

/// Revient au premier écran (connexion, ou profil si déjà connecté).
void backToStart(BuildContext context) =>
    Navigator.popUntil(context, (route) => route.isFirst);

/// Page de compte de l'app web : logo centré et carte.
class AuthPage extends StatelessWidget {
  final Widget child;
  const AuthPage({super.key, required this.child});

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppTheme.scaffoldBg(context),
        appBar: AppBar(),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(children: [
                const IPLogo(size: 38),
                const SizedBox(height: 28),
                IPCard(elevated: true, child: child),
              ]),
            ),
          ),
        ),
      );
}

class AuthTitle extends StatelessWidget {
  final String title;
  final String subtitle;
  const AuthTitle(this.title, this.subtitle, {super.key});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textColor(context))),
          const SizedBox(height: 6),
          Text(subtitle,
              style: TextStyle(
                  fontSize: 13.5,
                  height: 1.5,
                  color: AppTheme.textMutedColor(context))),
          const SizedBox(height: 24),
        ],
      );
}

/// Bouton principal, avec une roue pendant l'envoi.
class SubmitButton extends StatelessWidget {
  final String label;
  final bool loading;
  final VoidCallback? onPressed;
  const SubmitButton(this.label,
      {super.key, this.loading = false, required this.onPressed});

  @override
  Widget build(BuildContext context) => Semantics(
      container: true, // bouton à part pour les lecteurs d'écran
      button: true,
      child: IPButton(
        onPressed: loading ? null : onPressed,
        child: loading
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white))
            : Text(label,
                style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Colors.white)),
      ));
}

/// Code à 6 chiffres de l'application d'authentification.
class CodeField extends StatelessWidget {
  final TextEditingController controller;
  final VoidCallback onComplete;
  const CodeField(
      {super.key, required this.controller, required this.onComplete});

  @override
  Widget build(BuildContext context) => TextField(
        controller: controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        maxLength: 6,
        textAlign: TextAlign.center,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        style: const TextStyle(
            fontSize: 26, letterSpacing: 10, fontWeight: FontWeight.w700),
        decoration: InputDecoration(
          counterText: '',
          hintText: '000000',
          hintStyle:
              TextStyle(color: AppTheme.textMuted.withValues(alpha: 0.35)),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
        onChanged: (v) {
          if (v.length == 6) onComplete();
        },
      );
}

/// Écran de succès : icône, message et suite possible.
class AuthSuccess extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final List<Widget> actions;
  const AuthSuccess(
      {super.key,
      required this.icon,
      required this.title,
      required this.message,
      required this.actions});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(
                gradient:
                    LinearGradient(colors: [AppTheme.success, AppTheme.teal]),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: Colors.white, size: 36),
            ),
          ),
          const SizedBox(height: 20),
          Text(title,
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textColor(context))),
          const SizedBox(height: 8),
          Text(message,
              textAlign: TextAlign.center,
              style: TextStyle(
                  height: 1.6, color: AppTheme.textMutedColor(context))),
          const SizedBox(height: 24),
          ...actions,
        ],
      );
}

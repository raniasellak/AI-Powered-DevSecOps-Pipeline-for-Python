import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'ip_widgets.dart';

/// Champ mot de passe avec le bouton « afficher ».
class PasswordField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final String? Function(String?) validator;

  /// Touche Entrée du clavier : valide le formulaire si fourni.
  final VoidCallback? onSubmitted;
  const PasswordField(
      {super.key,
      required this.controller,
      required this.label,
      required this.validator,
      this.onSubmitted});

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _obscure = true;

  @override
  Widget build(BuildContext context) => IPTextField(
        controller: widget.controller,
        label: widget.label,
        icon: Icons.lock_outline,
        obscure: _obscure,
        textInputAction:
            widget.onSubmitted == null ? null : TextInputAction.done,
        onSubmitted: widget.onSubmitted == null
            ? null
            : (_) => widget.onSubmitted!(),
        suffix: IconButton(
          icon: Icon(
              _obscure
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
              color: AppTheme.textMuted,
              size: 20),
          onPressed: () => setState(() => _obscure = !_obscure),
        ),
        validator: widget.validator,
      );
}

/// Nouveau mot de passe, règles de sécurité en direct et confirmation.
class NewPasswordFields extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  const NewPasswordFields(
      {super.key, required this.controller, required this.label});

  @override
  State<NewPasswordFields> createState() => _NewPasswordFieldsState();
}

class _NewPasswordFieldsState extends State<NewPasswordFields> {
  final _confirm = TextEditingController();

  @override
  void dispose() {
    _confirm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PasswordField(
            controller: widget.controller,
            label: widget.label,
            validator: (v) => PasswordRules(v ?? '').isValid
                ? null
                : 'Password does not meet all the rules',
          ),
          ValueListenableBuilder(
            valueListenable: widget.controller,
            builder: (_, value, __) => value.text.isEmpty
                ? const SizedBox.shrink()
                : _Strength(PasswordRules(value.text)),
          ),
          const SizedBox(height: 14),
          PasswordField(
            controller: _confirm,
            label: 'Confirm password',
            validator: (v) =>
                v == widget.controller.text ? null : 'Passwords do not match',
          ),
        ],
      );
}

/// Règles de mot de passe de l'app web.
class PasswordRules {
  final Map<String, bool> checks;
  PasswordRules(String password)
      : checks = {
          '12+ chars': password.length >= 12,
          'Uppercase': password.contains(RegExp(r'[A-Z]')),
          'Lowercase': password.contains(RegExp(r'[a-z]')),
          'Number': password.contains(RegExp(r'[0-9]')),
          'Special char': password
              .contains(RegExp(r'[!@#$%^&*(),.?":{}|<>_\-+=\[\]\\\/~`]')),
        };

  int get score => checks.values.where((ok) => ok).length;
  bool get isValid => score == checks.length;
}

class _Strength extends StatelessWidget {
  final PasswordRules rules;
  const _Strength(this.rules);

  @override
  Widget build(BuildContext context) {
    final score = rules.score;
    final color = rules.isValid
        ? AppTheme.success
        : score < 3
            ? AppTheme.accent
            : AppTheme.warning;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            for (var i = 0; i < 5; i++)
              Expanded(
                child: Container(
                  height: 4,
                  margin: EdgeInsets.only(right: i < 4 ? 4 : 0),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(2),
                    color: i < score ? color : AppTheme.borderColor(context),
                  ),
                ),
              ),
          ]),
          const SizedBox(height: 8),
          Wrap(spacing: 10, runSpacing: 6, children: [
            for (final MapEntry(key: label, value: ok) in rules.checks.entries)
              Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(
                    ok
                        ? Icons.check_circle_outline
                        : Icons.radio_button_unchecked,
                    size: 13,
                    color: ok ? AppTheme.success : AppTheme.textMuted),
                const SizedBox(width: 4),
                Text(label,
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: ok ? AppTheme.success : AppTheme.textMuted)),
              ]),
          ]),
        ],
      ),
    );
  }
}

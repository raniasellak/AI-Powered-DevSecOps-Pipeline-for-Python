import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Analyse la force d'un mot de passe et retourne un score + liste de règles.
class PasswordRules {
  final bool hasMinLength;   // ≥ 12 caractères
  final bool hasUppercase;   // au moins 1 majuscule
  final bool hasLowercase;   // au moins 1 minuscule
  final bool hasDigit;       // au moins 1 chiffre
  final bool hasSpecial;     // au moins 1 caractère spécial

  const PasswordRules({
    required this.hasMinLength,
    required this.hasUppercase,
    required this.hasLowercase,
    required this.hasDigit,
    required this.hasSpecial,
  });

  static PasswordRules of(String password) {
    return PasswordRules(
      hasMinLength: password.length >= 12,
      hasUppercase: password.contains(RegExp(r'[A-Z]')),
      hasLowercase: password.contains(RegExp(r'[a-z]')),
      hasDigit:     password.contains(RegExp(r'[0-9]')),
      hasSpecial:   password.contains(RegExp(r'[!@#$%^&*(),.?":{}|<>_\-+=\[\]\\\/~`]')),
    );
  }

  int get score => [hasMinLength, hasUppercase, hasLowercase, hasDigit, hasSpecial]
      .where((r) => r)
      .length;

  bool get isValid => score == 5;

  /// Retourne un message d'erreur si invalide, null sinon.
  String? get errorMessage {
    if (isValid) return null;
    final missing = <String>[];
    if (!hasMinLength) missing.add('12 caractères minimum');
    if (!hasUppercase) missing.add('1 majuscule');
    if (!hasLowercase) missing.add('1 minuscule');
    if (!hasDigit)     missing.add('1 chiffre');
    if (!hasSpecial)   missing.add('1 caractère spécial');
    return 'Requis : ${missing.join(', ')}';
  }
}

/// Widget indicateur de force affiché sous le champ mot de passe.
class PasswordStrengthIndicator extends StatelessWidget {
  final String password;

  const PasswordStrengthIndicator({super.key, required this.password});

  @override
  Widget build(BuildContext context) {
    if (password.isEmpty) return const SizedBox.shrink();

    final rules = PasswordRules.of(password);
    final score = rules.score;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        // Barre de progression
        Row(
          children: List.generate(5, (i) {
            final filled = i < score;
            final color = _barColor(score);
            return Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                height: 4,
                margin: EdgeInsets.only(right: i < 4 ? 4 : 0),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(2),
                  color: filled ? color : Colors.white.withValues(alpha: 0.1),
                ),
              ),
            );
          }),
        ),
        const SizedBox(height: 10),
        // Règles en temps réel
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            _RuleChip(label: '12 car.', ok: rules.hasMinLength),
            _RuleChip(label: '1 MAJ', ok: rules.hasUppercase),
            _RuleChip(label: '1 min', ok: rules.hasLowercase),
            _RuleChip(label: '1 chiffre', ok: rules.hasDigit),
            _RuleChip(label: '1 spécial', ok: rules.hasSpecial),
          ],
        ),
        const SizedBox(height: 4),
        // Label de force
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: Text(
            _label(score),
            key: ValueKey(score),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: _barColor(score),
            ),
          ),
        ),
      ],
    );
  }

  Color _barColor(int score) {
    switch (score) {
      case 0:
      case 1: return AppTheme.accent;
      case 2: return Colors.orange;
      case 3: return Colors.amber;
      case 4: return const Color(0xFF8BC34A);
      default: return AppTheme.secondary;
    }
  }

  String _label(int score) {
    switch (score) {
      case 0:
      case 1: return 'Très faible';
      case 2: return 'Faible';
      case 3: return 'Moyen';
      case 4: return 'Fort';
      default: return 'Très fort ✓';
    }
  }
}

class _RuleChip extends StatelessWidget {
  final String label;
  final bool ok;

  const _RuleChip({required this.label, required this.ok});

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: ok
            ? AppTheme.secondary.withValues(alpha: 0.15)
            : Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: ok
              ? AppTheme.secondary.withValues(alpha: 0.5)
              : Colors.white.withValues(alpha: 0.1),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            ok ? Icons.check_circle : Icons.radio_button_unchecked,
            size: 11,
            color: ok ? AppTheme.secondary : Colors.white38,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: ok ? AppTheme.secondary : Colors.white38,
            ),
          ),
        ],
      ),
    );
  }
}

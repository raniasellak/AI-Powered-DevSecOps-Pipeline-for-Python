/// Composants UI réutilisables — thème clair/sombre InvoicePay
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_theme.dart';

// ═══════════════════════════════════════════════════════════
//  THEME TOGGLE BUTTON  🌙 / ☀️
// ═══════════════════════════════════════════════════════════

class ThemeToggleBtn extends StatelessWidget {
  const ThemeToggleBtn({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Tooltip(
      message: dark ? 'Switch to Light mode' : 'Switch to Dark mode',
      child: GestureDetector(
        onTap: toggleTheme,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          width: 42, height: 24,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: dark ? AppTheme.primary : AppTheme.border,
            borderRadius: BorderRadius.circular(12),
          ),
          child: AnimatedAlign(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeInOut,
            alignment: dark ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              width: 20, height: 20,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.15), blurRadius: 4)],
              ),
              child: Center(
                child: Text(dark ? '🌙' : '☀️', style: const TextStyle(fontSize: 11)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════
//  LOGO
// ═══════════════════════════════════════════════════════════

class IPLogo extends StatelessWidget {
  final double size;
  final bool showText;
  final bool textDark;
  const IPLogo({super.key, this.size = 36, this.showText = true, this.textDark = true});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size, height: size,
          decoration: BoxDecoration(
            gradient: AppTheme.primaryGradient,
            borderRadius: BorderRadius.circular(size * 0.25),
            boxShadow: [BoxShadow(color: AppTheme.primary.withValues(alpha: 0.3), blurRadius: 10, offset: const Offset(0, 3))],
          ),
          child: Stack(alignment: Alignment.center, children: [
            Icon(Icons.receipt_long, color: Colors.white, size: size * 0.5),
            Positioned(
              bottom: size * 0.07, right: size * 0.07,
              child: Container(
                width: size * 0.3, height: size * 0.3,
                decoration: BoxDecoration(color: AppTheme.teal, shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 1)),
                child: Icon(Icons.check, color: Colors.white, size: size * 0.17),
              ),
            ),
          ]),
        ),
        if (showText) ...[
          SizedBox(width: size * 0.28),
          ShaderMask(
            shaderCallback: (b) => AppTheme.primaryGradient.createShader(b),
            child: Text('InvoicePay',
                style: TextStyle(fontFamily: 'Inter', fontSize: size * 0.56,
                    fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: -0.5)),
          ),
        ],
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════
//  ADAPTIVE CARD (light/dark aware)
// ═══════════════════════════════════════════════════════════

class IPCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets? padding;
  final double borderRadius;
  final Color? color;
  final bool elevated;
  final bool hover;

  const IPCard({super.key, required this.child, this.padding,
      this.borderRadius = 16, this.color, this.elevated = false, this.hover = false});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = color ?? (dark ? AppTheme.dbgWhite : AppTheme.bgWhite);
    final bdr = dark ? AppTheme.dborder : AppTheme.border;
    return Container(
      padding: padding ?? const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: bdr, width: 1.5),
        boxShadow: elevated
            ? (dark ? AppTheme.shadowDark : AppTheme.shadowMd)
            : AppTheme.shadowSm,
      ),
      child: child,
    );
  }
}

// ═══════════════════════════════════════════════════════════
//  TEXT FIELD
// ═══════════════════════════════════════════════════════════

class IPTextField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final IconData icon;
  final bool obscure;
  final Widget? suffix;
  final TextInputType? keyboardType;
  final String? Function(String?)? validator;
  final void Function(String)? onChanged;
  final int? maxLength;
  final List<TextInputFormatter>? inputFormatters;
  final String? hint;
  final void Function(String)? onSubmitted;

  const IPTextField({super.key, required this.controller, required this.label,
      required this.icon, this.obscure = false, this.suffix, this.keyboardType,
      this.validator, this.onChanged, this.maxLength, this.inputFormatters, this.hint,
      this.onSubmitted});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final txtColor = dark ? AppTheme.dtext : AppTheme.text;
    final hintColor = dark ? AppTheme.dtextMuted : AppTheme.textMuted;
    final fillColor = dark ? AppTheme.dbgCard : AppTheme.bgWhite;
    final bdrColor = dark ? AppTheme.dborder : AppTheme.border;
    return TextFormField(
      controller: controller,
      obscureText: obscure,
      keyboardType: keyboardType,
      maxLength: maxLength,
      onChanged: onChanged,
      onFieldSubmitted: onSubmitted,
      inputFormatters: inputFormatters,
      style: TextStyle(color: txtColor, fontSize: 14, fontFamily: 'Inter'),
      decoration: InputDecoration(
        labelText: label, hintText: hint,
        labelStyle: TextStyle(color: hintColor, fontSize: 13),
        hintStyle: TextStyle(color: hintColor, fontSize: 13),
        counterText: '',
        prefixIcon: Icon(icon, color: AppTheme.primary, size: 19),
        suffixIcon: suffix,
        filled: true, fillColor: fillColor,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: bdrColor, width: 1.5)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: bdrColor, width: 1.5)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AppTheme.primary, width: 2)),
        errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AppTheme.accent, width: 1.5)),
        focusedErrorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AppTheme.accent, width: 2)),
        errorStyle: const TextStyle(color: AppTheme.accent, fontSize: 11),
      ),
      validator: validator,
    );
  }
}

// ═══════════════════════════════════════════════════════════
//  BUTTONS
// ═══════════════════════════════════════════════════════════

class IPButton extends StatefulWidget {
  final VoidCallback? onPressed;
  final Widget child;
  final double height;
  final List<Color>? colors;
  final bool outlined;
  final bool dark;

  const IPButton({super.key, required this.onPressed, required this.child,
      this.height = 50, this.colors, this.outlined = false, this.dark = false});

  @override
  State<IPButton> createState() => _IPButtonState();
}
class _IPButtonState extends State<IPButton> with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _scale;
  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 120));
    _scale = Tween<double>(begin: 1.0, end: 0.97).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }
  @override void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    if (widget.outlined) {
      return GestureDetector(
        onTapDown: (_) => _ctrl.forward(),
        onTapUp: (_) { _ctrl.reverse(); widget.onPressed?.call(); },
        onTapCancel: () => _ctrl.reverse(),
        child: AnimatedBuilder(
          animation: _scale,
          builder: (_, child) => Transform.scale(scale: _scale.value, child: child),
          child: Container(
            height: widget.height,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.height / 2),
              border: Border.all(color: isDarkMode ? AppTheme.dborder : AppTheme.border, width: 1.5),
              color: isDarkMode ? AppTheme.dbgWhite : AppTheme.bgWhite,
            ),
            child: Center(child: widget.child),
          ),
        ),
      );
    }
    return GestureDetector(
      onTapDown: (_) => _ctrl.forward(),
      onTapUp: (_) { _ctrl.reverse(); widget.onPressed?.call(); },
      onTapCancel: () => _ctrl.reverse(),
      child: AnimatedBuilder(
        animation: _scale,
        builder: (_, child) => Transform.scale(scale: _scale.value, child: child),
        child: Container(
          height: widget.height,
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: widget.dark
                ? [const Color(0xFF111118), const Color(0xFF2a2a40)]
                : (widget.colors ?? [AppTheme.primary, const Color(0xFF3B82F6)])),
            borderRadius: BorderRadius.circular(widget.height / 2),
            boxShadow: widget.onPressed != null
                ? (widget.dark ? AppTheme.shadowMd : AppTheme.shadowPrimary) : [],
          ),
          child: Center(
            child: widget.onPressed == null
                ? Opacity(opacity: 0.5, child: widget.child) : widget.child,
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════
//  SECTION LABEL
// ═══════════════════════════════════════════════════════════

class SectionLabel extends StatelessWidget {
  final String text;
  const SectionLabel(this.text, {super.key});
  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppTheme.secondaryLight,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.secondary.withValues(alpha: 0.2)),
      ),
      child: Text(text.toUpperCase(),
          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700,
              letterSpacing: 0.08, color: AppTheme.secondary)),
    );
  }
}

// ═══════════════════════════════════════════════════════════
//  ERROR / SUCCESS BANNERS
// ═══════════════════════════════════════════════════════════

class ErrorBanner extends StatelessWidget {
  final String message;
  const ErrorBanner(this.message, {super.key});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.accent.withValues(alpha: 0.25)),
      ),
      child: Row(children: [
        const Icon(Icons.error_outline, color: AppTheme.accent, size: 17),
        const SizedBox(width: 8),
        Expanded(child: Text(message, style: const TextStyle(color: AppTheme.accent, fontSize: 13))),
      ]),
    );
  }
}

class SuccessBanner extends StatelessWidget {
  final String message;
  const SuccessBanner(this.message, {super.key});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.success.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.success.withValues(alpha: 0.25)),
      ),
      child: Row(children: [
        const Icon(Icons.check_circle_outline, color: AppTheme.success, size: 17),
        const SizedBox(width: 8),
        Expanded(child: Text(message, style: const TextStyle(color: AppTheme.success, fontSize: 13))),
      ]),
    );
  }
}

// ═══════════════════════════════════════════════════════════
//  FREELANCER CARD
// ═══════════════════════════════════════════════════════════

class FreelancerCard extends StatelessWidget {
  final String name, title, imageUrl, rate;
  final double rating;
  final int reviews;
  final String? badge;
  final VoidCallback? onTap;

  const FreelancerCard({super.key, required this.name, required this.title,
      required this.imageUrl, required this.rating, required this.reviews,
      required this.rate, this.badge, this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: IPCard(padding: const EdgeInsets.all(16), borderRadius: 14, child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            _avatar(),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5,
                  color: AppTheme.textColor(context))),
              Text(title, style: TextStyle(fontSize: 11.5, color: AppTheme.textMutedColor(context))),
            ])),
            if (badge != null)
              Container(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(color: AppTheme.primaryLight, borderRadius: BorderRadius.circular(20)),
                child: Text(badge!, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: AppTheme.primary))),
          ]),
          const SizedBox(height: 10),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Row(children: [
              const Icon(Icons.star_rounded, color: Color(0xFFF59E0B), size: 15),
              const SizedBox(width: 3),
              Text('$rating', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700,
                  color: AppTheme.textColor(context))),
              Text(' ($reviews)', style: TextStyle(fontSize: 11, color: AppTheme.textMutedColor(context))),
            ]),
            Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: AppTheme.primaryLight, borderRadius: BorderRadius.circular(20)),
              child: Text(rate, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppTheme.primary))),
          ]),
        ],
      )),
    );
  }

  Widget _avatar() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: Image.network(imageUrl, width: 44, height: 44, fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Container(
          width: 44, height: 44,
          decoration: const BoxDecoration(gradient: AppTheme.primaryGradient, shape: BoxShape.circle),
          child: Center(child: Text(name.substring(0, 1),
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18))),
        )),
    );
  }
}

// ═══════════════════════════════════════════════════════════
//  STAT CARD
// ═══════════════════════════════════════════════════════════

class StatCard extends StatelessWidget {
  final String number, label;
  final IconData icon;
  final Color color;
  const StatCard({super.key, required this.number, required this.label, required this.icon, required this.color});

  @override
  Widget build(BuildContext context) {
    return IPCard(padding: const EdgeInsets.all(16), borderRadius: 14, child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(width: 36, height: 36,
          decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, color: color, size: 19)),
        const SizedBox(height: 10),
        Text(number, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: AppTheme.textColor(context))),
        const SizedBox(height: 2),
        Text(label, style: TextStyle(fontSize: 12, color: AppTheme.textMutedColor(context))),
      ],
    ));
  }
}

// ═══════════════════════════════════════════════════════════
//  EMPTY STATE
// ═══════════════════════════════════════════════════════════

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title, subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  const EmptyState({super.key, required this.icon, required this.title,
      required this.subtitle, this.actionLabel, this.onAction});

  @override
  Widget build(BuildContext context) {
    return Center(child: Padding(
      padding: const EdgeInsets.all(40),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 72, height: 72,
          decoration: BoxDecoration(color: AppTheme.primaryLight, shape: BoxShape.circle),
          child: Icon(icon, color: AppTheme.primary, size: 34)),
        const SizedBox(height: 16),
        Text(title, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700,
            color: AppTheme.textColor(context))),
        const SizedBox(height: 6),
        Text(subtitle, textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: AppTheme.textMutedColor(context), height: 1.5)),
        if (actionLabel != null) ...[
          const SizedBox(height: 20),
          IPButton(onPressed: onAction, height: 42,
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(actionLabel!, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)))),
        ],
      ]),
    ));
  }
}

// ═══════════════════════════════════════════════════════════
//  AVATAR NETWORK
// ═══════════════════════════════════════════════════════════

class IPAvatar extends StatelessWidget {
  final String imageUrl, name;
  final double size;
  const IPAvatar({super.key, required this.imageUrl, required this.name, this.size = 44});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(size / 2),
      child: Image.network(imageUrl, width: size, height: size, fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Container(
          width: size, height: size,
          decoration: const BoxDecoration(gradient: AppTheme.primaryGradient, shape: BoxShape.circle),
          child: Center(child: Text(name.isNotEmpty ? name[0].toUpperCase() : '?',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: size * 0.4))),
        )),
    );
  }
}

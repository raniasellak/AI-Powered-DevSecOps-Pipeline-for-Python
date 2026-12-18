import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../theme/app_theme.dart';
import '../widgets/ip_widgets.dart';
import '../widgets/password_strength.dart';
import 'login_screen.dart';

import '../services/api_service.dart' show baseUrl;

class ResetPasswordScreen extends StatefulWidget {
  final String token;
  const ResetPasswordScreen({super.key, required this.token});
  @override State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _loading = false; bool _success = false; bool _obscure = true; String? _error;

  @override
  void initState() { super.initState(); _newCtrl.addListener(() => setState(() {})); }
  @override
  void dispose() { _newCtrl.dispose(); _confirmCtrl.dispose(); super.dispose(); }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final rules = PasswordRules.of(_newCtrl.text);
    if (!rules.isValid) { setState(() => _error = rules.errorMessage); return; }
    setState(() { _loading = true; _error = null; });
    try {
      final r = await http.post(Uri.parse('${baseUrl}/auth/reset-password'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'token': widget.token, 'new_password': _newCtrl.text}));
      if (r.statusCode == 200) setState(() => _success = true);
      else { final d = jsonDecode(r.body); setState(() => _error = d['detail']?.toString() ?? 'Invalid or expired link'); }
    } catch (_) { setState(() => _error = 'Network error'); }
    finally { if (mounted) setState(() => _loading = false); }
  }

  @override
  Widget build(BuildContext context) {
    final rules = PasswordRules.of(_newCtrl.text);
    return Scaffold(
      backgroundColor: AppTheme.bg,
      appBar: AppBar(
        backgroundColor: AppTheme.bgWhite, elevation: 0, surfaceTintColor: Colors.transparent,
        leading: IconButton(icon: const Icon(Icons.arrow_back, color: AppTheme.text),
            onPressed: () => Navigator.pop(context)),
        bottom: const PreferredSize(preferredSize: Size.fromHeight(1),
            child: Divider(height: 1, color: AppTheme.border)),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(children: [
              const IPLogo(size: 40),
              const SizedBox(height: 28),
              IPCard(elevated: true, child: _success ? _buildSuccess() : _buildForm(rules)),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _buildForm(PasswordRules rules) {
    return Form(
      key: _formKey,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('New Password', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: AppTheme.text)),
        const SizedBox(height: 6),
        const Text('Choose a strong password to secure your account.',
            style: TextStyle(fontSize: 13.5, color: AppTheme.textMuted, height: 1.5)),
        const SizedBox(height: 24),
        IPTextField(controller: _newCtrl, label: 'New password', icon: Icons.lock_outline,
            obscure: _obscure,
            suffix: IconButton(
              icon: Icon(_obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                  color: AppTheme.textMuted, size: 20),
              onPressed: () => setState(() => _obscure = !_obscure),
            ),
            validator: (v) {
              if (v == null || v.isEmpty) return 'Required';
              return PasswordRules.of(v).errorMessage;
            }),
        if (_newCtrl.text.isNotEmpty) ...[
          const SizedBox(height: 10),
          _buildStrengthBar(rules),
        ],
        const SizedBox(height: 14),
        IPTextField(controller: _confirmCtrl, label: 'Confirm password',
            icon: Icons.lock_outline, obscure: true,
            validator: (v) => v != _newCtrl.text ? 'Passwords do not match' : null),
        if (_error != null) ...[const SizedBox(height: 14), ErrorBanner(_error!)],
        const SizedBox(height: 20),
        IPButton(
          onPressed: (_loading || (_newCtrl.text.isNotEmpty && !rules.isValid)) ? null : _submit,
          height: 50,
          child: _loading
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Text('Reset Password', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white)),
        ),
      ]),
    );
  }

  Widget _buildStrengthBar(PasswordRules rules) {
    final score = rules.score;
    final color = score < 2 ? AppTheme.accent : score < 4 ? AppTheme.warning : AppTheme.success;
    final label = ['Very weak', 'Weak', 'Fair', 'Strong', 'Very strong'][score.clamp(0,4)];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: List.generate(5, (i) => Expanded(child: Container(
        margin: EdgeInsets.only(right: i < 4 ? 4 : 0), height: 4,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(2),
            color: i < score ? color : AppTheme.border))))),
      const SizedBox(height: 8),
      Wrap(spacing: 6, runSpacing: 6, children: [
        _ruleChip('12+ chars', rules.hasMinLength),
        _ruleChip('Uppercase', rules.hasUppercase),
        _ruleChip('Lowercase', rules.hasLowercase),
        _ruleChip('Number', rules.hasDigit),
        _ruleChip('Special', rules.hasSpecial),
      ]),
      const SizedBox(height: 4),
      Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color)),
    ]);
  }

  Widget _ruleChip(String label, bool ok) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: ok ? AppTheme.success.withValues(alpha: 0.08) : AppTheme.bgCard,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: ok ? AppTheme.success.withValues(alpha: 0.3) : AppTheme.border),
    ),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(ok ? Icons.check_circle_outline : Icons.radio_button_unchecked,
          size: 11, color: ok ? AppTheme.success : AppTheme.textMuted),
      const SizedBox(width: 4),
      Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600,
          color: ok ? AppTheme.success : AppTheme.textMuted)),
    ]),
  );

  Widget _buildSuccess() => Column(mainAxisSize: MainAxisSize.min, children: [
    Container(width: 72, height: 72,
        decoration: const BoxDecoration(
            gradient: LinearGradient(colors: [AppTheme.success, AppTheme.teal]),
            shape: BoxShape.circle),
        child: const Icon(Icons.check_rounded, color: Colors.white, size: 40)),
    const SizedBox(height: 20),
    const Text('Password Reset!', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppTheme.text)),
    const SizedBox(height: 8),
    const Text('Your password has been updated.\nAll sessions have been revoked.',
        textAlign: TextAlign.center,
        style: TextStyle(color: AppTheme.textMuted, height: 1.6)),
    const SizedBox(height: 24),
    IPButton(
      onPressed: () => Navigator.pushAndRemoveUntil(context,
          MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false),
      height: 50,
      child: const Text('Sign In', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white)),
    ),
  ]);
}


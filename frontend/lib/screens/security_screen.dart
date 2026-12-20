import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/ip_widgets.dart';
import '../widgets/password_strength.dart';

class SecurityScreen extends StatefulWidget {
  final Map<String, dynamic> user;
  const SecurityScreen({super.key, required this.user});
  @override
  State<SecurityScreen> createState() => _SecurityScreenState();
}

class _SecurityScreenState extends State<SecurityScreen> {
  late bool _totpEnabled;

  @override
  void initState() {
    super.initState();
    _totpEnabled = widget.user['totp_enabled'] as bool;
  }

  @override
  Widget build(BuildContext context) {
    final emailVerified = widget.user['is_email_verified'] as bool;
    return Scaffold(
      backgroundColor: AppTheme.bg,
      appBar: AppBar(
        backgroundColor: AppTheme.bgWhite,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppTheme.text),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('Security', style: TextStyle(fontWeight: FontWeight.w700, color: AppTheme.text, fontSize: 17)),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: AppTheme.border),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(children: [
          _buildSecurityScore(emailVerified),
          const SizedBox(height: 20),
          _sectionTitle('Two-Factor Authentication'),
          const SizedBox(height: 10),
          _mfaTile(),
          const SizedBox(height: 20),
          _sectionTitle('Password'),
          const SizedBox(height: 10),
          _changePasswordTile(),
          const SizedBox(height: 20),
          _sectionTitle('Email'),
          const SizedBox(height: 10),
          _emailTile(emailVerified),
          const SizedBox(height: 20),
          _sectionTitle('Active Sessions'),
          const SizedBox(height: 10),
          _sessionTile('Chrome â€” Windows 10', 'Marrakech, MA', Icons.computer, true),
          const SizedBox(height: 8),
          _sessionTile('Mobile Safari â€” iOS 17', 'Casablanca, MA', Icons.phone_iphone, false),
        ]),
      ),
    );
  }

  Widget _sectionTitle(String t) => Align(
    alignment: Alignment.centerLeft,
    child: Text(t.toUpperCase(),
        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700,
            color: AppTheme.textMuted, letterSpacing: 0.06)),
  );

  Widget _buildSecurityScore(bool emailVerified) {
    int score = 1 + (emailVerified ? 1 : 0) + (_totpEnabled ? 1 : 0);
    final pct = score / 3;
    final color = score == 3 ? AppTheme.success : score == 2 ? AppTheme.warning : AppTheme.accent;
    final label = score == 3 ? 'Excellent' : score == 2 ? 'Good' : 'Weak';
    return IPCard(child: Row(children: [
      SizedBox(width: 60, height: 60,
        child: Stack(fit: StackFit.expand, children: [
          CircularProgressIndicator(value: pct, strokeWidth: 5,
              backgroundColor: AppTheme.border, valueColor: AlwaysStoppedAnimation(color)),
          Center(child: Text('${(pct * 100).toInt()}%',
              style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 13))),
        ])),
      const SizedBox(width: 16),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Security Score: $label',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: AppTheme.text)),
        const SizedBox(height: 4),
        Text(score == 3 ? 'Your account is well protected!' : 'Enable MFA and verify your email.',
            style: const TextStyle(fontSize: 12, color: AppTheme.textMuted, height: 1.5)),
      ])),
    ]));
  }

  Widget _mfaTile() {
    return IPCard(
      padding: const EdgeInsets.all(16),
      child: Row(children: [
        Container(width: 42, height: 42,
          decoration: BoxDecoration(
            color: _totpEnabled ? AppTheme.success.withValues(alpha: 0.1) : AppTheme.bgCard,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(_totpEnabled ? Icons.shield : Icons.shield_outlined,
              color: _totpEnabled ? AppTheme.success : AppTheme.textMuted, size: 20)),
        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Authenticator App (TOTP)',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: AppTheme.text)),
          Text(_totpEnabled ? 'Enabled â€” Google Authenticator / Authy' : 'Disabled â€” vulnerable to phishing',
              style: TextStyle(fontSize: 11.5,
                  color: _totpEnabled ? AppTheme.success : AppTheme.warning)),
        ])),
        Switch(
          value: _totpEnabled,
          onChanged: (_) => _totpEnabled ? _disableMfa() : _setupMfa(),
          activeColor: AppTheme.success,
        ),
      ]),
    );
  }

  Widget _changePasswordTile() {
    return GestureDetector(
      onTap: () => showDialog(context: context, builder: (_) => const _ChangePasswordDialog()),
      child: IPCard(
        padding: const EdgeInsets.all(16),
        child: Row(children: [
          Container(width: 42, height: 42,
            decoration: BoxDecoration(color: AppTheme.primaryLight, borderRadius: BorderRadius.circular(10)),
            child: const Icon(Icons.lock_reset, color: AppTheme.primary, size: 20)),
          const SizedBox(width: 14),
          const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Change Password', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: AppTheme.text)),
            Text('Change your account password', style: TextStyle(fontSize: 11.5, color: AppTheme.textMuted)),
          ])),
          const Icon(Icons.arrow_forward_ios, size: 14, color: AppTheme.textMuted),
        ]),
      ),
    );
  }

  Widget _emailTile(bool verified) {
    return IPCard(
      padding: const EdgeInsets.all(16),
      child: Row(children: [
        Container(width: 42, height: 42,
          decoration: BoxDecoration(
            color: verified ? AppTheme.success.withValues(alpha: 0.1) : AppTheme.warning.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10)),
          child: Icon(verified ? Icons.verified_outlined : Icons.warning_amber_outlined,
              color: verified ? AppTheme.success : AppTheme.warning, size: 20)),
        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.user['email'] as String,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: AppTheme.text)),
          Text(verified ? 'Email verified âœ“' : 'Email not verified',
              style: TextStyle(fontSize: 11.5, color: verified ? AppTheme.success : AppTheme.warning)),
        ])),
        if (!verified)
          GestureDetector(
            onTap: _resendVerification,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: AppTheme.warning.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppTheme.warning.withValues(alpha: 0.3)),
              ),
              child: const Text('Resend', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppTheme.warning)),
            ),
          ),
      ]),
    );
  }

  Widget _sessionTile(String device, String location, IconData icon, bool current) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.bgWhite, borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.border),
      ),
      child: Row(children: [
        Icon(icon, color: current ? AppTheme.primary : AppTheme.textMuted, size: 22),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(device, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: AppTheme.text)),
            if (current) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: AppTheme.primaryLight, borderRadius: BorderRadius.circular(4)),
                child: const Text('Current', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: AppTheme.primary)),
              ),
            ],
          ]),
          Text(location, style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted)),
        ])),
        if (!current)
          IconButton(
            icon: const Icon(Icons.logout, color: AppTheme.accent, size: 18),
            onPressed: () => _snack('Session revoked'),
          ),
      ]),
    );
  }

  void _setupMfa() => showDialog(
    context: context,
    builder: (_) => _MfaSetupDialog(onEnabled: () => setState(() => _totpEnabled = true)),
  );

  void _disableMfa() {
    final ctrl = TextEditingController();
    showDialog(context: context, builder: (ctx) => AlertDialog(
      backgroundColor: AppTheme.bgWhite,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Text('Disable MFA', style: TextStyle(fontWeight: FontWeight.w800, color: AppTheme.text)),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('Enter a TOTP code to confirm deactivation.',
            style: TextStyle(color: AppTheme.textMuted, fontSize: 13)),
        const SizedBox(height: 16),
        TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          maxLength: 6,
          textAlign: TextAlign.center,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          style: const TextStyle(fontSize: 24, letterSpacing: 10, fontWeight: FontWeight.bold),
          decoration: InputDecoration(
            counterText: '',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: AppTheme.border)),
          ),
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        IPButton(
          onPressed: () async { Navigator.pop(ctx); await _callDisableMfa(ctrl.text.trim()); },
          height: 38, colors: [AppTheme.accent, AppTheme.accent],
          child: const Text('Disable', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
        ),
      ],
    ));
  }

  Future<void> _callDisableMfa(String code) async {
    if (code.length != 6) { _snack('6-digit code required'); return; }
    try {
      final headers = await ApiService.authHeaders();
      final r = await http.delete(Uri.parse('${ApiService.baseUrl}/auth/mfa/disable'),
          headers: headers, body: jsonEncode({'code': code}));
      if (r.statusCode == 204) { setState(() => _totpEnabled = false); _snack('MFA disabled'); }
      else { final d = jsonDecode(r.body); _snack(d['detail']?.toString() ?? 'Error'); }
    } catch (_) { _snack('Network error'); }
  }

  Future<void> _resendVerification() async {
    try {
      final headers = await ApiService.authHeaders();
      await http.post(Uri.parse('${ApiService.baseUrl}/auth/resend-verification'), headers: headers);
      _snack('Verification email sent');
    } catch (_) { _snack('Network error'); }
  }

  void _snack(String msg) => ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
  );
}

// â”€â”€ MFA Setup Dialog â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
class _MfaSetupDialog extends StatefulWidget {
  final VoidCallback onEnabled;
  const _MfaSetupDialog({required this.onEnabled});
  @override State<_MfaSetupDialog> createState() => _MfaSetupDialogState();
}

class _MfaSetupDialogState extends State<_MfaSetupDialog> {
  int _step = 0; String? _secret; final _ctrl = TextEditingController();
  bool _loading = false; String? _error;

  @override
  void initState() { super.initState(); _doSetup(); }

  Future<void> _doSetup() async {
    setState(() { _loading = true; _error = null; });
    try {
      final h = await ApiService.authHeaders();
      final r = await http.post(Uri.parse('${ApiService.baseUrl}/auth/mfa/setup'), headers: h);
      if (r.statusCode == 200) {
        final d = jsonDecode(r.body);
        setState(() { _secret = d['secret']; _step = 1; });
      } else { final d = jsonDecode(r.body); setState(() => _error = d['detail']?.toString()); }
    } catch (_) { setState(() => _error = 'Network error'); }
    finally { if (mounted) setState(() => _loading = false); }
  }

  Future<void> _doConfirm() async {
    final code = _ctrl.text.trim();
    if (code.length != 6) { setState(() => _error = '6 digits required'); return; }
    setState(() { _loading = true; _error = null; });
    try {
      final h = await ApiService.authHeaders();
      final r = await http.post(Uri.parse('${ApiService.baseUrl}/auth/mfa/confirm'),
          headers: h, body: jsonEncode({'code': code}));
      if (r.statusCode == 204) { widget.onEnabled(); if (mounted) Navigator.pop(context); }
      else { final d = jsonDecode(r.body); setState(() => _error = d['detail']?.toString() ?? 'Invalid code'); }
    } catch (_) { setState(() => _error = 'Network error'); }
    finally { if (mounted) setState(() => _loading = false); }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppTheme.bgWhite,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Text('Enable MFA', style: TextStyle(fontWeight: FontWeight.w800, color: AppTheme.text)),
      content: _loading && _step == 0
          ? const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator(color: AppTheme.primary)))
          : Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (_error != null) ErrorBanner(_error!),
              if (_step == 1) ...[
                const Text('1. Add this key to Google Authenticator or Authy:',
                    style: TextStyle(fontSize: 13, color: AppTheme.textMid)),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: AppTheme.primaryLight,
                      borderRadius: BorderRadius.circular(8)),
                  child: Row(children: [
                    Expanded(child: Text(_secret ?? '',
                        style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700,
                            fontSize: 15, color: AppTheme.primary, letterSpacing: 2))),
                    IconButton(icon: const Icon(Icons.copy, size: 18, color: AppTheme.primary),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: _secret ?? ''));
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                              content: Text('Copied'), duration: Duration(seconds: 1)));
                        }),
                  ]),
                ),
                const SizedBox(height: 16),
                const Text('2. Enter the 6-digit code:', style: TextStyle(fontSize: 13, color: AppTheme.textMid)),
                const SizedBox(height: 10),
                TextField(
                  controller: _ctrl,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  textAlign: TextAlign.center,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: const TextStyle(fontSize: 24, letterSpacing: 10, fontWeight: FontWeight.bold),
                  decoration: InputDecoration(
                    counterText: '',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: AppTheme.border)),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: AppTheme.primary, width: 2)),
                  ),
                  onChanged: (v) { if (v.length == 6) _doConfirm(); },
                ),
              ],
            ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        if (_step == 1)
          IPButton(
            onPressed: _loading ? null : _doConfirm, height: 38,
            child: const Text('Enable', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
          ),
      ],
    );
  }
}

// â”€â”€ Change Password Dialog â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
class _ChangePasswordDialog extends StatefulWidget {
  const _ChangePasswordDialog();
  @override State<_ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends State<_ChangePasswordDialog> {
  final _currentCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _obscure = true; bool _loading = false;
  String? _error; bool _success = false;

  @override
  void initState() { super.initState(); _newCtrl.addListener(() => setState(() {})); }
  @override
  void dispose() { _currentCtrl.dispose(); _newCtrl.dispose(); _confirmCtrl.dispose(); super.dispose(); }

  Future<void> _submit() async {
    if (_currentCtrl.text.isEmpty) { setState(() => _error = 'Current password is required'); return; }
    final rules = PasswordRules.of(_newCtrl.text);
    if (!rules.isValid) { setState(() => _error = rules.errorMessage); return; }
    if (_newCtrl.text != _confirmCtrl.text) { setState(() => _error = 'Passwords do not match'); return; }
    setState(() { _loading = true; _error = null; });
    try {
      // Appel rÃ©el au backend : le mot de passe est bien modifiÃ© cÃ´tÃ© serveur.
      final tokens = await ApiService.changePassword(_currentCtrl.text, _newCtrl.text);
      // Le backend rÃ©voque toutes les sessions : on stocke la nouvelle paire.
      await ApiService.saveTokens(
          tokens['access_token'] as String, tokens['refresh_token'] as String);
      if (mounted) setState(() => _success = true);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rules = PasswordRules.of(_newCtrl.text);
    return AlertDialog(
      backgroundColor: AppTheme.bgWhite,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Text('Change Password', style: TextStyle(fontWeight: FontWeight.w800, color: AppTheme.text)),
      content: _success
          ? const Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.check_circle, color: AppTheme.success, size: 48),
              SizedBox(height: 12),
              Text('Password changed!', style: TextStyle(fontWeight: FontWeight.w700, color: AppTheme.text)),
              SizedBox(height: 6),
              Text('All other sessions have been revoked.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: AppTheme.textMuted)),
            ])
          : Column(mainAxisSize: MainAxisSize.min, children: [
              if (_error != null) ErrorBanner(_error!),
              IPTextField(controller: _currentCtrl, label: 'Current password', icon: Icons.lock_outline,
                  obscure: _obscure),
              const SizedBox(height: 10),
              IPTextField(controller: _newCtrl, label: 'New password', icon: Icons.lock_outline,
                  obscure: _obscure,
                  suffix: IconButton(
                    icon: Icon(_obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                        color: AppTheme.textMuted, size: 20),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  )),
              if (_newCtrl.text.isNotEmpty) ...[
                const SizedBox(height: 8),
                _simpleStrength(rules),
              ],
              const SizedBox(height: 10),
              IPTextField(controller: _confirmCtrl, label: 'Confirm password',
                  icon: Icons.lock_outline, obscure: true),
            ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
        if (!_success)
          IPButton(
            onPressed: (_loading || (_newCtrl.text.isNotEmpty && !rules.isValid)) ? null : _submit,
            height: 38,
            child: _loading
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Text('Change', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
          ),
      ],
    );
  }

  Widget _simpleStrength(PasswordRules rules) {
    final score = rules.score;
    final color = score < 2 ? AppTheme.accent : score < 4 ? AppTheme.warning : AppTheme.success;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: List.generate(5, (i) => Expanded(child: Container(
        margin: EdgeInsets.only(right: i < 4 ? 3 : 0), height: 4,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(2),
            color: i < score ? color : AppTheme.border),
      )))),
      const SizedBox(height: 6),
      Wrap(spacing: 5, runSpacing: 5, children: [
        _chip('12+ chars', rules.hasMinLength),
        _chip('Uppercase', rules.hasUppercase),
        _chip('Number', rules.hasDigit),
        _chip('Special', rules.hasSpecial),
      ]),
    ]);
  }

  Widget _chip(String label, bool ok) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(
      color: ok ? AppTheme.success.withValues(alpha: 0.08) : AppTheme.bgCard,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: ok ? AppTheme.success.withValues(alpha: 0.3) : AppTheme.border),
    ),
    child: Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600,
        color: ok ? AppTheme.success : AppTheme.textMuted)),
  );
}



import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../theme/app_theme.dart';
import '../widgets/ip_widgets.dart';
import 'login_screen.dart';
import 'reset_password_screen.dart';

import '../services/api_service.dart' show baseUrl;

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});
  @override State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _emailCtrl = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _loading = false; bool _sent = false; String? _error;

  @override
  void dispose() { _emailCtrl.dispose(); super.dispose(); }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() { _loading = true; _error = null; });
    try {
      final r = await http.post(Uri.parse('${baseUrl}/auth/forgot-password'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'email': _emailCtrl.text.trim()}));
      if (r.statusCode == 200) setState(() => _sent = true);
      else { final d = jsonDecode(r.body); setState(() => _error = d['detail']?.toString()); }
    } catch (_) { setState(() => _error = 'Network error'); }
    finally { if (mounted) setState(() => _loading = false); }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bg,
      appBar: AppBar(
        backgroundColor: AppTheme.bgWhite,
        elevation: 0, surfaceTintColor: Colors.transparent,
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
              IPCard(elevated: true, child: _sent ? _buildSuccess() : _buildForm()),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _buildForm() {
    return Form(
      key: _formKey,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Forgot Password', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: AppTheme.text)),
        const SizedBox(height: 6),
        const Text('Enter your email and we\'ll send you a reset link.',
            style: TextStyle(fontSize: 13.5, color: AppTheme.textMuted, height: 1.5)),
        const SizedBox(height: 24),
        IPTextField(controller: _emailCtrl, label: 'Email address', icon: Icons.email_outlined,
            keyboardType: TextInputType.emailAddress,
            validator: (v) {
              if (v == null || v.isEmpty) return 'Email required';
              if (!v.contains('@')) return 'Invalid email';
              return null;
            }),
        if (_error != null) ...[const SizedBox(height: 14), ErrorBanner(_error!)],
        const SizedBox(height: 20),
        IPButton(
          onPressed: _loading ? null : _submit,
          height: 50,
          child: _loading
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Text('Send Reset Link', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white)),
        ),
        const SizedBox(height: 14),
        TextButton(
          onPressed: () => _showTokenDialog(),
          child: const Text('I already have a token (dev mode)', style: TextStyle(fontSize: 12, color: AppTheme.textMuted)),
        ),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Text('Remember your password? ', style: TextStyle(color: AppTheme.textMuted, fontSize: 13)),
          GestureDetector(
            onTap: () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginScreen())),
            child: const Text('Sign in', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w700, fontSize: 13)),
          ),
        ]),
      ]),
    );
  }

  Widget _buildSuccess() {
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 72, height: 72,
        decoration: const BoxDecoration(
          gradient: LinearGradient(colors: [AppTheme.success, AppTheme.teal]),
          shape: BoxShape.circle,
        ),
        child: const Icon(Icons.mark_email_read_outlined, color: Colors.white, size: 34)),
      const SizedBox(height: 20),
      const Text('Email Sent!', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppTheme.text)),
      const SizedBox(height: 8),
      const Text('Check your inbox for the reset link.\nThe link expires in 30 minutes.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppTheme.textMuted, height: 1.6)),
      const SizedBox(height: 24),
      IPButton(
        onPressed: () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginScreen())),
        height: 50,
        child: const Text('Back to Sign In', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white)),
      ),
      const SizedBox(height: 10),
      TextButton(
        onPressed: () => _showTokenDialog(),
        child: const Text('I have my token (dev)', style: TextStyle(fontSize: 12, color: AppTheme.textMuted)),
      ),
    ]);
  }

  void _showTokenDialog() {
    final tc = TextEditingController();
    showDialog(context: context, builder: (ctx) => AlertDialog(
      backgroundColor: AppTheme.bgWhite,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Text('Enter Reset Token', style: TextStyle(fontWeight: FontWeight.w700, color: AppTheme.text)),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('(visible in backend console in dev mode)',
            style: TextStyle(fontSize: 12, color: AppTheme.textMuted)),
        const SizedBox(height: 12),
        TextField(controller: tc, maxLines: 3,
            style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
            decoration: InputDecoration(hintText: 'eyJhbGc...',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)))),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        IPButton(height: 36, onPressed: () {
          final t = tc.text.trim();
          if (t.isNotEmpty) {
            Navigator.pop(ctx);
            Navigator.push(context, MaterialPageRoute(builder: (_) => ResetPasswordScreen(token: t)));
          }
        }, child: const Text('Continue', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700))),
      ],
    ));
  }
}


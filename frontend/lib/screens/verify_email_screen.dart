import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/ip_widgets.dart';
import 'login_screen.dart';
import 'home_screen.dart';

class VerifyEmailScreen extends StatefulWidget {
  final String token;
  const VerifyEmailScreen({super.key, required this.token});
  @override State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  bool _loading = true;
  bool _success = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _verify();
  }

  Future<void> _verify() async {
    try {
      final r = await http.get(
        Uri.parse('${ApiService.baseUrl}/auth/verify-email?token=${Uri.encodeQueryComponent(widget.token)}'),
        headers: {'Content-Type': 'application/json'},
      );
      final body = jsonDecode(r.body);
      if (r.statusCode == 200) {
        setState(() { _success = true; _loading = false; });
      } else {
        setState(() { _error = body['detail']?.toString() ?? 'Verification failed'; _loading = false; });
      }
    } catch (e) {
      setState(() { _error = 'Network error â€” make sure the server is running'; _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg(context),
      body: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(24),
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440), child: Column(children: [
          const IPLogo(size: 44),
          const SizedBox(height: 32),
          IPCard(elevated: true, child: _loading
              ? const Padding(padding: EdgeInsets.all(40),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    CircularProgressIndicator(color: AppTheme.primary),
                    SizedBox(height: 16),
                    Text('Verifying your email...', style: TextStyle(fontWeight: FontWeight.w600, color: AppTheme.textMuted)),
                  ]))
              : _success ? _successView() : _errorView()),
        ])))),
    );
  }

  Widget _successView() => Column(mainAxisSize: MainAxisSize.min, children: [
    Container(width: 72, height: 72,
      decoration: const BoxDecoration(gradient: LinearGradient(colors: [AppTheme.success, AppTheme.teal]), shape: BoxShape.circle),
      child: const Icon(Icons.verified, color: Colors.white, size: 38)),
    const SizedBox(height: 20),
    Text('Email Verified! âœ“', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: AppTheme.textColor(context))),
    const SizedBox(height: 8),
    Text('Your account is now fully activated.\nYou can sign in and start using InvoicePay.',
        textAlign: TextAlign.center, style: TextStyle(color: AppTheme.textMutedColor(context), height: 1.6)),
    const SizedBox(height: 28),
    IPButton(onPressed: () => Navigator.pushAndRemoveUntil(context,
        MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false),
      height: 50, child: const Text('Sign In Now', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white))),
  ]);

  Widget _errorView() => Column(mainAxisSize: MainAxisSize.min, children: [
    Container(width: 72, height: 72,
      decoration: BoxDecoration(color: AppTheme.accent.withValues(alpha: 0.1), shape: BoxShape.circle),
      child: const Icon(Icons.error_outline, color: AppTheme.accent, size: 38)),
    const SizedBox(height: 20),
    Text('Verification Failed', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppTheme.textColor(context))),
    const SizedBox(height: 8),
    Text(_error ?? 'Something went wrong', textAlign: TextAlign.center,
        style: TextStyle(color: AppTheme.textMutedColor(context), height: 1.5)),
    const SizedBox(height: 24),
    IPButton(onPressed: () => Navigator.pushAndRemoveUntil(context,
        MaterialPageRoute(builder: (_) => const HomeScreen()), (_) => false),
      height: 48, child: const Text('Go Home', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white))),
    const SizedBox(height: 10),
    TextButton(onPressed: () => Navigator.pushAndRemoveUntil(context,
        MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false),
      child: const Text('Sign In', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w700))),
  ]);
}


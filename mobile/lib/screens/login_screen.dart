import 'package:flutter/material.dart';
import '../services/api_service.dart';

/// Écran de connexion mobile (JWT + support MFA TOTP).
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _api = const ApiService();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _mfaCtrl = TextEditingController();
  String? _tempToken;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _mfaCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitLogin() async {
    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text;
    if (email.isEmpty || password.isEmpty) {
      setState(() => _error = 'Veuillez renseigner votre email et mot de passe.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _api.login(email, password);
      if (data['mfa_required'] == true) {
        setState(() => _tempToken = data['access_token'] as String?);
      } else {
        await ApiService.saveTokens(
          data['access_token'] as String,
          data['refresh_token'] as String,
        );
        if (!mounted) return;
        Navigator.pushReplacementNamed(context, '/invoices');
      }
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submitMfa() async {
    if (_tempToken == null || _mfaCtrl.text.trim().length != 6) {
      setState(() => _error = 'Entrez un code MFA à 6 chiffres.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _api.validateMfa(_tempToken!, _mfaCtrl.text.trim());
      await ApiService.saveTokens(
        data['access_token'] as String,
        data['refresh_token'] as String,
      );
      if (!mounted) return;
      Navigator.pushReplacementNamed(context, '/invoices');
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isMfa = _tempToken != null;
    return Scaffold(
      appBar: AppBar(title: const Text('InvoicePay — Connexion')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.lock_outline, size: 56, color: Color(0xFF1A73E8)),
                const SizedBox(height: 16),
                Text(
                  isMfa ? 'Validation MFA' : 'Connectez-vous à InvoicePay',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 24),
                if (!isMfa) ...[
                  TextField(
                    controller: _emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Email',
                      prefixIcon: Icon(Icons.email_outlined),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _passwordCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Mot de passe',
                      prefixIcon: Icon(Icons.lock_outline),
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _submitLogin(),
                  ),
                ] else ...[
                  TextField(
                    controller: _mfaCtrl,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    decoration: const InputDecoration(
                      labelText: 'Code TOTP (6 chiffres)',
                      prefixIcon: Icon(Icons.shield_outlined),
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _submitMfa(),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, style: const TextStyle(color: Colors.red)),
                ],
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: _loading ? null : (isMfa ? _submitMfa : _submitLogin),
                  style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                  child: _loading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(isMfa ? 'Valider le code' : 'Se connecter'),
                ),
                if (isMfa)
                  TextButton(
                    onPressed: () => setState(() {
                      _tempToken = null;
                      _mfaCtrl.clear();
                      _error = null;
                    }),
                    child: const Text('Retour'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

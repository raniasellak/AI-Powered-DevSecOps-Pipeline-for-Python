import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_widgets.dart';
import '../widgets/ip_widgets.dart';
import '../widgets/password_fields.dart';
import 'forgot_password_screen.dart';
import 'mfa_screen.dart';
import 'register_screen.dart';

/// Écran de départ — reprend l'écran de connexion de l'app web (frontend/).
class LoginScreen extends StatefulWidget {
  final AuthService? auth;
  const LoginScreen({super.key, this.auth});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  late final AuthService _auth = widget.auth ?? AuthService();
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loading || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() { _loading = true; _error = null; });
    try {
      final mfaToken =
          await _auth.login(_emailCtrl.text.trim(), _passwordCtrl.text);
      if (!mounted) return;
      if (mfaToken != null) {
        _open(MfaScreen(tempToken: mfaToken, auth: _auth));
      } else {
        Navigator.pushReplacementNamed(context, '/profile');
      }
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Une erreur est survenue.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _open(Widget screen) => Navigator.push(
      context, MaterialPageRoute<void>(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg(context),
      body: Column(children: [
        _topBar(),
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(children: [
                  const IPLogo(size: 38),
                  const SizedBox(height: 28),
                  Text('Welcome back 👋',
                      style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w900,
                          color: AppTheme.textColor(context))),
                  const SizedBox(height: 6),
                  Text('Sign in to your InvoicePay account',
                      style: TextStyle(
                          fontSize: 14,
                          color: AppTheme.textMutedColor(context))),
                  const SizedBox(height: 28),
                  _form(),
                  const SizedBox(height: 16),
                  TextButton(
                    onPressed: () => _open(const RegisterScreen()),
                    child: const Text('No account yet? Create one'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pushNamed(context, '/pay'),
                    child: const Text('Payer avec un lien'),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _topBar() => Container(
        decoration: BoxDecoration(
          color: AppTheme.surface(context),
          border:
              Border(bottom: BorderSide(color: AppTheme.borderColor(context))),
        ),
        child: const SafeArea(
          bottom: false,
          child: SizedBox(
            height: 60,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                  children: [IPLogo(size: 26), Spacer(), ThemeToggleBtn()]),
            ),
          ),
        ),
      );

  Widget _form() => IPCard(
        elevated: true,
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              IPTextField(
                controller: _emailCtrl,
                label: 'Email address',
                icon: Icons.email_outlined,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                validator: validateEmail,
              ),
              const SizedBox(height: 14),
              PasswordField(
                controller: _passwordCtrl,
                label: 'Password',
                validator: (v) =>
                    (v == null || v.isEmpty) ? 'Password required' : null,
                onSubmitted: _submit,
              ),
              if (_error != null) ...[
                const SizedBox(height: 14),
                ErrorBanner(_error!),
              ],
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () =>
                      _open(ForgotPasswordScreen(email: _emailCtrl.text.trim())),
                  child: const Text('Forgot password?'),
                ),
              ),
              const SizedBox(height: 6),
              SubmitButton('Sign In', loading: _loading, onPressed: _submit),
            ],
          ),
        ),
      );
}

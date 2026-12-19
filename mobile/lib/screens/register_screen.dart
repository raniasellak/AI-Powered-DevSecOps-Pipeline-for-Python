import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_widgets.dart';
import '../widgets/ip_widgets.dart';
import '../widgets/password_fields.dart';
import 'verify_email_screen.dart';

class RegisterScreen extends StatefulWidget {
  final ApiService api;
  const RegisterScreen({super.key, this.api = const ApiService()});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  String _role = 'freelance';
  bool _loading = false;
  bool _done = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loading || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() { _loading = true; _error = null; });
    try {
      await widget.api.register(_email.text.trim(), _password.text, _role);
      if (mounted) setState(() => _done = true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) =>
      AuthPage(child: _done ? _success() : _form());

  Widget _success() => AuthSuccess(
        icon: Icons.mark_email_read_outlined,
        title: 'Account created!',
        message: 'Verification email sent to\n${_email.text.trim()}',
        actions: [
          SubmitButton('Verify my email',
              onPressed: () => Navigator.pushReplacement(
                  context,
                  MaterialPageRoute<void>(
                      builder: (_) => VerifyEmailScreen(api: widget.api)))),
          TextButton(
              onPressed: () => backToStart(context),
              child: const Text('Sign in')),
        ],
      );

  Widget _form() => Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const AuthTitle('Create your account', 'Join InvoicePay today'),
            Row(children: [
              _roleChip('freelance', 'Freelance', Icons.person_outline),
              const SizedBox(width: 10),
              _roleChip('entreprise', 'Entreprise', Icons.business_outlined),
            ]),
            const SizedBox(height: 20),
            IPTextField(
              controller: _email,
              label: 'Email address',
              icon: Icons.email_outlined,
              keyboardType: TextInputType.emailAddress,
              validator: validateEmail,
            ),
            const SizedBox(height: 14),
            NewPasswordFields(
                controller: _password, label: 'Password (min. 12 characters)'),
            if (_error != null) ...[
              const SizedBox(height: 14),
              ErrorBanner(_error!),
            ],
            const SizedBox(height: 24),
            SubmitButton('Create Account',
                loading: _loading, onPressed: _submit),
            const SizedBox(height: 8),
            TextButton(
                onPressed: () => backToStart(context),
                child: const Text('Already have an account? Sign in')),
          ],
        ),
      );

  Widget _roleChip(String value, String label, IconData icon) {
    final selected = _role == value;
    final color = selected ? AppTheme.primary : AppTheme.textMutedColor(context);
    return Expanded(
      child: Semantics(
        selected: selected,
        button: true,
        child: GestureDetector(
          onTap: () => setState(() => _role = value),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: selected ? AppTheme.primary.withValues(alpha: 0.1) : null,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                  color: selected
                      ? AppTheme.primary
                      : AppTheme.borderColor(context),
                  width: selected ? 2 : 1.5),
            ),
            child: Column(children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(height: 4),
              Text(label,
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: color)),
            ]),
          ),
        ),
      ),
    );
  }
}

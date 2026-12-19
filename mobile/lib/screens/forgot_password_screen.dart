import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../widgets/auth_widgets.dart';
import '../widgets/ip_widgets.dart';
import '../widgets/password_fields.dart';

enum _Step { request, reset, done }

/// Mot de passe oublié : demande du lien, puis nouveau mot de passe.
class ForgotPasswordScreen extends StatefulWidget {
  final ApiService api;
  final String email;
  const ForgotPasswordScreen(
      {super.key, this.api = const ApiService(), this.email = ''});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.email);
  final _link = TextEditingController();
  final _password = TextEditingController();
  _Step _step = _Step.request;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _link.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() call, _Step next) async {
    if (_loading || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() { _loading = true; _error = null; });
    try {
      await call();
      if (mounted) setState(() => _step = next);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _sendLink() => _run(
      () => widget.api.forgotPassword(_email.text.trim()), _Step.reset);

  void _reset() => _run(
      () => widget.api
          .resetPassword(extractEmailToken(_link.text)!, _password.text),
      _Step.done);

  @override
  Widget build(BuildContext context) => AuthPage(
        child: switch (_step) {
          _Step.done => AuthSuccess(
              icon: Icons.check_rounded,
              title: 'Password reset!',
              message: 'Your password has been updated.',
              actions: [
                SubmitButton('Continue', onPressed: () => backToStart(context)),
              ],
            ),
          _Step.request => _form([
              const AuthTitle('Forgot Password',
                  'Enter your email and we\'ll send you a reset link.'),
              IPTextField(
                key: const ValueKey('email'),
                controller: _email,
                label: 'Email address',
                icon: Icons.email_outlined,
                keyboardType: TextInputType.emailAddress,
                validator: validateEmail,
              ),
            ], [
              SubmitButton('Send Reset Link',
                  loading: _loading, onPressed: _sendLink),
              const SizedBox(height: 8),
              TextButton(
                  onPressed: () =>
                      setState(() { _step = _Step.reset; _error = null; }),
                  child: const Text('I already have a link')),
            ]),
          _Step.reset => _form([
              const AuthTitle(
                  'New Password',
                  'If this email is registered, you will receive a link valid '
                      'for 30 minutes. Paste it here.'),
              IPTextField(
                key: const ValueKey('link'),
                controller: _link,
                label: 'Reset link',
                icon: Icons.link,
                keyboardType: TextInputType.url,
                validator: (v) => extractEmailToken(v ?? '') == null
                    ? 'This is not a valid link'
                    : null,
              ),
              const SizedBox(height: 14),
              NewPasswordFields(controller: _password, label: 'New password'),
            ], [
              SubmitButton('Reset Password',
                  loading: _loading, onPressed: _reset),
            ]),
        },
      );

  Widget _form(List<Widget> fields, List<Widget> actions) => Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...fields,
            if (_error != null) ...[
              const SizedBox(height: 14),
              ErrorBanner(_error!),
            ],
            const SizedBox(height: 20),
            ...actions,
          ],
        ),
      );
}

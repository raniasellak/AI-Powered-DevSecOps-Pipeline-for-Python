import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../widgets/auth_widgets.dart';
import '../widgets/ip_widgets.dart';

/// Vérification de l'e-mail : le lien reçu ouvre l'app web ; sur mobile, on
/// peut aussi le coller ici.
class VerifyEmailScreen extends StatefulWidget {
  final ApiService api;
  const VerifyEmailScreen({super.key, this.api = const ApiService()});

  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  final _formKey = GlobalKey<FormState>();
  final _link = TextEditingController();
  bool _loading = false;
  bool _done = false;
  String? _error;

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loading || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() { _loading = true; _error = null; });
    try {
      await widget.api.verifyEmail(extractEmailToken(_link.text)!);
      if (mounted) setState(() => _done = true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => AuthPage(
        child: _done
            ? AuthSuccess(
                icon: Icons.verified,
                title: 'Email verified!',
                message: 'Your account is now fully activated.',
                actions: [
                  SubmitButton('Continue',
                      onPressed: () => backToStart(context)),
                ],
              )
            : Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const AuthTitle('Verify your email',
                        'Open the link we sent you, or paste it here.'),
                    IPTextField(
                      controller: _link,
                      label: 'Verification link',
                      icon: Icons.link,
                      keyboardType: TextInputType.url,
                      validator: (v) => extractEmailToken(v ?? '') == null
                          ? 'This is not a valid link'
                          : null,
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 14),
                      ErrorBanner(_error!),
                    ],
                    const SizedBox(height: 20),
                    SubmitButton('Verify',
                        loading: _loading, onPressed: _submit),
                  ],
                ),
              ),
      );
}

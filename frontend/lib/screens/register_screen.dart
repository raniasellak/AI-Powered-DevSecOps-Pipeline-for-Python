import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../theme/app_theme.dart';
import '../widgets/ip_widgets.dart';
import '../widgets/password_strength.dart';
import 'login_screen.dart';
import 'home_screen.dart';
import 'profile_screen.dart';
import '../services/api_service.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});
  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _loading = false;
  bool _obscure = true;
  bool _obscureConfirm = true;
  String _role = 'freelance';
  String? _error;
  bool _success = false;

  @override
  void initState() {
    super.initState();
    _passwordCtrl.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final rules = PasswordRules.of(_passwordCtrl.text);
    if (!rules.isValid) {
      setState(() => _error = rules.errorMessage);
      return;
    }
    setState(() { _loading = true; _error = null; });
    try {
      final r = await http.post(
        Uri.parse('${baseUrl}/auth/register'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': _emailCtrl.text.trim(), 'password': _passwordCtrl.text, 'role': _role}),
      );
      if (r.statusCode == 201) {
        // Connexion automatique après inscription
        final loginResp = await http.post(
          Uri.parse('${baseUrl}/auth/login'),
          headers: {'Content-Type': 'application/x-www-form-urlencoded'},
          body: {'username': _emailCtrl.text.trim(), 'password': _passwordCtrl.text},
        );
        if (loginResp.statusCode == 200) {
          final tokens = jsonDecode(loginResp.body);
          if (tokens['mfa_required'] == true) {
            // MFA non encore activé après inscription, cas théorique
            setState(() => _success = true);
          } else {
            await ApiService.saveTokens(
                tokens['access_token'] as String,
                tokens['refresh_token'] as String);
            if (!mounted) return;
            Navigator.pushAndRemoveUntil(context,
                MaterialPageRoute(builder: (_) => const AppShell()),
                (_) => false);
          }
        } else {
          setState(() => _success = true); // compte créé, login manuel
        }
      } else {
        final err = jsonDecode(r.body);
        final d = err['detail'];
        setState(() => _error = d is List
            ? d.map((e) => e['msg']).join(', ')
            : d?.toString() ?? 'Erreur inconnue');
      }
    } catch (e) {
      setState(() => _error = 'Erreur réseau — vérifiez que le serveur API ($baseUrl) est démarré.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bg,
      body: Column(
        children: [
          _buildTopBar(),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Column(
                    children: [
                      const IPLogo(size: 40),
                      const SizedBox(height: 28),
                      IPCard(
                        elevated: true,
                        child: _success ? _buildSuccess() : _buildForm(),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopBar() {
    return Container(
      decoration: const BoxDecoration(
        color: AppTheme.bgWhite,
        border: Border(bottom: BorderSide(color: AppTheme.border)),
      ),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 64,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              children: [
                GestureDetector(
                  onTap: () => Navigator.pushReplacement(context,
                      MaterialPageRoute(builder: (_) => const HomeScreen())),
                  child: const IPLogo(size: 28),
                ),
                const Spacer(),
                const Text('Already have an account? ',
                    style: TextStyle(color: AppTheme.textMuted, fontSize: 13)),
                GestureDetector(
                  onTap: () => Navigator.pushReplacement(context,
                      MaterialPageRoute(builder: (_) => const LoginScreen())),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      border: Border.all(color: AppTheme.border, width: 1.5),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text('Sign in',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: AppTheme.text)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSuccess() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 72, height: 72,
          decoration: const BoxDecoration(
            gradient: LinearGradient(colors: [AppTheme.success, AppTheme.teal]),
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.mark_email_read_outlined, color: Colors.white, size: 34),
        ),
        const SizedBox(height: 20),
        const Text('Account created!',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: AppTheme.text)),
        const SizedBox(height: 8),
        Text('Verification email sent to\n${_emailCtrl.text.trim()}',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppTheme.textMuted, height: 1.6)),
        const SizedBox(height: 28),
        IPButton(
          onPressed: () => Navigator.pushReplacement(context,
              MaterialPageRoute(builder: (_) => const LoginScreen())),
          height: 50,
          child: const Text('Sign In', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white)),
        ),
      ],
    );
  }

  Widget _buildForm() {
    final rules = PasswordRules.of(_passwordCtrl.text);
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Create your account',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: AppTheme.text)),
          const SizedBox(height: 4),
          const Text('Join InvoicePay today',
              style: TextStyle(fontSize: 14, color: AppTheme.textMuted)),
          const SizedBox(height: 24),

          // Role selector
          Row(children: [
            _roleChip('freelance', 'Freelance', Icons.person_outline),
            const SizedBox(width: 10),
            _roleChip('entreprise', 'Entreprise', Icons.business_outlined),
          ]),
          const SizedBox(height: 20),

          IPTextField(
            controller: _emailCtrl,
            label: 'Email address',
            icon: Icons.email_outlined,
            keyboardType: TextInputType.emailAddress,
            validator: (v) {
              if (v == null || v.isEmpty) return 'Email required';
              if (!v.contains('@')) return 'Invalid email';
              return null;
            },
          ),
          const SizedBox(height: 14),

          IPTextField(
            controller: _passwordCtrl,
            label: 'Password (min. 12 characters)',
            icon: Icons.lock_outline,
            obscure: _obscure,
            suffix: IconButton(
              icon: Icon(_obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                  color: AppTheme.textMuted, size: 20),
              onPressed: () => setState(() => _obscure = !_obscure),
            ),
            validator: (v) {
              if (v == null || v.isEmpty) return 'Required';
              final r = PasswordRules.of(v);
              return r.errorMessage;
            },
          ),

          // Password strength indicator
          if (_passwordCtrl.text.isNotEmpty) ...[
            const SizedBox(height: 10),
            _buildStrengthIndicator(rules),
          ],

          const SizedBox(height: 14),

          IPTextField(
            controller: _confirmCtrl,
            label: 'Confirm password',
            icon: Icons.lock_outline,
            obscure: _obscureConfirm,
            suffix: IconButton(
              icon: Icon(_obscureConfirm ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                  color: AppTheme.textMuted, size: 20),
              onPressed: () => setState(() => _obscureConfirm = !_obscureConfirm),
            ),
            validator: (v) => v != _passwordCtrl.text ? 'Passwords do not match' : null,
          ),

          if (_error != null) ...[
            const SizedBox(height: 14),
            ErrorBanner(_error!),
          ],

          const SizedBox(height: 24),

          IPButton(
            onPressed: (_loading || (_passwordCtrl.text.isNotEmpty && !rules.isValid)) ? null : _submit,
            height: 50,
            child: _loading
                ? const SizedBox(width: 20, height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Text('Create Account',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white)),
          ),

          const SizedBox(height: 16),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Text('Already have an account? ',
                style: TextStyle(color: AppTheme.textMuted, fontSize: 13)),
            GestureDetector(
              onTap: () => Navigator.pushReplacement(context,
                  MaterialPageRoute(builder: (_) => const LoginScreen())),
              child: const Text('Sign in',
                  style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w700, fontSize: 13)),
            ),
          ]),
        ],
      ),
    );
  }

  Widget _buildStrengthIndicator(PasswordRules rules) {
    final score = rules.score;
    final colors = [AppTheme.accent, AppTheme.accent, AppTheme.warning, AppTheme.warning, AppTheme.success];
    final barColor = colors[score.clamp(0, 4)];
    final labels = ['Very weak', 'Weak', 'Fair', 'Strong', 'Very strong'];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: List.generate(5, (i) => Expanded(
          child: Container(
            margin: EdgeInsets.only(right: i < 4 ? 4 : 0),
            height: 4,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(2),
              color: i < score ? barColor : AppTheme.border,
            ),
          ),
        ))),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6, runSpacing: 6,
          children: [
            _ruleChip('12+ chars', rules.hasMinLength),
            _ruleChip('Uppercase', rules.hasUppercase),
            _ruleChip('Lowercase', rules.hasLowercase),
            _ruleChip('Number', rules.hasDigit),
            _ruleChip('Special char', rules.hasSpecial),
          ],
        ),
        const SizedBox(height: 4),
        Text(labels[score.clamp(0, 4)],
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: barColor)),
      ],
    );
  }

  Widget _ruleChip(String label, bool ok) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: ok ? AppTheme.success.withValues(alpha: 0.08) : AppTheme.bgCard,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: ok ? AppTheme.success.withValues(alpha: 0.3) : AppTheme.border,
        ),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(ok ? Icons.check_circle_outline : Icons.radio_button_unchecked,
            size: 11, color: ok ? AppTheme.success : AppTheme.textMuted),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600,
            color: ok ? AppTheme.success : AppTheme.textMuted)),
      ]),
    );
  }

  Widget _roleChip(String value, String label, IconData icon) {
    final selected = _role == value;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _role = value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: selected ? AppTheme.primaryLight : AppTheme.bgCard,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? AppTheme.primary : AppTheme.border,
              width: selected ? 2 : 1.5,
            ),
          ),
          child: Column(children: [
            Icon(icon, color: selected ? AppTheme.primary : AppTheme.textMuted, size: 20),
            const SizedBox(height: 4),
            Text(label, style: TextStyle(
              fontSize: 12.5, fontWeight: FontWeight.w700,
              color: selected ? AppTheme.primary : AppTheme.textMid,
            )),
          ]),
        ),
      ),
    );
  }
}



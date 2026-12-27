import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/ip_widgets.dart';
import 'mfa_screen.dart';
import 'register_screen.dart';
import 'forgot_password_screen.dart';
import 'home_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _loading = false, _obscure = true;
  String? _error;

  @override void dispose() { _emailCtrl.dispose(); _passwordCtrl.dispose(); super.dispose(); }

  Future<void> _submit() async {
    if (_loading || !_formKey.currentState!.validate()) return;
    setState(() { _loading = true; _error = null; });
    try {
      final result = await ApiService.login(_emailCtrl.text.trim(), _passwordCtrl.text);
      if (result['mfa_required'] == true) {
        if (!mounted) return;
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => MfaScreen(tempToken: result['access_token'])));
        return;
      }
      await ApiService.saveTokens(result['access_token'], result['refresh_token']);
      if (!mounted) return;
      // Même page d'accueil, en mode connecté
      Navigator.pushAndRemoveUntil(context,
          MaterialPageRoute(builder: (_) => const HomeScreen()), (_) => false);
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally { if (mounted) setState(() => _loading = false); }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width > 800;
    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg(context),
      body: wide ? _wideLayout() : _narrowLayout(),
    );
  }

  // â”€â”€ Wide layout: left creative panel + right form â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  Widget _wideLayout() => Row(children: [
    Expanded(flex: 5, child: _creativePanel()),
    Expanded(flex: 6, child: _formPanel()),
  ]);

  Widget _narrowLayout() => Column(children: [
    _narrowTopBar(),
    Expanded(child: Center(child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440),
        child: Column(children: [
          const IPLogo(size: 38), const SizedBox(height: 28),
          _buildForm(),
        ])),
    ))),
  ]);

  Widget _narrowTopBar() => Container(
    decoration: BoxDecoration(color: Theme.of(context).brightness == Brightness.dark ? AppTheme.dbgWhite : AppTheme.bgWhite,
        border: Border(bottom: BorderSide(color: AppTheme.borderColor(context)))),
    child: SafeArea(bottom: false, child: SizedBox(height: 60, child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(children: [
        GestureDetector(onTap: () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const HomeScreen())),
          child: const IPLogo(size: 26)),
        const Spacer(),
        const ThemeToggleBtn(), const SizedBox(width: 12),
        TextButton(onPressed: () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const RegisterScreen())),
          child: const Text('Sign up', style: TextStyle(fontWeight: FontWeight.w700))),
      ]),
    ))),
  );

  // â”€â”€ Creative left panel â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  Widget _creativePanel() {
    final photos = [
      'https://images.unsplash.com/photo-1573496359142-b8d87734a5a2?w=300&h=400&fit=crop&crop=faces',
      'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=300&h=350&fit=crop&crop=faces',
      'https://images.unsplash.com/photo-1500648767791-00dcc994a43e?w=300&h=380&fit=crop&crop=faces',
      'https://images.unsplash.com/photo-1619895862022-09114b41f16f?w=300&h=360&fit=crop&crop=faces',
    ];
    final titles = ['Designer', 'Developer', 'Photographer', 'Consultant'];
    final rates = ['\$70/h', '\$95/h', '\$60/h', '\$120/h'];

    return Container(
      decoration: const BoxDecoration(gradient: AppTheme.darkBgGradient),
      child: Stack(children: [
        // Blurred bg circles
        Positioned(top: -60, left: -60, child: _glowCircle(280, AppTheme.primary.withValues(alpha: 0.15))),
        Positioned(bottom: -40, right: -40, child: _glowCircle(220, AppTheme.secondary.withValues(alpha: 0.1))),
        // Content
        Padding(padding: const EdgeInsets.all(32), child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SafeArea(bottom: false, child: Row(children: [
              const IPLogo(size: 32),
              const Spacer(),
              GestureDetector(onTap: () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const HomeScreen())),
                child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.2))),
                  child: const Text('← Back to Home', style: TextStyle(color: Colors.white70, fontSize: 12)))),
              const SizedBox(width: 10),
              const ThemeToggleBtn(),
            ])),
            const SizedBox(height: 48),
            const Text('Join 50,000+', style: TextStyle(fontSize: 36, fontWeight: FontWeight.w900, color: Colors.white, height: 1.1)),
            ShaderMask(
              shaderCallback: (b) => const LinearGradient(colors: [AppTheme.primary, AppTheme.secondary]).createShader(b),
              child: const Text('Global Talents', style: TextStyle(fontSize: 36, fontWeight: FontWeight.w900, color: Colors.white, height: 1.1)),
            ),
            const SizedBox(height: 14),
            const Text('Connect with top professionals across every industry. Manage projects, invoice clients, and get paid securely.',
                style: TextStyle(color: Colors.white60, fontSize: 14, height: 1.65)),
            const SizedBox(height: 32),
            // Staggered photo collage
            SizedBox(height: 200, child: Row(children: [
              Expanded(child: Column(children: [
                Expanded(child: _photoCard(photos[0], titles[0], rates[0])),
                const SizedBox(height: 8),
                Expanded(child: _photoCard(photos[2], titles[2], rates[2])),
              ])),
              const SizedBox(width: 8),
              Expanded(child: Column(children: [
                const SizedBox(height: 20),
                Expanded(child: _photoCard(photos[1], titles[1], rates[1])),
                const SizedBox(height: 8),
                Expanded(child: _photoCard(photos[3], titles[3], rates[3])),
              ])),
            ])),
            const SizedBox(height: 28),
            // Trust badges
            Row(children: [
              _trustBadge('⭐', '4.9/5', 'Rating'),
              const SizedBox(width: 16),
              _trustBadge('🔒', '100%', 'Secure'),
              const SizedBox(width: 16),
              _trustBadge('💰', 'Escrow', 'Protected'),
            ]),
          ],
        )),
      ]),
    );
  }

  Widget _photoCard(String url, String title, String rate) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Stack(fit: StackFit.expand, children: [
        Image.network(url, fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => Container(
            decoration: BoxDecoration(gradient: LinearGradient(
              colors: [AppTheme.primary.withValues(alpha: 0.5), AppTheme.primaryDark],
              begin: Alignment.topLeft, end: Alignment.bottomRight)),
            child: Center(child: Icon(Icons.person, color: Colors.white.withValues(alpha: 0.5), size: 28)))),
        Container(decoration: BoxDecoration(gradient: LinearGradient(
          begin: Alignment.bottomCenter, end: Alignment.topCenter,
          colors: [Colors.black.withValues(alpha: 0.7), Colors.transparent]))),
        Positioned(bottom: 8, left: 8, right: 8, child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(title, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
            Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(color: AppTheme.secondary, borderRadius: BorderRadius.circular(10)),
              child: Text(rate, style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w700))),
          ],
        )),
      ]),
    );
  }

  Widget _glowCircle(double size, Color color) => Container(
    width: size, height: size,
    decoration: BoxDecoration(shape: BoxShape.circle, color: color,
        boxShadow: [BoxShadow(color: color, blurRadius: 60, spreadRadius: 20)]),
  );

  Widget _trustBadge(String emoji, String val, String label) => Row(mainAxisSize: MainAxisSize.min, children: [
    Text(emoji, style: const TextStyle(fontSize: 18)),
    const SizedBox(width: 6),
    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(val, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)),
      Text(label, style: const TextStyle(color: Colors.white54, fontSize: 10)),
    ]),
  ]);

  // â”€â”€ Form panel â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  Widget _formPanel() {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      color: dark ? AppTheme.dbg : AppTheme.bg,
      child: Center(child: SingleChildScrollView(
        padding: const EdgeInsets.all(40),
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 400),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              const SizedBox(),
              Row(children: [
                Text("New here? ", style: TextStyle(color: AppTheme.textMutedColor(context), fontSize: 13)),
                GestureDetector(
                  onTap: () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const RegisterScreen())),
                  child: const Text('Create account', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w700, fontSize: 13))),
              ]),
            ]),
            const SizedBox(height: 32),
            Text('Welcome back 👋', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: AppTheme.textColor(context))),
            const SizedBox(height: 6),
            Text('Sign in to your InvoicePay account', style: TextStyle(fontSize: 14, color: AppTheme.textMutedColor(context))),
            const SizedBox(height: 32),
            _buildForm(),
          ])),
      )),
    );
  }

  Widget _socialBtn(String emoji, String label) {
    return Expanded(child: IPButton(onPressed: () {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('$label sign-in coming soon'),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ));
    }, height: 46, outlined: true,
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Text(emoji, style: const TextStyle(fontSize: 16)),
        const SizedBox(width: 8),
        Text(label, style: TextStyle(fontWeight: FontWeight.w600, color: AppTheme.textColor(context))),
      ])));
  }

  Widget _buildForm() {
    return IPCard(elevated: true, child: Form(key: _formKey, child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IPTextField(controller: _emailCtrl, label: 'Email address', icon: Icons.email_outlined,
            keyboardType: TextInputType.emailAddress, onSubmitted: (_) => _submit(),
            validator: (v) { if (v == null || v.isEmpty) return 'Email required'; if (!v.contains('@')) return 'Invalid email'; return null; }),
        const SizedBox(height: 14),
        IPTextField(controller: _passwordCtrl, label: 'Password', icon: Icons.lock_outline, obscure: _obscure,
            onSubmitted: (_) => _submit(),
            suffix: IconButton(icon: Icon(_obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                color: AppTheme.textMuted, size: 20), onPressed: () => setState(() => _obscure = !_obscure)),
            validator: (v) => (v == null || v.isEmpty) ? 'Password required' : null),
        if (_error != null) ...[const SizedBox(height: 14), ErrorBanner(_error!)],
        const SizedBox(height: 8),
        Align(alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ForgotPasswordScreen())),
            style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: Size.zero),
            child: const Text('Forgot password?', style: TextStyle(color: AppTheme.primary, fontSize: 13, fontWeight: FontWeight.w600)))),
        const SizedBox(height: 16),
        IPButton(onPressed: _loading ? null : _submit, height: 50,
          child: _loading
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Text('Sign In', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white))),
        const SizedBox(height: 16),
        Row(children: [Expanded(child: Divider(color: AppTheme.borderColor(context))), Padding(padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text('or continue with', style: TextStyle(fontSize: 12, color: AppTheme.textMutedColor(context)))), Expanded(child: Divider(color: AppTheme.borderColor(context)))]),
        const SizedBox(height: 14),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          _socialBtn('🔵', 'Google'),
          const SizedBox(width: 10),
          _socialBtn('⬛', 'GitHub'),
        ]),
      ],
    )));
  }
}


import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/ip_widgets.dart';
import 'home_screen.dart';
import 'login_screen.dart';

class MfaScreen extends StatefulWidget {
  final String tempToken;
  const MfaScreen({super.key, required this.tempToken});
  @override
  State<MfaScreen> createState() => _MfaScreenState();
}

class _MfaScreenState extends State<MfaScreen> with SingleTickerProviderStateMixin {
  final _codeCtrl = TextEditingController();
  bool _loading = false;
  String? _error;
  late AnimationController _pulseCtrl;
  late Animation<double> _pulse;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(vsync: this, duration: const Duration(seconds: 2))
      ..repeat(reverse: true);
    _pulse = Tween<double>(begin: 1.0, end: 1.06)
        .animate(CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() { _codeCtrl.dispose(); _pulseCtrl.dispose(); super.dispose(); }

  Future<void> _submit() async {
    final code = _codeCtrl.text.trim();
    if (code.length != 6) { setState(() => _error = '6 digits required'); return; }
    setState(() { _loading = true; _error = null; });
    try {
      final result = await ApiService.validateMfa(widget.tempToken, code);
      await ApiService.saveTokens(result['access_token'], result['refresh_token']);
      if (!mounted) return;
      // Même page d'accueil, en mode connecté
      Navigator.pushAndRemoveUntil(context,
          MaterialPageRoute(builder: (_) => const HomeScreen()), (_) => false);
    } catch (e) {
      setState(() { _error = e.toString().replaceFirst('Exception: ', ''); _codeCtrl.clear(); });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bg,
      appBar: AppBar(
        backgroundColor: AppTheme.bgWhite,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppTheme.text),
          onPressed: () => Navigator.pushReplacement(context,
              MaterialPageRoute(builder: (_) => const LoginScreen())),
        ),
        bottom: const PreferredSize(preferredSize: Size.fromHeight(1),
            child: Divider(height: 1, color: AppTheme.border)),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              children: [
                const IPLogo(size: 44),
                const SizedBox(height: 32),
                IPCard(
                  elevated: true,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Icon
                      AnimatedBuilder(
                        animation: _pulse,
                        builder: (_, child) => Transform.scale(scale: _pulse.value, child: child),
                        child: Container(
                          width: 72, height: 72,
                          decoration: BoxDecoration(
                            color: AppTheme.primaryLight,
                            shape: BoxShape.circle,
                            border: Border.all(color: AppTheme.primary.withValues(alpha: 0.2), width: 2),
                          ),
                          child: const Icon(Icons.shield_outlined, color: AppTheme.primary, size: 34),
                        ),
                      ),
                      const SizedBox(height: 20),
                      const Text('Two-Factor Authentication',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppTheme.text)),
                      const SizedBox(height: 8),
                      const Text('Enter the 6-digit code from your authenticator app',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13.5, color: AppTheme.textMuted, height: 1.5)),
                      const SizedBox(height: 28),
                      // OTP field
                      Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppTheme.primary.withValues(alpha: 0.4), width: 2),
                          color: AppTheme.bgWhite,
                        ),
                        child: TextField(
                          controller: _codeCtrl,
                          keyboardType: TextInputType.number,
                          maxLength: 6,
                          textAlign: TextAlign.center,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          style: const TextStyle(fontSize: 32, letterSpacing: 14,
                              fontWeight: FontWeight.bold, color: AppTheme.text),
                          decoration: InputDecoration(
                            counterText: '',
                            hintText: '······',
                            hintStyle: TextStyle(color: AppTheme.textMuted.withValues(alpha: 0.4),
                                letterSpacing: 14, fontSize: 32),
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
                          ),
                          onChanged: (v) { if (v.length == 6) _submit(); },
                        ),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 14),
                        ErrorBanner(_error!),
                      ],
                      const SizedBox(height: 20),
                      IPButton(
                        onPressed: _loading ? null : _submit,
                        height: 50,
                        child: _loading
                            ? const SizedBox(width: 20, height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Text('Verify', style: TextStyle(fontSize: 15,
                                fontWeight: FontWeight.w700, color: Colors.white)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}


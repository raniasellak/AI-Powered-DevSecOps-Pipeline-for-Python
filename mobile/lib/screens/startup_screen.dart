import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../widgets/ip_widgets.dart';

/// Démarrage : reprend la session gardée, sinon ouvre la connexion.
class StartupScreen extends StatefulWidget {
  final AuthService? auth;
  const StartupScreen({super.key, this.auth});

  @override
  State<StartupScreen> createState() => _StartupScreenState();
}

class _StartupScreenState extends State<StartupScreen> {
  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final connected = await (widget.auth ?? AuthService()).restoreSession();
    if (!mounted) return;
    Navigator.pushReplacementNamed(context, connected ? '/profile' : '/login');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppTheme.scaffoldBg(context),
        body: const Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            IPLogo(size: 38),
            SizedBox(height: 28),
            CircularProgressIndicator(),
          ]),
        ),
      );
}

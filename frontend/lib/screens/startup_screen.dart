import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../theme/app_theme.dart';
import 'home_screen.dart';

/// Démarrage (ou actualisation de la page) : reprend la session gardée avant
/// d'ouvrir la page d'accueil, pour ne pas montrer un instant la page publique.
class StartupScreen extends StatefulWidget {
  const StartupScreen({super.key});

  @override
  State<StartupScreen> createState() => _StartupScreenState();
}

class _StartupScreenState extends State<StartupScreen> {
  final Future<bool> _session = ApiService.restoreSession();

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
        future: _session,
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return Scaffold(
              backgroundColor: AppTheme.scaffoldBg(context),
              body: const Center(child: CircularProgressIndicator()),
            );
          }
          return const HomeScreen(); // publique ou connectée selon la session
        },
      );
}

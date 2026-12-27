import 'package:flutter/material.dart';
import 'screens/login_screen.dart';
import 'screens/pay_link_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/startup_screen.dart';
import 'theme/app_theme.dart';

void main() => runApp(const InvoicePayApp());

class InvoicePayApp extends StatelessWidget {
  const InvoicePayApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeNotifier,
      builder: (_, mode, __) => MaterialApp(
        title: 'InvoicePay',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.theme,
        darkTheme: AppTheme.darkTheme,
        themeMode: mode,
        initialRoute: '/',
        routes: {
          '/': (_) => const StartupScreen(),
          '/login': (_) => const LoginScreen(),
          '/profile': (_) => const ProfileScreen(),
          '/pay': (_) => const PayLinkScreen(),
        },
      ),
    );
  }
}

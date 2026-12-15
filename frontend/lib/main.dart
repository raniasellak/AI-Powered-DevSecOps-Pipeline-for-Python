import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html show window;
import 'theme/app_theme.dart';
import 'screens/home_screen.dart';
import 'screens/verify_email_screen.dart';
import 'screens/reset_password_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
  ));
  runApp(const InvoicePayApp());
}

/// Parse URL parameters to handle email verify / password reset links
Widget _resolveInitialScreen() {
  if (!kIsWeb) return const HomeScreen();
  try {
    final href = html.window.location.href;
    final uri = Uri.parse(href);
    final path = uri.path;
    final token = uri.queryParameters['token'];

    if (path.contains('verify-email') && token != null && token.isNotEmpty) {
      return VerifyEmailScreen(token: token);
    }
    if (path.contains('reset-password') && token != null && token.isNotEmpty) {
      return ResetPasswordScreen(token: token);
    }
  } catch (_) {}
  return const HomeScreen();
}

class InvoicePayApp extends StatelessWidget {
  const InvoicePayApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeNotifier,
      builder: (_, mode, __) {
        return MaterialApp(
          title: 'InvoicePay — One Platform. Infinite Talents.',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.theme,
          darkTheme: AppTheme.darkTheme,
          themeMode: mode,
          home: _resolveInitialScreen(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
            child: child!,
          ),
        );
      },
    );
  }
}

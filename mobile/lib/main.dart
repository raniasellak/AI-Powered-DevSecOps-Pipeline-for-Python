import 'package:flutter/material.dart';
import 'screens/history_screen.dart';
import 'screens/invoices_screen.dart';
import 'screens/login_screen.dart';
import 'screens/pay_link_screen.dart';
import 'services/api_service.dart';

void main() => runApp(const InvoicePayApp());

class InvoicePayApp extends StatelessWidget {
  const InvoicePayApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'InvoicePay',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1A73E8)),
        useMaterial3: true,
      ),
      home: const _AuthGate(),
      onGenerateRoute: (settings) {
        final uri = Uri.tryParse(settings.name ?? '/');
        final path = uri?.path ?? settings.name;
        switch (path) {
          case '/login':
            return MaterialPageRoute(builder: (_) => const LoginScreen(), settings: settings);
          case '/invoices':
            return MaterialPageRoute(builder: (_) => const InvoicesScreen(), settings: settings);
          case '/history':
            return MaterialPageRoute(builder: (_) => const HistoryScreen(), settings: settings);
          case '/pay':
            final token = uri?.queryParameters['token'] ?? settings.arguments as String?;
            return MaterialPageRoute(builder: (_) => PayLinkScreen(token: token), settings: settings);
          default:
            return MaterialPageRoute(builder: (_) => const _AuthGate(), settings: settings);
        }
      },
    );
  }
}

class _AuthGate extends StatefulWidget {
  const _AuthGate();

  @override
  State<_AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<_AuthGate> {
  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final token = await ApiService.getAccessToken();
    if (!mounted) return;
    if (token != null && token.isNotEmpty) {
      Navigator.pushReplacementNamed(context, '/invoices');
    } else {
      Navigator.pushReplacementNamed(context, '/login');
    }
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}

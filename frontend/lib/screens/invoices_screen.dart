import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../widgets/ip_widgets.dart';

class InvoicesScreen extends StatefulWidget {
  const InvoicesScreen({super.key});
  @override
  State<InvoicesScreen> createState() => _InvoicesScreenState();
}

class _InvoicesScreenState extends State<InvoicesScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _fadeCtrl;
  late Animation<double> _fadeAnim;

  // DonnÃ©es mock â€” Ã  connecter Ã  l'API Invoices (P3) quand disponible
  final List<Map<String, dynamic>> _invoices = [
    {
      'id': 'INV-2026-001',
      'client': 'Acme Corp',
      'amount': 2500.00,
      'currency': 'MAD',
      'status': 'paid',
      'date': '01/12/2026',
      'due': '15/12/2026',
    },
    {
      'id': 'INV-2026-002',
      'client': 'TechStart SAS',
      'amount': 1800.00,
      'currency': 'MAD',
      'status': 'pending',
      'date': '05/12/2026',
      'due': '20/12/2026',
    },
    {
      'id': 'INV-2026-003',
      'client': 'Digital Agency',
      'amount': 4200.00,
      'currency': 'MAD',
      'status': 'overdue',
      'date': '10/11/2026',
      'due': '25/11/2026',
    },
    {
      'id': 'INV-2026-004',
      'client': 'StartupX',
      'amount': 950.00,
      'currency': 'MAD',
      'status': 'draft',
      'date': '08/12/2026',
      'due': '22/12/2026',
    },
  ];

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 600));
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
    _fadeCtrl.forward();
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final totalPaid = _invoices
        .where((i) => i['status'] == 'paid')
        .fold(0.0, (s, i) => s + (i['amount'] as double));
    final totalPending = _invoices
        .where((i) => i['status'] == 'pending')
        .fold(0.0, (s, i) => s + (i['amount'] as double));

    return Scaffold(
      backgroundColor: AppTheme.bg,
      body: FadeTransition(
          opacity: _fadeAnim,
          child: SafeArea(
            child: Column(
              children: [
                // â”€â”€ AppBar â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Row(
                    children: [
                      IconButton(
                        icon: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppTheme.textMuted,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.arrow_back,
                              color: AppTheme.text, size: 20),
                        ),
                        onPressed: () => Navigator.pop(context),
                      ),
                      const SizedBox(width: 10),
                      const Text('Mes Factures',
                          style: TextStyle(fontSize: 20,
                              fontWeight: FontWeight.bold, color: AppTheme.text)),
                      const Spacer(),
                      _newInvoiceBtn(),
                    ],
                  ),
                ),

                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        // â”€â”€ RÃ©sumÃ© â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
                        Row(children: [
                          Expanded(child: _summaryCard(
                            'EncaissÃ©',
                            '${totalPaid.toStringAsFixed(0)} MAD',
                            Icons.check_circle_outline,
                            AppTheme.secondary,
                            const LinearGradient(
                                colors: [Color(0xFF00B09B), AppTheme.secondary]),
                          )),
                          const SizedBox(width: 12),
                          Expanded(child: _summaryCard(
                            'En attente',
                            '${totalPending.toStringAsFixed(0)} MAD',
                            Icons.hourglass_empty,
                            Colors.orange,
                            const LinearGradient(
                                colors: [Color(0xFFf093fb), Color(0xFFf5576c)]),
                          )),
                        ]),
                        const SizedBox(height: 20),

                        // â”€â”€ Liste â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Toutes les factures',
                                style: TextStyle(fontSize: 16,
                                    fontWeight: FontWeight.bold, color: AppTheme.text)),
                            Text('${_invoices.length} factures',
                                style: TextStyle(
                                    color: AppTheme.textMuted,
                                    fontSize: 12)),
                          ],
                        ),
                        const SizedBox(height: 12),
                        ..._invoices.map((inv) => _invoiceTile(inv)),

                        SizedBox(height: 20),
                        // Note API
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppTheme.primary.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                                color: AppTheme.primary.withValues(alpha: 0.2)),
                          ),
                          child: Row(children: [
                            const Icon(Icons.info_outline,
                                color: AppTheme.primary, size: 18),
                            const SizedBox(width: 10),
                            Expanded(child: Text(
                              'Module Invoices (P3) : hash PDF + audit log chaÃ®nÃ© disponibles via l\'API /invoices.',
                              style: TextStyle(
                                  color: AppTheme.textMuted,
                                  fontSize: 11, height: 1.5),
                            )),
                          ]),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
    );
  }
  Widget _newInvoiceBtn() {
    return GestureDetector(
      onTap: () => _showComingSoon('CrÃ©ation de facture'),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          gradient: LinearGradient(
              colors: [AppTheme.primary, Color(0xFF3B82F6)]),
          borderRadius: BorderRadius.circular(10),
          boxShadow: [BoxShadow(
              color: AppTheme.primary.withValues(alpha: 0.4),
              blurRadius: 12, offset: const Offset(0, 4))],
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.add, color: AppTheme.text, size: 18),
            SizedBox(width: 6),
            Text('Nouvelle', style: TextStyle(color: AppTheme.text,
                fontWeight: FontWeight.bold, fontSize: 13)),
          ],
        ),
      ),
    );
  }

  Widget _summaryCard(String title, String value, IconData icon,
      Color color, LinearGradient gradient) {
    return IPCard(
      padding: const EdgeInsets.all(16),
      borderRadius: 16,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 36, height: 36,
          decoration: BoxDecoration(
              gradient: gradient, borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, color: AppTheme.text, size: 18),
        ),
        const SizedBox(height: 10),
        Text(title, style: TextStyle(
            color: AppTheme.textMuted, fontSize: 11)),
        const SizedBox(height: 2),
        Text(value, style: const TextStyle(
            color: AppTheme.text, fontWeight: FontWeight.bold, fontSize: 15)),
      ]),
    );
  }

  Widget _invoiceTile(Map<String, dynamic> inv) {
    final status = inv['status'] as String;
    final statusConfig = _statusConfig(status);
    return GestureDetector(
      onTap: () => _showComingSoon('DÃ©tail facture ${inv['id']}'),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppTheme.textMuted,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppTheme.textMuted),
        ),
        child: Row(children: [
          Container(
            width: 44, height: 44,
            decoration: BoxDecoration(
              gradient: statusConfig['gradient'] as LinearGradient,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(statusConfig['icon'] as IconData,
                color: AppTheme.text, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(inv['id'] as String,
                      style: const TextStyle(color: AppTheme.text,
                          fontWeight: FontWeight.bold, fontSize: 13)),
                  Text('${(inv['amount'] as double).toStringAsFixed(0)} ${inv['currency']}',
                      style: const TextStyle(color: AppTheme.text,
                          fontWeight: FontWeight.bold, fontSize: 14)),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(inv['client'] as String,
                      style: TextStyle(color: AppTheme.textMuted,
                          fontSize: 12)),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: (statusConfig['color'] as Color).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(statusConfig['label'] as String,
                        style: TextStyle(
                            color: statusConfig['color'] as Color,
                            fontSize: 10, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text('Ã‰chÃ©ance : ${inv['due']}',
                  style: TextStyle(color: AppTheme.textMuted,
                      fontSize: 11)),
            ],
          )),
        ]),
      ),
    );
  }

  Map<String, dynamic> _statusConfig(String status) {
    switch (status) {
      case 'paid':
        return {
          'label': 'PayÃ©e', 'color': AppTheme.secondary,
          'icon': Icons.check_circle,
          'gradient': const LinearGradient(
              colors: [Color(0xFF00B09B), AppTheme.secondary]),
        };
      case 'pending':
        return {
          'label': 'En attente', 'color': Colors.orange,
          'icon': Icons.access_time,
          'gradient': const LinearGradient(
              colors: [Color(0xFFf7971e), Color(0xFFffd200)]),
        };
      case 'overdue':
        return {
          'label': 'En retard', 'color': AppTheme.accent,
          'icon': Icons.warning_amber,
          'gradient': const LinearGradient(
              colors: [Color(0xFFf5576c), AppTheme.accent]),
        };
      default:
        return {
          'label': 'Brouillon', 'color': AppTheme.textMuted,
          'icon': Icons.edit_note,
          'gradient': const LinearGradient(
              colors: [Color(0xFF485563), Color(0xFF29323c)]),
        };
    }
  }

  void _showComingSoon(String feature) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('$feature â€” disponible dans la prochaine version'),
      backgroundColor: AppTheme.bgCard,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ));
  }
}

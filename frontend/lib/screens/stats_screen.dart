import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../widgets/ip_widgets.dart';

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});
  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _fadeCtrl;
  late Animation<double> _fadeAnim;
  int _selectedPeriod = 1; // 0=semaine, 1=mois, 2=annÃ©e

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
    return Scaffold(
      body: FadeTransition(
          opacity: _fadeAnim,
          child: SafeArea(
            child: Column(
              children: [
                // â”€â”€ AppBar â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Row(children: [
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
                    const Text('Statistiques',
                        style: TextStyle(fontSize: 20,
                            fontWeight: FontWeight.bold, color: AppTheme.text)),
                  ]),
                ),

                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        // â”€â”€ SÃ©lecteur pÃ©riode â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
                        IPCard(
                          padding: const EdgeInsets.all(6),
                          borderRadius: 14,
                          child: Row(
                            children: [
                              _periodChip(0, 'Semaine'),
                              _periodChip(1, 'Mois'),
                              _periodChip(2, 'AnnÃ©e'),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),

                        // â”€â”€ KPIs â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
                        Row(children: [
                          Expanded(child: _kpiCard('Chiffre d\'affaires',
                              '9 250 MAD', '+12%', Icons.trending_up,
                              const LinearGradient(
                                  colors: [AppTheme.primary, Color(0xFF3B82F6)]))),
                          const SizedBox(width: 12),
                          Expanded(child: _kpiCard('Factures Ã©mises',
                              '14', '+3', Icons.receipt_long,
                              const LinearGradient(
                                  colors: [Color(0xFF00B09B), AppTheme.secondary]))),
                        ]),
                        const SizedBox(height: 12),
                        Row(children: [
                          Expanded(child: _kpiCard('Taux de recouvrement',
                              '78%', '+5%', Icons.pie_chart,
                              const LinearGradient(
                                  colors: [Color(0xFFf093fb), Color(0xFFf5576c)]))),
                          const SizedBox(width: 12),
                          Expanded(child: _kpiCard('DÃ©lai moyen paiement',
                              '18 jours', '-2j', Icons.access_time,
                              const LinearGradient(
                                  colors: [Color(0xFF4facfe), Color(0xFF00f2fe)]))),
                        ]),
                        const SizedBox(height: 20),

                        // â”€â”€ Graphique revenus (simulÃ©) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
                        IPCard(
                          borderRadius: 16,
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text('Revenus mensuels',
                                      style: TextStyle(color: AppTheme.text,
                                          fontWeight: FontWeight.bold, fontSize: 15)),
                                  Text('2026',
                                      style: TextStyle(
                                          color: AppTheme.textMuted,
                                          fontSize: 12)),
                                ],
                              ),
                              const SizedBox(height: 20),
                              _barChart(),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),

                        // â”€â”€ Top clients â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
                        IPCard(
                          borderRadius: 16,
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Top Clients',
                                  style: TextStyle(color: AppTheme.text,
                                      fontWeight: FontWeight.bold, fontSize: 15)),
                              const SizedBox(height: 14),
                              _clientRow('Acme Corp', 4200, AppTheme.primary),
                              const SizedBox(height: 10),
                              _clientRow('TechStart SAS', 2800, AppTheme.secondary),
                              const SizedBox(height: 10),
                              _clientRow('Digital Agency', 1800, const Color(0xFFf093fb)),
                              const SizedBox(height: 10),
                              _clientRow('StartupX', 950, Colors.orange),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),

                        // â”€â”€ Status rÃ©partition â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
                        IPCard(
                          borderRadius: 16,
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('RÃ©partition des factures',
                                  style: TextStyle(color: AppTheme.text,
                                      fontWeight: FontWeight.bold, fontSize: 15)),
                              const SizedBox(height: 14),
                              _statusRow('PayÃ©es', 7, AppTheme.secondary, 14),
                              const SizedBox(height: 8),
                              _statusRow('En attente', 4, Colors.orange, 14),
                              const SizedBox(height: 8),
                              _statusRow('En retard', 2, AppTheme.accent, 14),
                              const SizedBox(height: 8),
                              _statusRow('Brouillons', 1, AppTheme.textMuted, 14),
                            ],
                          ),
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
  Widget _periodChip(int index, String label) {
    final selected = _selectedPeriod == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedPeriod = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            gradient: selected
                ? const LinearGradient(
                    colors: [AppTheme.primary, Color(0xFF3B82F6)])
                : null,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(label,
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: selected ? Colors.white : AppTheme.textMuted,
                  fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                  fontSize: 13)),
        ),
      ),
    );
  }

  Widget _kpiCard(String title, String value, String delta, IconData icon,
      LinearGradient gradient) {
    final positive = delta.startsWith('+') || delta.startsWith('-2');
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
            color: AppTheme.text, fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 2),
        Row(children: [
          Icon(positive ? Icons.arrow_upward : Icons.arrow_downward,
              size: 11, color: positive ? AppTheme.secondary : AppTheme.accent),
          const SizedBox(width: 2),
          Text(delta, style: TextStyle(
              fontSize: 11, fontWeight: FontWeight.w600,
              color: positive ? AppTheme.secondary : AppTheme.accent)),
        ]),
      ]),
    );
  }

  Widget _barChart() {
    final months = ['Jan', 'FÃ©v', 'Mar', 'Avr', 'Mai', 'Jun',
                    'Jul', 'AoÃ»', 'Sep', 'Oct', 'Nov', 'DÃ©c'];
    final values = [0.3, 0.5, 0.4, 0.7, 0.6, 0.8, 0.5, 0.9, 0.7, 0.85, 0.65, 0.95];
    return SizedBox(
      height: 120,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: List.generate(12, (i) {
          final isCurrentMonth = i == 11;
          return Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: i > 0 ? 2 : 0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  AnimatedContainer(
                    duration: Duration(milliseconds: 400 + i * 50),
                    height: 90 * values[i],
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: isCurrentMonth
                            ? [AppTheme.primary, Color(0xFF3B82F6)]
                            : [
                                AppTheme.primary.withValues(alpha: 0.6),
                                AppTheme.primary.withValues(alpha: 0.2),
                              ],
                      ),
                      borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(4)),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(months[i],
                      style: TextStyle(
                          fontSize: 8,
                          color: isCurrentMonth
                              ? AppTheme.primary
                              : AppTheme.textMuted,
                          fontWeight: isCurrentMonth
                              ? FontWeight.bold : FontWeight.normal)),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _clientRow(String name, int amount, Color color) {
    final max = 4200;
    final pct = amount / max;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(name, style: const TextStyle(color: AppTheme.text, fontSize: 13)),
            Text('$amount MAD',
                style: TextStyle(color: color, fontWeight: FontWeight.bold,
                    fontSize: 13)),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(
            value: pct,
            backgroundColor: AppTheme.textMuted,
            valueColor: AlwaysStoppedAnimation(color),
            minHeight: 4,
          ),
        ),
      ],
    );
  }

  Widget _statusRow(String label, int count, Color color, int total) {
    return Row(children: [
      Container(width: 10, height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
      const SizedBox(width: 10),
      Expanded(child: Text(label,
          style: const TextStyle(color: AppTheme.text, fontSize: 13))),
      Text('$count factures',
          style: TextStyle(color: AppTheme.textMuted, fontSize: 12)),
    ]);
  }
}

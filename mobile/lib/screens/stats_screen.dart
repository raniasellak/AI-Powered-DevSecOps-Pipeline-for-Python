import 'package:flutter/material.dart';

import '../models/invoice_entry.dart';
import '../models/invoice_stats.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/ip_widgets.dart';
import '../widgets/load_view.dart';

/// Statistiques réelles, calculées à partir des factures de l'utilisateur.
class StatsScreen extends StatefulWidget {
  final ApiService api;
  final DateTime? now;
  const StatsScreen({super.key, this.api = const ApiService(), this.now});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  StatsPeriod _period = StatsPeriod.month;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppTheme.scaffoldBg(context),
        appBar: AppBar(title: const Text('Statistiques')),
        body: LoadView<List<InvoiceEntry>>(
          load: widget.api.getInvoices,
          builder: (invoices, _) {
            if (invoices.isEmpty) {
              return const [
                EmptyState(
                    icon: Icons.bar_chart,
                    title: 'Pas encore de statistiques',
                    subtitle: 'Elles apparaîtront avec votre première facture.'),
              ];
            }
            final stats =
                InvoiceStats(invoices, _period, widget.now ?? DateTime.now());
            return _content(stats);
          },
        ),
      );

  List<Widget> _content(InvoiceStats stats) {
    final rate = stats.paidRate;
    final delay = stats.averageDelay;
    return [
      SegmentedButton<StatsPeriod>(
        showSelectedIcon: false,
        segments: [
          for (final p in StatsPeriod.values)
            ButtonSegment(value: p, label: Text(p.label)),
        ],
        selected: {_period},
        onSelectionChanged: (v) => setState(() => _period = v.first),
      ),
      const SizedBox(height: 16),
      Row(children: [
        _kpi('Encaissé TTC', formatMad(stats.revenue), Icons.trending_up,
            AppTheme.primary),
        const SizedBox(width: 12),
        _kpi('Factures émises', '${stats.issued}', Icons.receipt_long,
            AppTheme.success),
      ]),
      const SizedBox(height: 12),
      Row(children: [
        _kpi('Factures payées', rate == null ? '—' : '${(rate * 100).round()} %',
            Icons.pie_chart_outline, AppTheme.accent),
        const SizedBox(width: 12),
        _kpi('Délai moyen', _delay(delay), Icons.access_time,
            AppTheme.warning),
      ]),
      const SizedBox(height: 16),
      _section('Revenus mensuels ${stats.now.year}',
          [_MonthlyChart(stats.monthly)]),
      _section('Répartition des factures', [
        _share('Payées', stats.paidCount, stats.invoices.length,
            AppTheme.success),
        const SizedBox(height: 12),
        _share('En attente', stats.pendingCount, stats.invoices.length,
            AppTheme.warning),
      ]),
    ];
  }

  static String _delay(double? days) {
    if (days == null) return '—';
    if (days < 1) return 'Moins d\'un jour';
    final rounded = days.round();
    return '$rounded jour${rounded > 1 ? 's' : ''}';
  }

  Widget _kpi(String label, String value, IconData icon, Color color) =>
      Expanded(
        child: IPCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(height: 10),
              Text(label,
                  style: TextStyle(
                      fontSize: 12, color: AppTheme.textMutedColor(context))),
              const SizedBox(height: 2),
              FittedBox(
                child: Text(value,
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textColor(context))),
              ),
            ],
          ),
        ),
      );

  Widget _section(String title, List<Widget> children) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: IPCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title,
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textColor(context))),
              const SizedBox(height: 14),
              ...children,
            ],
          ),
        ),
      );

  Widget _share(String label, int count, int total, Color color) => Column(
        children: [
          Row(children: [
            Expanded(
                child: Text(label,
                    style: TextStyle(
                        fontSize: 13,
                        color: AppTheme.textMutedColor(context)))),
            Text('$count',
                style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textColor(context))),
          ]),
          const SizedBox(height: 6),
          LinearProgressIndicator(
              value: count / total,
              minHeight: 6,
              borderRadius: BorderRadius.circular(3),
              color: color,
              backgroundColor: AppTheme.borderColor(context)),
        ],
      );
}

/// Une barre par mois ; un appui sur un mois affiche son montant.
class _MonthlyChart extends StatefulWidget {
  final List<double> values;
  const _MonthlyChart(this.values);

  @override
  State<_MonthlyChart> createState() => _MonthlyChartState();
}

class _MonthlyChartState extends State<_MonthlyChart> {
  static const _names = [
    'Janvier', 'Février', 'Mars', 'Avril', 'Mai', 'Juin', //
    'Juillet', 'Août', 'Septembre', 'Octobre', 'Novembre', 'Décembre',
  ];
  int? _selected;

  @override
  Widget build(BuildContext context) {
    final values = widget.values;
    final max = values.reduce((a, b) => a > b ? a : b);
    final selected = _selected;
    final muted = AppTheme.textMutedColor(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
            selected == null
                ? 'Total : ${formatMad(values.reduce((a, b) => a + b))}'
                : '${_names[selected]} : ${formatMad(values[selected])}',
            style: TextStyle(fontSize: 13, color: muted)),
        const SizedBox(height: 12),
        Row(children: [
          for (var i = 0; i < values.length; i++)
            Expanded(
              child: Semantics(
                label: '${_names[i]} : ${formatMad(values[i])}',
                button: true,
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () =>
                      setState(() => _selected = selected == i ? null : i),
                  child: Column(children: [
                    SizedBox(
                      height: 110,
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: Container(
                          width: 14,
                          height: max == 0 ? 0 : 110 * values[i] / max,
                          decoration: BoxDecoration(
                            color: AppTheme.primary.withValues(
                                alpha: selected == null || selected == i
                                    ? 1
                                    : 0.35),
                            borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(4)),
                          ),
                        ),
                      ),
                    ),
                    Container(
                        height: 1, color: AppTheme.borderColor(context)),
                    const SizedBox(height: 6),
                    Text(_names[i][0],
                        style: TextStyle(fontSize: 11, color: muted)),
                  ]),
                ),
              ),
            ),
        ]),
      ],
    );
  }
}

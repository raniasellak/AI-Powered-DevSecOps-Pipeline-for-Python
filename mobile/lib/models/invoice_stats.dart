import 'invoice_entry.dart';

enum StatsPeriod {
  week('7 jours'),
  month('Mois'),
  year('Année');

  final String label;
  const StatsPeriod(this.label);
}

/// Statistiques calculées à partir des factures réelles.
class InvoiceStats {
  final List<InvoiceEntry> invoices;
  final StatsPeriod period;
  final DateTime now;
  InvoiceStats(this.invoices, this.period, this.now);

  /// Les dates sans fuseau renvoyées par l'API sont en UTC.
  static DateTime? _date(String? iso) {
    final d = iso == null ? null : DateTime.tryParse(iso);
    if (d == null || d.isUtc) return d?.toLocal();
    return DateTime.utc(d.year, d.month, d.day, d.hour, d.minute, d.second)
        .toLocal();
  }

  DateTime get _start => switch (period) {
        StatsPeriod.week => DateTime(now.year, now.month, now.day - 6),
        StatsPeriod.month => DateTime(now.year, now.month),
        StatsPeriod.year => DateTime(now.year),
      };

  bool _inPeriod(String? iso) {
    final date = _date(iso);
    return date != null && !date.isBefore(_start);
  }

  late final _issued = invoices.where((i) => _inPeriod(i.createdAt)).toList();
  late final _paid =
      invoices.where((i) => i.isPaid && _inPeriod(i.paidAt)).toList();

  /// Montant TTC encaissé pendant la période (comme dans « Mes factures »).
  double get revenue => _sum(_paid);
  int get issued => _issued.length;

  /// Part des factures émises pendant la période qui sont payées ; null si
  /// aucune facture.
  double? get paidRate => _issued.isEmpty
      ? null
      : _issued.where((i) => i.isPaid).length / _issued.length;

  /// Délai moyen entre facture et paiement, en jours ; null si aucun paiement.
  double? get averageDelay {
    final days = [
      for (final i in _paid)
        if (_date(i.createdAt) case final created?)
          _date(i.paidAt)!.difference(created).inMinutes / (24 * 60)
    ];
    return days.isEmpty ? null : days.reduce((a, b) => a + b) / days.length;
  }

  /// Montant TTC encaissé pour chaque mois de l'année en cours.
  late final List<double> monthly = [
    for (var month = 1; month <= 12; month++)
      _sum(invoices.where((i) {
        final date = i.isPaid ? _date(i.paidAt) : null;
        return date?.year == now.year && date?.month == month;
      }))
  ];

  int get paidCount => invoices.where((i) => i.isPaid).length;
  int get pendingCount => invoices.length - paidCount;

  static double _sum(Iterable<InvoiceEntry> list) =>
      list.fold(0, (total, i) => total + i.total);
}

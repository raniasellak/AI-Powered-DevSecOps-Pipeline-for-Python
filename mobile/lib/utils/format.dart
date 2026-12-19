/// 2400.5 → « 2 400,50 MAD »
String formatMad(num value) {
  final parts = value.abs().toStringAsFixed(2).split('.');
  final units = parts[0]
      .replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]} ');
  return '${value < 0 ? '-' : ''}$units,${parts[1]} MAD';
}

/// Montant décimal de l'API (« 1800.50 », en texte) → « 1 800,50 MAD »
String formatAmount(dynamic value) => formatMad(num.parse('$value'));

/// Date ISO de l'API → « 19/12/2026 »
String formatDate(String? iso) {
  final date = iso == null ? null : DateTime.tryParse(iso);
  if (date == null) return '—';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(date.day)}/${two(date.month)}/${date.year}';
}

// Mêmes règles que l'API pour les montants et les délais.

// Au plus 2 décimales
final _amountPattern = RegExp(r'^\d{1,8}(\.\d{1,2})?$');

/// Le clavier français propose la virgule, l'API attend un point.
String normalizedAmount(String? v) => (v ?? '').trim().replaceAll(',', '.');

String? validateAmount(String? v) {
  final amount = normalizedAmount(v);
  return _amountPattern.hasMatch(amount) && double.parse(amount) > 0
      ? null
      : 'Montant invalide (ex. 1800 ou 1800.50).';
}

String? validateDays(String? v) {
  final days = int.tryParse(v ?? '') ?? 0;
  return days < 1 || days > 365 ? 'Entre 1 et 365 jours.' : null;
}

String? Function(String?) validateLength(int min, int max) => (v) {
      final length = (v ?? '').trim().length;
      if (length < min) return 'Au moins $min caractères.';
      return length > max ? 'Au plus $max caractères.' : null;
    };

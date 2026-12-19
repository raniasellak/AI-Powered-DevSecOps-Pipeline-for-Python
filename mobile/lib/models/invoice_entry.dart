double _number(dynamic v) => v is num ? v.toDouble() : double.parse(v as String);

/// Une facture avec sa mission et sa preuve (format HistoryEntry de l'API).
class InvoiceEntry {
  final String id;
  final String number;
  final double amount; // HT
  final double taxRate;
  final String? createdAt;
  final bool linkUsed;
  final String missionTitle;
  final String missionStatus;
  final String? paidAt;
  final Map<String, dynamic>? proof;

  InvoiceEntry.fromJson(Map<String, dynamic> json)
      : id = json['invoice']['id'] as String,
        number = json['invoice']['number'] as String,
        amount = _number(json['invoice']['amount']),
        taxRate = _number(json['invoice']['tax_rate']),
        createdAt = json['invoice']['created_at'] as String?,
        linkUsed = json['invoice']['token_used'] == true,
        missionTitle = json['mission']['title'] as String,
        missionStatus = json['mission']['status'] as String,
        paidAt = json['mission']['paid_at'] as String?,
        proof = json['blockchain_proof'] as Map<String, dynamic>?;

  // C'est la mission qui porte le statut : token_used dit seulement que le
  // lien a été ouvert, pas que le paiement est confirmé.
  bool get isPaid => missionStatus == 'paid';
  String get statusLabel => isPaid ? 'Payée' : 'En attente';

  /// Le backend refuse un nouveau lien si le précédent a été utilisé.
  bool get canCreatePayLink => !isPaid && !linkUsed;

  // Arrondi comme dans le PDF du backend
  double get tax => (amount * taxRate * 100).round() / 100;
  double get total => amount + tax;
}

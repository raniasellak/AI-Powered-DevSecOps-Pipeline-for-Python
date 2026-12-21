import 'dart:convert';
import 'package:http/http.dart' as http;
import 'api_service.dart';

/// Erreur renvoyée quand l'utilisateur n'est pas connecté (pas de jeton, ou 401).
class NotLoggedInException implements Exception {
  @override
  String toString() => 'Connectez-vous pour continuer.';
}

/// Erreur métier lisible renvoyée par l'API (champ "detail" de FastAPI).
class ApiException implements Exception {
  final int statusCode;
  final String message;
  ApiException(this.statusCode, this.message);
  @override
  String toString() => message;
}

/// Accès au module P2 : offres, candidatures, missions.
/// Les contrôles d'accès sont faits par l'API ; l'écran affiche seulement
/// le message d'erreur renvoyé (403 rôle insuffisant, 404 ressource
/// introuvable ou d'une autre organisation, 409 conflit d'état).
class MissionsApi {
  static String get _base => ApiService.baseUrl;

  static Future<Map<String, String>> _headers() async {
    final token = await ApiService.getAccessToken();
    if (token == null || token.isEmpty) throw NotLoggedInException();
    return {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };
  }

  static dynamic _decode(http.Response r) {
    if (r.statusCode == 401) throw NotLoggedInException();
    final body = r.body.isEmpty ? null : jsonDecode(utf8.decode(r.bodyBytes));
    if (r.statusCode >= 200 && r.statusCode < 300) return body;
    throw ApiException(r.statusCode, _message(r.statusCode, body));
  }

  static String _message(int status, dynamic body) {
    final detail = body is Map ? body['detail'] : null;
    if (detail is String) return detail;
    if (detail is List && detail.isNotEmpty) {
      // Erreur de validation 422 : on affiche le premier champ refusé
      final first = detail.first;
      if (first is Map && first['msg'] != null) return 'Donnée invalide : ${first['msg']}';
    }
    switch (status) {
      case 403:
        return 'Action non autorisée pour votre rôle.';
      case 404:
        return 'Ressource introuvable.';
      case 409:
        return 'Action impossible dans l\'état actuel.';
      default:
        return 'Erreur serveur ($status).';
    }
  }

  static Future<dynamic> _get(String path) async =>
      _decode(await http.get(Uri.parse('$_base$path'), headers: await _headers()));

  static Future<dynamic> _post(String path, [Map<String, dynamic>? body]) async =>
      _decode(await http.post(Uri.parse('$_base$path'),
          headers: await _headers(), body: body == null ? null : jsonEncode(body)));

  // ── Offres ────────────────────────────────────────────────────────────────

  /// Offres publiées et non expirées. Les filtres sont appliqués par l'API :
  /// [q] cherche dans le titre et la description (sans tenir compte de la
  /// casse), [budgetMin] / [budgetMax] sont des montants décimaux ("1500").
  /// Pagination : [limit] entre 1 et 100, [offset] ≤ 10 000.
  static Future<List<Map<String, dynamic>>> listOffers({
    String? q,
    String? category,
    String? budgetMin,
    String? budgetMax,
    int limit = 50,
    int offset = 0,
  }) async {
    final params = <String, String>{
      if (q != null && q.isNotEmpty) 'q': q,
      if (category != null && category.isNotEmpty) 'category': category,
      if (budgetMin != null && budgetMin.isNotEmpty) 'budget_min': budgetMin,
      if (budgetMax != null && budgetMax.isNotEmpty) 'budget_max': budgetMax,
      'limit': '$limit',
      'offset': '$offset',
    };
    final query = Uri(queryParameters: params).query;
    return (await _get('/offers?$query') as List).cast<Map<String, dynamic>>();
  }

  static Future<Map<String, dynamic>> getOffer(String id) async =>
      await _get('/offers/$id') as Map<String, dynamic>;

  // ── Offres côté entreprise (owner / manager) ──────────────────────────────

  /// Crée l'offre en brouillon. [budget] est une chaîne décimale ("5000.00"),
  /// [deadline] une date "AAAA-MM-JJ" ou null.
  static Future<Map<String, dynamic>> createOffer({
    required String organisationId,
    required String title,
    required String description,
    String? category,
    required String budget,
    required int deliveryDays,
    String? deadline,
  }) async =>
      await _post('/offers', {
        'organization_id': organisationId,
        'title': title,
        'description': description,
        if (category != null && category.isNotEmpty) 'category': category,
        'budget': budget,
        'delivery_days': deliveryDays,
        if (deadline != null) 'application_deadline': deadline,
      }) as Map<String, dynamic>;

  static Future<Map<String, dynamic>> publishOffer(String id) async =>
      await _post('/offers/$id/publish') as Map<String, dynamic>;

  /// Toutes les offres de l'organisation (brouillons compris), plus récentes d'abord.
  static Future<List<Map<String, dynamic>>> organisationOffers(String orgId) async =>
      (await _get('/organisations/$orgId/offers?limit=100') as List)
          .cast<Map<String, dynamic>>();

  // ── Candidatures ─────────────────────────────────────────────────────────

  /// [amount] est une chaîne décimale ("1800.00") : l'API refuse les montants
  /// nuls, négatifs ou avec plus de 2 décimales.
  static Future<Map<String, dynamic>> apply(
      String offerId, String message, String amount, int deliveryDays) async =>
      await _post('/offers/$offerId/applications', {
        'message': message,
        'proposed_amount': amount,
        'delivery_days': deliveryDays,
      }) as Map<String, dynamic>;

  static Future<List<Map<String, dynamic>>> myApplications() async =>
      (await _get('/applications/me') as List).cast<Map<String, dynamic>>();

  /// Candidatures reçues sur une offre (owner / manager de l'organisation).
  static Future<List<Map<String, dynamic>>> offerApplications(String offerId) async =>
      (await _get('/offers/$offerId/applications?limit=100') as List)
          .cast<Map<String, dynamic>>();

  /// Retient la candidature : l'API crée la mission, attribue l'offre et
  /// refuse les autres candidatures en attente. Renvoie la mission.
  static Future<Map<String, dynamic>> acceptApplication(String id) async =>
      await _post('/applications/$id/accept') as Map<String, dynamic>;

  static Future<Map<String, dynamic>> rejectApplication(String id) async =>
      await _post('/applications/$id/reject') as Map<String, dynamic>;

  // ── Missions ──────────────────────────────────────────────────────────────

  static Future<List<Map<String, dynamic>>> listMissions() async =>
      (await _get('/missions') as List).cast<Map<String, dynamic>>();

  static Future<Map<String, dynamic>> deliver(String id) async =>
      await _post('/missions/$id/deliver') as Map<String, dynamic>;

  static Future<Map<String, dynamic>> confirm(String id) async =>
      await _post('/missions/$id/confirm') as Map<String, dynamic>;

  static Future<Map<String, dynamic>> approvePayment(String id) async =>
      await _post('/missions/$id/approve-payment') as Map<String, dynamic>;

  // ── Paiement PayPal (module P4) ───────────────────────────────────────────

  /// Crée le paiement (ou renvoie celui en attente). Aucun montant n'est
  /// envoyé : l'API le lit sur la mission. Réponse : approve_url (lien
  /// PayPal), amount, currency, fraud_score, fraud_reasons.
  static Future<Map<String, dynamic>> pay(String id) async =>
      await _post('/missions/$id/pay') as Map<String, dynamic>;

  /// Deuxième accord finance, exigé par l'API au-dessus du seuil.
  static Future<Map<String, dynamic>> secondApproval(String id) async =>
      await _post('/missions/$id/second-approval') as Map<String, dynamic>;
}

/// Libellés français des statuts renvoyés par l'API.
const Map<String, String> statusLabels = {
  // offres
  'draft': 'Brouillon',
  'published': 'Publiée',
  'assigned': 'Attribuée',
  'cancelled': 'Annulée',
  'expired': 'Expirée',
  // candidatures
  'pending': 'En attente',
  'accepted': 'Retenue',
  'rejected': 'Refusée',
  // missions
  'delivered': 'Livrée',
  'confirmed': 'Confirmée',
  'invoiced': 'Facturée',
  'paid': 'Payée',
};

String statusLabel(String? s) => statusLabels[s] ?? (s ?? '');

/// "2026-12-18T10:00:00Z" -> "18/12/2026"
String shortDate(String? iso) {
  if (iso == null || iso.isEmpty) return '';
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year}';
}

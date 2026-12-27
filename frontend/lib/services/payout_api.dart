import 'dart:convert';
import 'package:http/http.dart' as http;
import 'api_service.dart';

/// Compte de versement du freelance (P4, EF-31) : /me/payout-account.
/// L'API ne renvoie jamais l'IBAN complet, seulement une version masquée.
class PayoutApi {
  static String _detail(http.Response r, String fallback) {
    try {
      final body = jsonDecode(r.body);
      if (body is Map && body['detail'] is String) return body['detail'];
      if (body is Map && body['detail'] is List) return 'IBAN ou code invalide.';
    } catch (_) {}
    return fallback;
  }

  /// null si aucun compte n'est encore enregistré.
  static Future<Map<String, dynamic>?> get() async {
    final r = await http.get(Uri.parse('$baseUrl/me/payout-account'),
        headers: await ApiService.authHeaders());
    if (r.statusCode == 200) return jsonDecode(r.body);
    if (r.statusCode == 404) return null;
    throw Exception(_detail(r, 'Chargement impossible'));
  }

  /// Crée le compte (actif tout de suite) ou demande sa modification
  /// (active après le délai). Le code MFA est obligatoire.
  static Future<Map<String, dynamic>> save(
      String holderName, String iban, String code) async {
    final r = await http.put(
      Uri.parse('$baseUrl/me/payout-account'),
      headers: await ApiService.authHeaders(),
      body: jsonEncode({'holder_name': holderName, 'iban': iban, 'code': code}),
    );
    if (r.statusCode == 200 || r.statusCode == 201 || r.statusCode == 202) {
      return jsonDecode(r.body);
    }
    throw Exception(_detail(r, 'Enregistrement impossible'));
  }

  static Future<Map<String, dynamic>> cancelPending() async {
    final r = await http.delete(Uri.parse('$baseUrl/me/payout-account/pending'),
        headers: await ApiService.authHeaders());
    if (r.statusCode == 200) return jsonDecode(r.body);
    throw Exception(_detail(r, 'Annulation impossible'));
  }
}

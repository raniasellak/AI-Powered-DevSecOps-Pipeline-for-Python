import 'dart:convert';
import 'package:http/http.dart' as http;

import 'auth_service.dart';

const String _baseUrl = '$apiBaseUrl/v1';

class ApiService {
  const ApiService();

  // Jeton lu à chaque appel dans le stockage chiffré
  Future<Map<String, String>> _headers() async {
    final token = await AuthService.getAccessToken();
    return {
      if (token != null) 'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
    };
  }

  // Récupère les factures d'une mission
  Future<Map<String, dynamic>> getInvoice(String invoiceId) async {
    final res = await http.get(
      Uri.parse('$_baseUrl/invoices/$invoiceId'),
      headers: await _headers(),
    );
    _check(res);
    return jsonDecode(res.body);
  }

  // Génère le lien de paiement signé
  Future<Map<String, dynamic>> getPayLink(String invoiceId) async {
    final res = await http.post(
      Uri.parse('$_baseUrl/invoices/$invoiceId/pay-link'),
      headers: await _headers(),
    );
    _check(res);
    return jsonDecode(res.body);
  }

  // Consomme le lien de paiement à usage unique : POST (jamais GET, pour
  // qu'un aperçu de lien ou un robot ne le consomme pas à la place du payeur).
  // Route publique : le token signé du lien suffit.
  Future<Map<String, dynamic>> consumePayLink(String payToken) async {
    final res = await http.post(
      Uri.parse('$_baseUrl/pay/$payToken'),
      headers: {'Content-Type': 'application/json'},
    );
    _check(res);
    return jsonDecode(res.body);
  }

  // Historique des missions payées du freelance connecté
  Future<List<dynamic>> getHistory() async {
    final res = await http.get(
      Uri.parse('$_baseUrl/me/history'),
      headers: await _headers(),
    );
    _check(res);
    return jsonDecode(res.body);
  }

  // Preuve blockchain d'une facture
  Future<Map<String, dynamic>> getProof(String invoiceId) async {
    final res = await http.get(
      Uri.parse('$_baseUrl/invoices/$invoiceId/proof'),
      headers: await _headers(),
    );
    _check(res);
    return jsonDecode(res.body);
  }

  void _check(http.Response res) {
    if (res.statusCode == 401) {
      throw const AuthException('Session expirée, reconnectez-vous.');
    }
    if (res.statusCode >= 400) {
      throw Exception('Erreur API ${res.statusCode}: ${res.body}');
    }
  }
}

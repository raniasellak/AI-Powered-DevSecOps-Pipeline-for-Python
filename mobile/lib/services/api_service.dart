import 'dart:convert';
import 'package:http/http.dart' as http;

import '../models/invoice_entry.dart';
import 'auth_service.dart';

const String _baseUrl = '$apiBaseUrl/v1';

/// Refus de l'API ; le message du backend peut être affiché tel quel.
class ApiException implements Exception {
  final String message;
  const ApiException(this.message);

  factory ApiException.fromResponse(http.Response res) {
    try {
      final detail = (jsonDecode(res.body) as Map<String, dynamic>)['detail'];
      if (detail is String) return ApiException(detail);
    } catch (_) {
      // réponse non JSON : message générique ci-dessous
    }
    return ApiException('Erreur du serveur (${res.statusCode}).');
  }

  @override
  String toString() => message;
}

class ApiService {
  static final _sharedClient = http.Client();
  final http.Client? client;
  const ApiService({this.client});

  http.Client get _http => client ?? _sharedClient;

  // Jeton lu à chaque appel dans le stockage chiffré
  Future<Map<String, String>> _headers() async {
    final token = await AuthService.getAccessToken();
    return {
      if (token != null) 'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
    };
  }

  // Toutes les factures du freelance connecté, payées ou en attente
  Future<List<InvoiceEntry>> getInvoices() => _entries('/me/invoices');

  Future<List<InvoiceEntry>> _entries(String path) async {
    final res = await _http.get(
      Uri.parse('$_baseUrl$path'),
      headers: await _headers(),
    );
    _check(res);
    return (jsonDecode(res.body) as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .where((e) => e['invoice'] != null)
        .map(InvoiceEntry.fromJson)
        .toList();
  }

  // Génère le lien de paiement signé
  Future<Map<String, dynamic>> getPayLink(String invoiceId) async {
    final res = await _http.post(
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
    final res = await _http.post(
      Uri.parse('$_baseUrl/pay/$payToken'),
      headers: {'Content-Type': 'application/json'},
    );
    _check(res);
    return jsonDecode(res.body);
  }

  // Historique des missions payées du freelance connecté
  Future<List<InvoiceEntry>> getHistory() => _entries('/me/history');

  // Preuve blockchain d'une facture
  Future<Map<String, dynamic>> getProof(String invoiceId) async {
    final res = await _http.get(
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
      throw ApiException.fromResponse(res);
    }
  }
}

import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

/// URL de base injectable via : --dart-define=API_BASE_URL=https://...
const String _kApiBase = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://localhost:8000',
);

class UnauthorizedException implements Exception {
  final String message;
  const UnauthorizedException([this.message = 'Session expirée. Veuillez vous reconnecter.']);
  @override
  String toString() => message;
}

class ApiService {
  static const _storage = FlutterSecureStorage();
  static const String baseUrl = _kApiBase;
  static const String _v1 = '$_kApiBase/v1';

  const ApiService();

  // ── Stockage sécurisé des tokens (R18) ────────────────────────────────────

  static Future<void> saveTokens(String access, String refresh) async {
    await _storage.write(key: 'access_token', value: access);
    await _storage.write(key: 'refresh_token', value: refresh);
  }

  static Future<String?> getAccessToken() => _storage.read(key: 'access_token');

  static Future<String?> getRefreshToken() => _storage.read(key: 'refresh_token');

  static Future<void> clearTokens() async {
    await _storage.delete(key: 'access_token');
    await _storage.delete(key: 'refresh_token');
  }

  Future<Map<String, String>> _authHeaders() async {
    final token = await getAccessToken();
    if (token == null || token.isEmpty) {
      throw const UnauthorizedException('Non connecté. Veuillez vous connecter.');
    }
    return {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
    };
  }

  // ── Authentification ──────────────────────────────────────────────────────

  Future<Map<String, dynamic>> login(String email, String password) async {
    final res = await http.post(
      Uri.parse('$baseUrl/auth/login'),
      headers: {'Content-Type': 'application/x-www-form-urlencoded'},
      body: {'username': email.trim(), 'password': password},
    );
    if (res.statusCode >= 400) {
      throw Exception(_extractDetail(res));
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> validateMfa(String tempToken, String code) async {
    final res = await http.post(
      Uri.parse('$baseUrl/auth/mfa/validate'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'temp_token': tempToken, 'code': code.trim()}),
    );
    if (res.statusCode >= 400) {
      throw Exception(_extractDetail(res));
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  Future<void> logout() async {
    final refresh = await getRefreshToken();
    final token = await getAccessToken();
    if (refresh != null && token != null) {
      try {
        await http.post(
          Uri.parse('$baseUrl/auth/logout'),
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({'refresh_token': refresh}),
        );
      } catch (_) {}
    }
    await clearTokens();
  }

  Future<Map<String, dynamic>> getMe() async {
    final res = await http.get(
      Uri.parse('$baseUrl/auth/me'),
      headers: await _authHeaders(),
    );
    _check(res);
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  // ── Factures (P3) ─────────────────────────────────────────────────────────

  /// Liste toutes les factures visibles (payées et en attente).
  Future<List<Map<String, dynamic>>> listInvoices() async {
    final res = await http.get(
      Uri.parse('$_v1/invoices'),
      headers: await _authHeaders(),
    );
    _check(res);
    return (jsonDecode(res.body) as List).cast<Map<String, dynamic>>();
  }

  /// Détail d'une facture.
  Future<Map<String, dynamic>> getInvoice(String invoiceId) async {
    final res = await http.get(
      Uri.parse('$_v1/invoices/$invoiceId'),
      headers: await _authHeaders(),
    );
    _check(res);
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  /// Vérifie l'intégrité cryptographique (SHA-256 PDF vs preuve blockchain).
  Future<Map<String, dynamic>> verifyInvoice(String invoiceId) async {
    final res = await http.get(
      Uri.parse('$_v1/invoices/$invoiceId/verify'),
      headers: await _authHeaders(),
    );
    _check(res);
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  /// Génère le lien de paiement signé à usage unique (48h).
  Future<Map<String, dynamic>> getPayLink(String invoiceId) async {
    final res = await http.post(
      Uri.parse('$_v1/invoices/$invoiceId/pay-link'),
      headers: await _authHeaders(),
    );
    _check(res);
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  /// Consomme le lien de paiement à usage unique : POST (jamais GET).
  /// Route publique : le token signé du lien suffit.
  Future<Map<String, dynamic>> consumePayLink(String payToken) async {
    final res = await http.post(
      Uri.parse('$_v1/pay/$payToken'),
      headers: {'Content-Type': 'application/json'},
    );
    _check(res, allowUnauthorizedAsError: true);
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  /// Historique des missions payées du freelance connecté.
  Future<List<Map<String, dynamic>>> getHistory() async {
    final res = await http.get(
      Uri.parse('$_v1/me/history'),
      headers: await _authHeaders(),
    );
    _check(res);
    return (jsonDecode(res.body) as List).cast<Map<String, dynamic>>();
  }

  /// Preuve blockchain d'une facture.
  Future<Map<String, dynamic>> getProof(String invoiceId) async {
    final res = await http.get(
      Uri.parse('$_v1/invoices/$invoiceId/proof'),
      headers: await _authHeaders(),
    );
    _check(res);
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  void _check(http.Response res, {bool allowUnauthorizedAsError = false}) {
    if (res.statusCode == 401 && !allowUnauthorizedAsError) {
      throw const UnauthorizedException();
    }
    if (res.statusCode >= 400) {
      throw Exception(_extractDetail(res));
    }
  }

  String _extractDetail(http.Response res) {
    try {
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic> && decoded['detail'] != null) {
        return decoded['detail'].toString();
      }
    } catch (_) {}
    return 'Erreur API ${res.statusCode}';
  }
}

import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

// ── URL de l'API par environnement ──────────────────────────────────────────
//
// En développement local  : http://localhost:8000
// En production / staging : https://invoicepay-api.onrender.com   (ou variable d'env)
//
// Pour changer l'environnement, modifier la constante _kApiBase ci-dessous
// ou injecter via --dart-define=API_BASE_URL=https://...
//
// Ne jamais coder une URL de production en http:// — les tokens transiteraient
// en clair sur le réseau (R18, OWASP M9).

const String _kApiBase = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://localhost:8000',
);

/// URL de base exposée aux autres modules.
const String baseUrl = _kApiBase;

// ── Stockage sécurisé des tokens ───────────────────────────────────────────
//
// flutter_secure_storage chiffre les valeurs :
//   - Android : Android Keystore
//   - iOS     : Keychain
//   - Web     : localStorage + clé AES générée en mémoire (acceptable en dev)
//
// SharedPreferences stockait les tokens en clair dans les préférences de
// l'application, lisibles sans root sur certains appareils (R18, CWE-312).

const _storage = FlutterSecureStorage();

class ApiService {
  static const String baseUrl = _kApiBase;
  static final ApiService instance = ApiService._();
  ApiService._();

  // ── Token storage ──────────────────────────────────────────────────────────

  static Future<void> saveTokens(String access, String refresh) async {
    await _storage.write(key: 'access_token', value: access);
    await _storage.write(key: 'refresh_token', value: refresh);
  }

  static Future<String?> getAccessToken() async {
    return _storage.read(key: 'access_token');
  }

  static Future<String?> getRefreshToken() async {
    return _storage.read(key: 'refresh_token');
  }

  static Future<void> clearTokens() async {
    await _storage.delete(key: 'access_token');
    await _storage.delete(key: 'refresh_token');
  }

  static Map<String, String> get _jsonHeaders => {
        'Content-Type': 'application/json',
      };

  static Future<Map<String, String>> authHeaders() async {
    final token = await getAccessToken();
    return {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  // ── Auth ───────────────────────────────────────────────────────────────────

  /// Login — retourne la réponse brute (peut contenir mfa_required=true)
  static Future<Map<String, dynamic>> login(
      String email, String password) async {
    final response = await http.post(
      Uri.parse('$baseUrl/auth/login'),
      headers: {'Content-Type': 'application/x-www-form-urlencoded'},
      body: {'username': email, 'password': password},
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    }
    final err = jsonDecode(response.body);
    throw Exception(err['detail'] ?? 'Échec de connexion');
  }

  /// Valide le code TOTP après login MFA
  static Future<Map<String, dynamic>> validateMfa(
      String tempToken, String code) async {
    final response = await http.post(
      Uri.parse('$baseUrl/auth/mfa/validate'),
      headers: _jsonHeaders,
      body: jsonEncode({'temp_token': tempToken, 'code': code}),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    }
    final err = jsonDecode(response.body);
    throw Exception(err['detail'] ?? 'Code MFA invalide');
  }

  /// Profil de l'utilisateur connecté
  static Future<Map<String, dynamic>> getMe() async {
    final headers = await authHeaders();
    final response = await http.get(
      Uri.parse('$baseUrl/auth/me'),
      headers: headers,
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    }
    throw Exception('Non autorisé');
  }

  /// Logout
  static Future<void> logout() async {
    final refresh = await getRefreshToken() ?? '';
    final headers = await authHeaders();
    await http.post(
      Uri.parse('$baseUrl/auth/logout'),
      headers: headers,
      body: jsonEncode({'refresh_token': refresh}),
    );
    await clearTokens();
  }

  // ── Organisations ──────────────────────────────────────────────────────────

  static Future<List<dynamic>> getMembers(String orgId) async {
    final headers = await authHeaders();
    final response = await http.get(
      Uri.parse('$baseUrl/organisations/$orgId/members'),
      headers: headers,
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    }
    throw Exception('Impossible de charger les membres');
  }

  static Future<Map<String, dynamic>> inviteMember(
      String orgId, String email, String role) async {
    final headers = await authHeaders();
    final response = await http.post(
      Uri.parse('$baseUrl/organisations/$orgId/members'),
      headers: headers,
      body: jsonEncode({'email': email, 'org_role': role}),
    );
    if (response.statusCode == 201) {
      return jsonDecode(response.body);
    }
    final err = jsonDecode(response.body);
    throw Exception(err['detail'] ?? 'Invitation échouée');
  }

  static Future<void> removeMember(String orgId, String memberId) async {
    final headers = await authHeaders();
    final response = await http.delete(
      Uri.parse('$baseUrl/organisations/$orgId/members/$memberId'),
      headers: headers,
    );
    if (response.statusCode != 204) {
      final err = jsonDecode(response.body);
      throw Exception(err['detail'] ?? 'Suppression échouée');
    }
  }

  static Future<Map<String, dynamic>> getOrganisation(String orgId) async {
    final headers = await authHeaders();
    final response = await http.get(
      Uri.parse('$baseUrl/organisations/$orgId'),
      headers: headers,
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    }
    throw Exception('Organisation introuvable');
  }
}

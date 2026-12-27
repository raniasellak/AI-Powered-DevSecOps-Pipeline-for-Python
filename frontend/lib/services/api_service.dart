import 'dart:convert';
import 'package:flutter/foundation.dart';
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

  /// Vrai si une session est gardée dans ce navigateur (affichage seulement :
  /// les droits sont toujours contrôlés par l'API).
  static final ValueNotifier<bool> connected = ValueNotifier(false);

  /// Renouvellement en cours, partagé par toutes les requêtes : le jeton de
  /// rafraîchissement ne sert qu'une fois, un rejeu couperait la session.
  static Future<String?>? _refreshing;

  static Future<void> saveTokens(String access, String refresh) async {
    await _storage.write(key: 'access_token', value: access);
    await _storage.write(key: 'refresh_token', value: refresh);
    connected.value = true;
  }

  /// Jeton d'accès, renouvelé s'il a expiré. Null si la session est finie.
  static Future<String?> getAccessToken() async {
    final token = await _storage.read(key: 'access_token');
    if (token == null || !_isExpired(token)) return token;
    return _refreshing ??=
        _refreshSession(token).whenComplete(() => _refreshing = null);
  }

  /// Date d'expiration lue dans le jeton (marge de 30 s). Un jeton illisible
  /// est laissé tel quel : l'API décidera.
  static bool _isExpired(String token) {
    try {
      final payload = jsonDecode(utf8.decode(
          base64Url.decode(base64Url.normalize(token.split('.')[1]))));
      final exp = DateTime.fromMillisecondsSinceEpoch(
          (payload['exp'] as num).toInt() * 1000);
      return DateTime.now().isAfter(exp.subtract(const Duration(seconds: 30)));
    } catch (_) {
      return false;
    }
  }

  static Future<String?> _refreshSession(String expired) async {
    final refresh = await getRefreshToken();
    if (refresh == null || refresh.isEmpty) {
      await clearTokens();
      return null;
    }
    final http.Response r;
    try {
      r = await http.post(
        Uri.parse('$baseUrl/auth/refresh'),
        headers: _jsonHeaders,
        body: jsonEncode({'refresh_token': refresh}),
      );
    } catch (_) {
      return expired; // serveur injoignable : la session est gardée
    }
    // Déconnexion ou renouvellement dans un autre onglet pendant l'appel
    if (await getRefreshToken() != refresh) {
      return _storage.read(key: 'access_token');
    }
    if (r.statusCode == 200) {
      final tokens = jsonDecode(r.body);
      await saveTokens(tokens['access_token'], tokens['refresh_token']);
      return tokens['access_token'] as String;
    }
    if (r.statusCode == 401) {
      await clearTokens();
      return null;
    }
    return expired;
  }

  /// Au démarrage : vrai si une session gardée est encore acceptée par l'API.
  static Future<bool> restoreSession() async {
    try {
      final token = await getAccessToken();
      if (token == null || token.isEmpty) return false;
      try {
        final r = await http.get(Uri.parse('$baseUrl/auth/me'),
            headers: {'Authorization': 'Bearer $token'});
        if (r.statusCode == 401) {
          await clearTokens();
          return false;
        }
      } catch (_) {
        // serveur injoignable : la session est gardée
      }
      connected.value = true;
      return true;
    } catch (_) {
      return false; // stockage illisible : page publique
    }
  }

  static Future<String?> getRefreshToken() async {
    return _storage.read(key: 'refresh_token');
  }

  static Future<void> clearTokens() async {
    await _storage.delete(key: 'access_token');
    await _storage.delete(key: 'refresh_token');
    connected.value = false;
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
  /// Changement de mot de passe (utilisateur connecté).
  /// Retourne une nouvelle paire de jetons : toutes les autres
  /// sessions sont révoquées par le backend.
  static Future<Map<String, dynamic>> changePassword(
      String currentPassword, String newPassword) async {
    final headers = await authHeaders();
    final response = await http.post(
      Uri.parse('$baseUrl/auth/change-password'),
      headers: headers,
      body: jsonEncode({
        'current_password': currentPassword,
        'new_password': newPassword,
      }),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    }
    final err = jsonDecode(response.body);
    throw Exception(err['detail'] ?? 'Changement impossible');
  }

  /// Mise à jour du profil (PATCH /auth/me)
  static Future<Map<String, dynamic>> updateProfile({
    String? displayName,
    String? bio,
    String? avatarUrl,
    String? location,
    String? skills,
    String? hourlyRate,
  }) async {
    final headers = await authHeaders();
    final body = <String, dynamic>{};
    if (displayName != null) body['display_name'] = displayName;
    if (bio != null) body['bio'] = bio;
    if (avatarUrl != null) body['avatar_url'] = avatarUrl;
    if (location != null) body['location'] = location;
    if (skills != null) body['skills'] = skills;
    if (hourlyRate != null) body['hourly_rate'] = hourlyRate;
    final response = await http.patch(
      Uri.parse('$baseUrl/auth/me'),
      headers: headers,
      body: jsonEncode(body),
    );
    if (response.statusCode == 200) return jsonDecode(response.body);
    final err = jsonDecode(response.body);
    throw Exception(err['detail'] ?? 'Mise à jour impossible');
  }

  /// Liste des freelances inscrits (GET /auth/freelancers)
  static Future<List<dynamic>> getFreelancers({String? q}) async {
    final uri = Uri.parse('$baseUrl/auth/freelancers')
        .replace(queryParameters: q != null && q.isNotEmpty ? {'q': q} : null);
    final response = await http.get(uri);
    if (response.statusCode == 200) return jsonDecode(response.body);
    return [];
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
    try {
      final headers = await authHeaders(); // peut renouveler les jetons
      final refresh = await getRefreshToken() ?? '';
      await http.post(
        Uri.parse('$baseUrl/auth/logout'),
        headers: headers,
        body: jsonEncode({'refresh_token': refresh}),
      );
    } catch (_) {
      // serveur injoignable : la session est quand même effacée ici
    } finally {
      await clearTokens();
    }
  }

  // ── Organisations ──────────────────────────────────────────────────────────

  /// Organisations dont l'utilisateur connecté est membre.
  /// Vide pour un compte entreprise qui n'a pas encore créé son entreprise.
  static Future<List<dynamic>> getMyOrganisations() async {
    final headers = await authHeaders();
    final response = await http.get(
      Uri.parse('$baseUrl/organisations/mine'),
      headers: headers,
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    }
    throw Exception('Impossible de charger vos organisations');
  }

  /// Crée l'organisation d'un compte entreprise (POST /organisations/).
  static Future<Map<String, dynamic>> createOrganisation(String name) async {
    final headers = await authHeaders();
    final response = await http.post(
      Uri.parse('$baseUrl/organisations/'),
      headers: headers,
      body: jsonEncode({'name': name}),
    );
    if (response.statusCode == 201) {
      return jsonDecode(response.body);
    }
    final err = jsonDecode(response.body);
    throw Exception(err['detail'] ?? 'Création impossible');
  }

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

  // ── Factures (P3 — /v1/invoices) ───────────────────────────────────────────

  /// Liste toutes les factures visibles par l'utilisateur connecté (GET /v1/invoices).
  static Future<List<Map<String, dynamic>>> listInvoices() async {
    final headers = await authHeaders();
    final response = await http.get(
      Uri.parse('$baseUrl/v1/invoices'),
      headers: headers,
    );
    if (response.statusCode == 200) {
      return (jsonDecode(response.body) as List).cast<Map<String, dynamic>>();
    }
    final err = _tryDecode(response.body);
    throw Exception(err['detail'] ?? 'Impossible de charger les factures');
  }

  /// Génère la facture d'une mission confirmée (POST /v1/missions/{id}/invoice).
  static Future<Map<String, dynamic>> createInvoiceForMission(String missionId) async {
    final headers = await authHeaders();
    final response = await http.post(
      Uri.parse('$baseUrl/v1/missions/$missionId/invoice'),
      headers: headers,
    );
    if (response.statusCode == 201) return jsonDecode(response.body);
    final err = _tryDecode(response.body);
    throw Exception(err['detail'] ?? 'Génération de facture impossible');
  }

  /// Génère un lien de paiement signé à usage unique (POST /v1/invoices/{id}/pay-link).
  static Future<Map<String, dynamic>> generatePayLink(String invoiceId) async {
    final headers = await authHeaders();
    final response = await http.post(
      Uri.parse('$baseUrl/v1/invoices/$invoiceId/pay-link'),
      headers: headers,
    );
    if (response.statusCode == 200) return jsonDecode(response.body);
    final err = _tryDecode(response.body);
    throw Exception(err['detail'] ?? 'Impossible de générer le lien de paiement');
  }

  /// Vérifie l'intégrité cryptographique d'une facture (GET /v1/invoices/{id}/verify).
  static Future<Map<String, dynamic>> verifyInvoice(String invoiceId) async {
    final headers = await authHeaders();
    final response = await http.get(
      Uri.parse('$baseUrl/v1/invoices/$invoiceId/verify'),
      headers: headers,
    );
    if (response.statusCode == 200) return jsonDecode(response.body);
    final err = _tryDecode(response.body);
    throw Exception(err['detail'] ?? 'Vérification impossible');
  }

  /// Historique des missions payées du freelance (GET /v1/me/history).
  static Future<List<Map<String, dynamic>>> getMyHistory() async {
    final headers = await authHeaders();
    final response = await http.get(
      Uri.parse('$baseUrl/v1/me/history'),
      headers: headers,
    );
    if (response.statusCode == 200) {
      return (jsonDecode(response.body) as List).cast<Map<String, dynamic>>();
    }
    final err = _tryDecode(response.body);
    throw Exception(err['detail'] ?? 'Impossible de charger l\'historique');
  }

  static Map<String, dynamic> _tryDecode(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return {};
  }
}

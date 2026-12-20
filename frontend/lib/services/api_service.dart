import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

const String baseUrl = 'http://localhost:8000';

class ApiService {
  static const String baseUrl = 'http://localhost:8000';
  static final ApiService instance = ApiService._();
  ApiService._();

  // ── Token storage ──────────────────────────────────────────────────────────

  static Future<void> saveTokens(String access, String refresh) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('access_token', access);
    await prefs.setString('refresh_token', refresh);
  }

  static Future<String?> getAccessToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('access_token');
  }

  static Future<void> clearTokens() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('access_token');
    await prefs.remove('refresh_token');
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
    final prefs = await SharedPreferences.getInstance();
    final refresh = prefs.getString('refresh_token') ?? '';
    final headers = await authHeaders();
    await http.post(
      Uri.parse('$baseUrl/auth/logout'),
      headers: headers,
      body: jsonEncode({'refresh_token': refresh}),
    );
    await clearTokens();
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
}

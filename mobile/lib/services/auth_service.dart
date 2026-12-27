import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

/// Adresse de l'API, choisie à la compilation (même variable que frontend/) :
///   flutter run --dart-define=API_BASE_URL=https://...
/// Par défaut : 10.0.2.2, le PC vu depuis l'émulateur Android.
/// Toujours https:// hors développement local (R18, OWASP M9).
const String apiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://10.0.2.2:8000',
);

/// Erreur d'authentification dont le message peut être affiché tel quel.
class AuthException implements Exception {
  final String message;
  const AuthException(this.message);

  @override
  String toString() => message;
}

/// Connexion, déconnexion et stockage chiffré des jetons (Android Keystore).
class AuthService {
  static const _storage = FlutterSecureStorage();
  static const _accessKey = 'access_token';
  static const _refreshKey = 'refresh_token';
  static const _timeout = Duration(seconds: 10);

  final http.Client _client;
  AuthService({http.Client? client}) : _client = client ?? http.Client();

  static Future<String?> getAccessToken() => _storage.read(key: _accessKey);

  static Future<void> _clearTokens() async {
    await _storage.delete(key: _accessKey);
    await _storage.delete(key: _refreshKey);
  }

  /// Connecte l'utilisateur et enregistre ses jetons.
  ///
  /// Si le compte utilise la MFA, rien n'est enregistré : renvoie le jeton
  /// temporaire à passer à [validateMfa] avec le code.
  Future<String?> login(String email, String password) async {
    // Formulaire OAuth2 : le champ s'appelle « username », mais c'est l'e-mail.
    final data = await _authenticate('/auth/login',
        {'username': email, 'password': password}, 'Identifiants invalides');
    if (data['mfa_required'] == true) return data['access_token'] as String;
    await saveTokens(data);
    return null;
  }

  /// Deuxième étape de la connexion : code à 6 chiffres.
  Future<void> validateMfa(String tempToken, String code) async =>
      saveTokens(await _authenticate(
          '/auth/mfa/validate',
          jsonEncode({'temp_token': tempToken, 'code': code}),
          'Code invalide ou expiré',
          headers: {'Content-Type': 'application/json'}));

  Future<Map<String, dynamic>> _authenticate(
      String path, Object body, String refused,
      {Map<String, String>? headers}) async {
    final http.Response res;
    try {
      res = await _client
          .post(Uri.parse('$apiBaseUrl$path'), headers: headers, body: body)
          .timeout(_timeout);
    } catch (_) {
      throw const AuthException('Serveur injoignable. Vérifiez la connexion.');
    }
    if (res.statusCode == 401) throw AuthException(refused);
    if (res.statusCode != 200) {
      throw AuthException('Connexion impossible (erreur ${res.statusCode}).');
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  static Future<void> saveTokens(Map<String, dynamic> data) async {
    await _storage.write(key: _accessKey, value: data['access_token'] as String);
    await _storage.write(
        key: _refreshKey, value: data['refresh_token'] as String);
  }

  /// Reprend la session gardée sur l'appareil au démarrage de l'app.
  ///
  /// Le jeton de rafraîchissement est échangé contre de nouveaux jetons.
  /// Renvoie false s'il faut se reconnecter. Serveur injoignable : la session
  /// est gardée, l'accueil affichera l'erreur avec un bouton « Réessayer ».
  Future<bool> restoreSession() async {
    try {
      final refresh = await _storage.read(key: _refreshKey);
      if (refresh == null) return false;
      final http.Response res;
      try {
        res = await _client
            .post(
              Uri.parse('$apiBaseUrl/auth/refresh'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({'refresh_token': refresh}),
            )
            .timeout(_timeout);
      } catch (_) {
        return true;
      }
      if (res.statusCode == 200) {
        await saveTokens(jsonDecode(res.body) as Map<String, dynamic>);
        return true;
      }
      if (res.statusCode >= 500) return true;
      await _clearTokens(); // jeton expiré, révoqué ou refusé
      return false;
    } catch (_) {
      return false; // stockage illisible : retour à la connexion
    }
  }

  /// Révoque la session côté serveur, puis efface toujours les jetons locaux.
  Future<void> logout() async {
    try {
      final refresh = await _storage.read(key: _refreshKey);
      if (refresh != null) {
        await _client
            .post(
              Uri.parse('$apiBaseUrl/auth/logout'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({'refresh_token': refresh}),
            )
            .timeout(_timeout);
      }
    } catch (_) {
      // Serveur injoignable : on déconnecte quand même l'appareil.
    } finally {
      await _clearTokens();
    }
  }
}

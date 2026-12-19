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
  Future<void> login(String email, String password) async {
    final http.Response res;
    try {
      // Formulaire OAuth2 : le champ s'appelle « username », mais c'est l'e-mail.
      res = await _client.post(
        Uri.parse('$apiBaseUrl/auth/login'),
        body: {'username': email, 'password': password},
      ).timeout(_timeout);
    } catch (_) {
      throw const AuthException('Serveur injoignable. Vérifiez la connexion.');
    }

    if (res.statusCode == 401) {
      throw const AuthException('Identifiants invalides');
    }
    if (res.statusCode != 200) {
      throw AuthException('Connexion impossible (erreur ${res.statusCode}).');
    }

    final data = jsonDecode(res.body) as Map<String, dynamic>;
    // Avec la MFA, access_token n'est qu'un jeton temporaire : ne pas le garder.
    if (data['mfa_required'] == true) {
      throw const AuthException(
        'Ce compte utilise la double authentification, '
        'pas encore disponible sur mobile.',
      );
    }
    await _storage.write(key: _accessKey, value: data['access_token'] as String);
    await _storage.write(key: _refreshKey, value: data['refresh_token'] as String);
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

import 'dart:convert';
import 'package:http/http.dart' as http;
import 'api_service.dart';

/// Appels de l'interface admin (P4, EF-32) : routes /admin/*.
/// Toutes exigent le rôle admin ; le serveur répond 403 sinon.
class AdminApi {
  static Future<dynamic> _get(String path, [Map<String, String>? query]) async {
    final uri = Uri.parse('$baseUrl$path').replace(queryParameters: query);
    final response = await http.get(uri, headers: await ApiService.authHeaders());
    if (response.statusCode == 200) return jsonDecode(response.body);
    throw Exception(_detail(response, 'Chargement impossible'));
  }

  static String _detail(http.Response response, String fallback) {
    try {
      final body = jsonDecode(response.body);
      if (body is Map && body['detail'] is String) return body['detail'];
    } catch (_) {}
    if (response.statusCode == 403) return 'Accès réservé aux administrateurs.';
    return fallback;
  }

  static Future<Map<String, dynamic>> overview() async =>
      (await _get('/admin/overview')) as Map<String, dynamic>;

  static Future<List<Map<String, dynamic>>> users({String? q}) async =>
      ((await _get('/admin/users', {
        if (q != null && q.isNotEmpty) 'q': q,
        'limit': '100',
      })) as List)
          .cast<Map<String, dynamic>>();

  static Future<List<Map<String, dynamic>>> payments() async =>
      ((await _get('/admin/payments', {'limit': '100'})) as List)
          .cast<Map<String, dynamic>>();

  static Future<List<Map<String, dynamic>>> fraudAlerts() async =>
      ((await _get('/admin/fraud-alerts', {'limit': '100'})) as List)
          .cast<Map<String, dynamic>>();

  static Future<Map<String, dynamic>> auditLog() async =>
      (await _get('/admin/audit-log', {'limit': '100'})) as Map<String, dynamic>;

  /// Suspend (active=false) ou réactive un compte ; le motif va au journal d'audit.
  static Future<Map<String, dynamic>> setUserStatus(
      String userId, bool active, String reason) async {
    final response = await http.patch(
      Uri.parse('$baseUrl/admin/users/$userId/status'),
      headers: await ApiService.authHeaders(),
      body: jsonEncode({'active': active, 'reason': reason}),
    );
    if (response.statusCode == 200) return jsonDecode(response.body);
    throw Exception(_detail(response, 'Modification impossible'));
  }
}

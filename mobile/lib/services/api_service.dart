import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../models/invoice_entry.dart';
import 'auth_service.dart';

/// Refus de l'API ; le message peut être affiché tel quel.
class ApiException implements Exception {
  final String message;
  final int? status;
  const ApiException(this.message, [this.status]);

  @override
  String toString() => message;
}

class ApiService {
  static final _sharedClient = http.Client();
  static const _timeout = Duration(seconds: 10);

  final http.Client? client;
  const ApiService({this.client});

  /// Appelle l'API et renvoie le JSON décodé (null si la réponse est vide).
  Future<dynamic> request(
    String method,
    String path, {
    Map<String, dynamic>? body,
    bool auth = true,
    bool codeCheck = false,
  }) async =>
      _json(await _send(method, path,
          body: body, auth: auth, codeCheck: codeCheck));

  /// Envoie la requête ; toute réponse d'erreur devient une [ApiException].
  ///
  /// [auth] : joint le jeton de session, lu dans le stockage chiffré.
  /// [codeCheck] : la route répond aussi 401 pour un mauvais code MFA ; on
  /// affiche alors le message du backend au lieu de « Session expirée ».
  Future<http.Response> _send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    bool auth = true,
    bool codeCheck = false,
  }) async {
    final req = http.Request(method, Uri.parse('$apiBaseUrl$path'));
    if (auth) {
      final token = await AuthService.getAccessToken();
      if (token != null) req.headers['Authorization'] = 'Bearer $token';
    }
    if (body != null) {
      req.headers['Content-Type'] = 'application/json';
      req.body = jsonEncode(body);
    }

    final http.Response res;
    try {
      res = await (client ?? _sharedClient)
          .send(req)
          .then(http.Response.fromStream)
          .timeout(_timeout);
    } catch (_) {
      throw const ApiException('Serveur injoignable. Vérifiez la connexion.');
    }

    if (res.statusCode < 400) return res;
    if (res.statusCode == 401 && auth && !codeCheck) {
      throw const ApiException('Session expirée, reconnectez-vous.');
    }
    throw ApiException(
        _detail(_json(res)) ?? 'Erreur du serveur (${res.statusCode}).',
        res.statusCode);
  }

  /// null si la réponse est vide ou n'est pas du JSON (proxy, page d'erreur).
  static dynamic _json(http.Response res) {
    try {
      return res.bodyBytes.isEmpty
          ? null
          : jsonDecode(utf8.decode(res.bodyBytes));
    } on FormatException {
      return null;
    }
  }

  /// « detail » est un texte, ou une liste d'erreurs de validation (422).
  static String? _detail(dynamic data) {
    final detail = data is Map ? data['detail'] : null;
    if (detail is String) return detail;
    if (detail is List) {
      return detail.map((e) => e is Map ? e['msg'] : e).join(', ');
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> _list(String path) async =>
      (await request('GET', path) as List<dynamic>)
          .cast<Map<String, dynamic>>();

  // ── Compte ────────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> getMe() async =>
      await request('GET', '/auth/me') as Map<String, dynamic>;

  Future<void> register(String email, String password, String role) =>
      request('POST', '/auth/register',
          auth: false,
          body: {'email': email, 'password': password, 'role': role});

  Future<void> verifyEmail(String token) =>
      request('GET', '/auth/verify-email?token=$token', auth: false);

  Future<void> forgotPassword(String email) =>
      request('POST', '/auth/forgot-password',
          auth: false, body: {'email': email});

  Future<void> resetPassword(String token, String password) =>
      request('POST', '/auth/reset-password',
          auth: false, body: {'token': token, 'new_password': password});

  /// Modifie le profil public ; une valeur null efface le champ.
  Future<Map<String, dynamic>> updateProfile(
          Map<String, String?> profile) async =>
      await request('PATCH', '/auth/me', body: profile)
          as Map<String, dynamic>;

  /// Le serveur révoque toutes les sessions et renvoie de nouveaux jetons,
  /// enregistrés ici pour que l'appareil reste connecté.
  /// 401 = mot de passe actuel incorrect, pas une session expirée.
  Future<void> changePassword(String current, String newPassword) async =>
      AuthService.saveTokens(await request('POST', '/auth/change-password',
          body: {'current_password': current, 'new_password': newPassword},
          codeCheck: true) as Map<String, dynamic>);

  Future<void> resendVerification() =>
      request('POST', '/auth/resend-verification');

  /// Crée une nouvelle clé MFA ; elle n'est active qu'après [confirmMfa].
  Future<String> setupMfa() async =>
      (await request('POST', '/auth/mfa/setup'))['secret'] as String;

  Future<void> confirmMfa(String code) =>
      request('POST', '/auth/mfa/confirm', body: {'code': code}, codeCheck: true);

  Future<void> disableMfa(String code) => request('DELETE', '/auth/mfa/disable',
      body: {'code': code}, codeCheck: true);

  // ── Offres et candidatures ────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> getOffers() => _list('/offers');

  /// Toutes les offres de l'organisation, brouillons compris.
  Future<List<Map<String, dynamic>>> getOrganisationOffers(String orgId) =>
      _list('/organisations/$orgId/offers');

  /// Crée un brouillon et renvoie son identifiant.
  Future<String> createOffer(Map<String, dynamic> offer) async =>
      (await request('POST', '/offers', body: offer))['id'] as String;

  Future<void> publishOffer(String id) => request('POST', '/offers/$id/publish');

  Future<List<Map<String, dynamic>>> getOfferApplications(String offerId) =>
      _list('/offers/$offerId/applications');

  /// Retenir une candidature crée la mission et refuse les autres.
  Future<void> decideApplication(String id, {required bool accept}) =>
      request('POST', '/applications/$id/${accept ? 'accept' : 'reject'}');

  /// [amount] reste une chaîne (« 1800.50 ») pour ne pas perdre de précision.
  Future<void> apply(
          String offerId, String message, String amount, int days) =>
      request('POST', '/offers/$offerId/applications', body: {
        'message': message,
        'proposed_amount': amount,
        'delivery_days': days,
      });

  /// Candidatures du freelance connecté, les plus récentes d'abord, avec le
  /// titre de l'offre (« offer_title »).
  Future<List<Map<String, dynamic>>> getMyApplications() async {
    final apps = await _list('/applications/me')
      ..sort((a, b) =>
          (b['created_at'] as String).compareTo(a['created_at'] as String));
    return Future.wait(apps.map(
        (a) async => {...a, 'offer_title': await _offerTitle(a['offer_id'])}));
  }

  Future<String> _offerTitle(String id) async {
    try {
      return (await request('GET', '/offers/$id'))['title'] as String;
    } on ApiException catch (e) {
      // Une offre attribuée ou annulée n'est plus publique.
      if (e.status == 404) return 'Offre clôturée';
      rethrow;
    }
  }

  // ── Missions ──────────────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> getMissions() => _list('/missions');

  /// [action] : deliver, confirm ou approve-payment.
  Future<void> missionAction(String id, String action) =>
      request('POST', '/missions/$id/$action');

  /// Avis de l'entreprise sur une mission payée, une seule fois.
  Future<void> reviewMission(String id, int rating, String comment) =>
      request('POST', '/missions/$id/review', body: {
        'rating': rating,
        if (comment.isNotEmpty) 'comment': comment,
      });

  // ── Organisations ─────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> createOrganisation(String name) async =>
      await request('POST', '/organisations/', body: {'name': name})
          as Map<String, dynamic>;

  /// Organisations dont l'utilisateur connecté est membre.
  Future<List<Map<String, dynamic>>> getMyOrganisations() =>
      _list('/organisations/mine');

  Future<Map<String, dynamic>> getOrganisation(String id) async =>
      await request('GET', '/organisations/$id') as Map<String, dynamic>;

  Future<List<Map<String, dynamic>>> getMembers(String orgId) =>
      _list('/organisations/$orgId/members');

  /// [role] : manager ou finance.
  Future<void> inviteMember(String orgId, String email, String role) =>
      request('POST', '/organisations/$orgId/members',
          body: {'email': email, 'org_role': role});

  Future<void> removeMember(String orgId, String memberId) =>
      request('DELETE', '/organisations/$orgId/members/$memberId');

  // ── Factures ──────────────────────────────────────────────────────────────

  /// Toutes les factures du freelance connecté, payées ou en attente
  Future<List<InvoiceEntry>> getInvoices() => _entries('/v1/me/invoices');

  /// Historique des missions payées du freelance connecté
  Future<List<InvoiceEntry>> getHistory() => _entries('/v1/me/history');

  Future<List<InvoiceEntry>> _entries(String path) async => (await _list(path))
      .where((e) => e['invoice'] != null)
      .map(InvoiceEntry.fromJson)
      .toList();

  Future<Uint8List> getInvoicePdf(String id) async =>
      (await _send('GET', '/v1/invoices/$id/pdf')).bodyBytes;

  /// Compare l'empreinte SHA-256 du PDF recalculée par le serveur à celles
  /// enregistrée et ancrée à la création (« valid », « recomputed_hash »…).
  Future<Map<String, dynamic>> verifyInvoice(String id) async =>
      await request('GET', '/v1/invoices/$id/verify') as Map<String, dynamic>;

  /// Génère le lien de paiement signé
  Future<Map<String, dynamic>> getPayLink(String invoiceId) async =>
      await request('POST', '/v1/invoices/$invoiceId/pay-link')
          as Map<String, dynamic>;

  /// Consomme le lien de paiement à usage unique : POST (jamais GET, pour
  /// qu'un aperçu de lien ou un robot ne le consomme pas à la place du payeur).
  /// Route publique : le token signé du lien suffit.
  Future<Map<String, dynamic>> consumePayLink(String payToken) async =>
      await request('POST', '/v1/pay/$payToken', auth: false)
          as Map<String, dynamic>;
}

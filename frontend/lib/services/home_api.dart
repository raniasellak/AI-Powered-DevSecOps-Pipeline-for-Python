import 'dart:convert';

import 'package:http/http.dart' as http;

import 'api_service.dart';
import 'missions_api.dart';

typedef Json = Map<String, dynamic>;

/// Données du compte connecté affichées sur la page d'accueil.
///
/// Tout vient de l'API avec le jeton de l'utilisateur : c'est elle qui limite
/// chaque liste au compte (aucun identifiant n'est envoyé par l'écran).
/// Une liste vaut null quand son chargement a échoué.
class HomeData {
  final Json me;

  /// Organisations dont le compte est membre.
  final List<Json>? organisations;

  /// Offres ouvertes, conseillées au freelance (voir [rankOffers]).
  final List<Json>? openOffers;

  /// Vrai si au moins une offre correspond aux compétences du profil.
  final bool offersMatchSkills;

  /// Offres des organisations du compte. Les premières portent
  /// `applications_count` si le rôle permet de lire les candidatures.
  final List<Json>? companyOffers;

  /// Candidatures envoyées, avec `offer_title`.
  final List<Json>? applications;
  final List<Json>? missions;

  /// Factures visibles, avec `issued` : vrai si le compte les a émises.
  final List<Json>? invoices;

  const HomeData({
    required this.me,
    this.organisations = const [],
    this.openOffers = const [],
    this.offersMatchSkills = false,
    this.companyOffers = const [],
    this.applications = const [],
    this.missions = const [],
    this.invoices = const [],
  });

  String get role => me['role'] as String? ?? '';
  bool get isFreelance => role == 'freelance';
  bool get isCompany => role == 'entreprise';
  bool get isAdmin => role == 'admin';

  /// Le compte publie des offres, ou suit celles d'une organisation.
  bool get hasCompanySide => isCompany || (organisations?.isNotEmpty ?? false);

  /// Nom du profil, sinon début de l'email.
  String get fullName {
    final name = (me['display_name'] as String? ?? '').trim();
    return name.isNotEmpty ? name : (me['email'] as String? ?? '').split('@').first;
  }

  String get firstName => fullName.split(RegExp(r'\s+')).first;
}

class HomeApi {
  /// Nombre de cartes par bloc.
  static const shown = 3;

  static Future<dynamic> _get(String path) async {
    final r = await http.get(Uri.parse('${ApiService.baseUrl}$path'),
        headers: await ApiService.authHeaders());
    if (r.statusCode == 401) throw NotLoggedInException();
    if (r.statusCode != 200) {
      throw ApiException(r.statusCode, 'Erreur serveur (${r.statusCode}).');
    }
    return jsonDecode(utf8.decode(r.bodyBytes));
  }

  static Future<List<Json>> _list(String path) async =>
      (await _get(path) as List).cast<Json>();

  /// Null si le chargement échoue : les autres blocs restent affichés. La
  /// session, elle, est contrôlée par /auth/me au début de [load].
  static Future<T?> _orNull<T>(Future<T> request) async {
    try {
      return await request;
    } catch (_) {
      return null;
    }
  }

  static Future<HomeData> load() async {
    final me = await _get('/auth/me') as Json;
    final freelance = me['role'] == 'freelance';

    final (offers, applications, missions, invoices, organisations) = await (
      _orNull(freelance ? _list('/offers?limit=100') : Future.value(<Json>[])),
      _orNull(freelance ? _applications() : Future.value(<Json>[])),
      _orNull(_list('/missions?limit=100')),
      _orNull(_invoices()),
      _orNull(_list('/organisations/mine')),
    ).wait;

    // Offre retenue : elle n'est plus publique, mais sa mission a son titre.
    final missionTitles = {
      for (final m in missions ?? <Json>[]) m['offer_id']: m['title']
    };
    for (final a in applications ?? <Json>[]) {
      a['offer_title'] ??= missionTitles[a['offer_id']] ?? 'Offre clôturée';
    }

    final applied = {for (final a in applications ?? <Json>[]) a['offer_id']};
    final ranked = offers == null
        ? null
        : rankOffers(offers.where((o) => !applied.contains(o['id'])).toList(),
            me['skills'] as String?);

    return HomeData(
      me: me,
      organisations: organisations,
      openOffers: ranked?.offers,
      offersMatchSkills: ranked?.matched ?? false,
      companyOffers:
          organisations == null ? null : await _orNull(_companyOffers(organisations)),
      applications: applications,
      missions: missions,
      invoices: invoices,
    );
  }

  /// Offres citant une compétence du profil d'abord ; l'ordre de l'API (plus
  /// récentes d'abord) est gardé pour le reste.
  static ({List<Json> offers, bool matched}) rankOffers(
      List<Json> offers, String? skills) {
    final words = (skills ?? '')
        .toLowerCase()
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        // Mot entier : « java » ne doit pas trouver « javascript »
        .map((s) => RegExp(
            '(?<![\\p{L}\\p{N}])${RegExp.escape(s)}(?![\\p{L}\\p{N}])',
            unicode: true))
        .toList();
    bool matches(Json o) {
      final text =
          '${o['title']} ${o['category'] ?? ''} ${o['description']}'.toLowerCase();
      return words.any((w) => w.hasMatch(text));
    }

    final first = offers.where(matches).toList();
    return (
      offers: [...first, ...offers.where((o) => !first.contains(o))],
      matched: first.isNotEmpty,
    );
  }

  static Future<List<Json>> _applications() async {
    final all = await _list('/applications/me?limit=100');
    // Le titre n'est lu que pour les candidatures affichées. Une offre
    // attribuée ou annulée n'est plus publique (404) : voir [load].
    await Future.wait(all.take(shown).map((a) async {
      final offer = await _orNull(_get('/offers/${a['offer_id']}'));
      a['offer_title'] = (offer as Json?)?['title'];
    }));
    return all;
  }

  static Future<List<Json>> _invoices() async {
    final (all, mine) =
        await (_list('/v1/invoices?limit=100'), _list('/v1/me/invoices')).wait;
    final issued = {for (final e in mine) (e['invoice'] as Json)['id']};
    return [
      for (final i in all) {...i, 'issued': issued.contains(i['id'])}
    ];
  }

  static Future<List<Json>> _companyOffers(List<Json> organisations) async {
    final lists = await Future.wait(organisations
        .map((o) => _list('/organisations/${o['id']}/offers?limit=100')));
    final all = lists.expand((l) => l).toList()
      ..sort((a, b) =>
          (b['created_at'] as String).compareTo(a['created_at'] as String));
    // Le rôle finance ne lit pas les candidatures (403) : pas de nombre.
    await Future.wait(all.take(shown).map((o) async {
      o['applications_count'] =
          (await _orNull(_list('/offers/${o['id']}/applications?limit=100')))
              ?.length;
    }));
    return all;
  }
}

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Dernière organisation ouverte par chaque utilisateur, rouverte d'office
/// quand il en a plusieurs.
class OrganisationStore {
  static const _storage = FlutterSecureStorage();

  static String _key(String userId) => 'organisation_$userId';

  static Future<String?> last(String userId) =>
      _storage.read(key: _key(userId));

  static Future<void> save(String userId, String organisationId) =>
      _storage.write(key: _key(userId), value: organisationId);
}

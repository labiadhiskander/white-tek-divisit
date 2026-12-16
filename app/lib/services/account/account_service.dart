import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../data/db.dart';
import '../../data/repository.dart';
import '../security/security_service.dart';
import '../sync/sync_client.dart';
import '../sync/sync_crypto.dart';

/// Compte en ligne (serveur DiVisit, par ex. https://whitetek.fr/divisit) :
/// connexion par identifiant + mot de passe, administration des comptes,
/// synchronisation automatique.
class AccountService {
  final EntityRepository repo;
  final SyncClient client;
  final SecurityService security;
  final KeyStore keys;
  AccountService({required this.repo, required this.client, required this.security, required this.keys});

  final ValueNotifier<Map<String, dynamic>?> user = ValueNotifier(null);
  final ValueNotifier<String> status = ValueNotifier('');
  Timer? _auto;
  bool _syncing = false;

  Future<String?> get url => repo.setting('account.url');
  Future<String?> get username => repo.setting('account.username');

  Future<SyncPeerRow?> peer() async {
    final id = await repo.setting('account.peer');
    if (id == null) return null;
    return (repo.db.select(repo.db.syncPeers)..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  static String normalizeUrl(String url) {
    var u = url.trim();
    if (!u.contains('://')) u = 'https://$u';
    while (u.endsWith('/')) {
      u = u.substring(0, u.length - 1);
    }
    return u;
  }

  /// Connexion en ligne. Sur le web, déverrouille d'abord le coffre local avec le mot de passe.
  /// [session] : ouvre la session de l'application avec ce compte (navigateur). Sur PC/iPad,
  /// la session locale (PIN) est conservée et le compte sert à la synchronisation.
  Future<void> signIn(String serverUrl, String login, String password, {bool session = kIsWeb}) async {
    final base = normalizeUrl(serverUrl);
    final host = Uri.parse(base).host;
    final kind = isPrivateHost(host) ? 'lan' : 'remote';
    client.allowRemote = client.allowRemote || kind == 'remote' && kIsWeb;
    if (keys is WebKeyStoreLike) await (keys as WebKeyStoreLike).unlock(login, password);
    final (p, u) = await client.login(base, login, password, kind: kind);
    await repo.setSetting('account.url', base);
    await repo.setSetting('account.peer', p.id);
    await repo.setSetting('account.username', u['username'] as String);
    user.value = u;
    if (session) {
      final local = await security.upsertAccountUser(u['username'] as String, (u['display_name'] ?? '') as String, (u['role'] ?? 'lecteur') as String, password);
      await security.openAccountSession(local);
    }
  }

  /// Déverrouillage sans réseau (mot de passe vérifié sur l'appareil).
  Future<AuthResult> offlineUnlock(String login, String password) async {
    final id = 'acct:${login.trim().toLowerCase()}';
    final r = await security.loginWithPin(id, password);
    if (r.ok && keys is WebKeyStoreLike) await (keys as WebKeyStoreLike).unlock(login, password);
    return r;
  }

  /// Identification : en ligne si possible, sinon hors ligne avec le dernier mot de passe valide.
  Future<AuthResult> unlock(String password) async {
    final login = await username;
    final base = await url;
    if (login == null || base == null) return const AuthResult(false, 'Aucun compte sur cet appareil.');
    try {
      await signIn(base, login, password, session: true);
      return const AuthResult(true);
    } on SyncException catch (e) {
      return AuthResult(false, e.message);
    } catch (_) {
      final r = await offlineUnlock(login, password);
      return r.ok ? const AuthResult(true, 'hors ligne') : r;
    }
  }

  Future<Map<String, dynamic>> _admin(Map<String, dynamic> body) async {
    final p = await peer();
    if (p == null) throw SyncException('Aucun serveur connecté.');
    return client.callJson(p, '/api/v1/account/admin', body);
  }

  Future<List<Map<String, dynamic>>> users() async => ((await _admin({'op': 'list_users'}))['users'] as List).cast<Map<String, dynamic>>();
  Future<void> createUser(String login, String name, String role, String password) =>
      _admin({'op': 'create_user', 'username': login, 'display_name': name, 'role': role, 'password': password});
  Future<void> updateUser(String id, {String? role, String? name, bool? disabled}) =>
      _admin({'op': 'update_user', 'user_id': id, 'role': ?role, 'display_name': ?name, 'disabled': ?disabled});
  Future<void> resetPassword(String id, String password) => _admin({'op': 'reset_password', 'user_id': id, 'password': password});
  Future<List<Map<String, dynamic>>> devices() async => ((await _admin({'op': 'list_devices'}))['devices'] as List).cast<Map<String, dynamic>>();
  Future<void> revokeDevice(String deviceId) => _admin({'op': 'revoke_device', 'device_id': deviceId});
  Future<List<Map<String, dynamic>>> audit() async => ((await _admin({'op': 'audit'}))['audit'] as List).cast<Map<String, dynamic>>();

  Future<void> changePassword(String oldPw, String newPw) async {
    final p = await peer();
    if (p == null) throw SyncException('Aucun serveur connecté.');
    await client.callJson(p, '/api/v1/account/password', {'old_password': oldPw, 'new_password': newPw});
    final login = await username;
    if (login != null) {
      final u = user.value;
      if (keys is WebKeyStoreLike) {
        final ks = await keys.read('peer:${p.id}');
        await (keys as WebKeyStoreLike).unlock(login, newPw);
        if (ks != null) await keys.write('peer:${p.id}', ks);
      }
      if (kIsWeb) await security.upsertAccountUser(login, (u?['display_name'] ?? login) as String, (u?['role'] ?? 'lecteur') as String, newPw);
    }
  }

  /// Synchronisation automatique (toutes les [every], et tout de suite).
  void startAutoSync({Duration every = const Duration(seconds: 45)}) {
    _auto?.cancel();
    _auto = Timer.periodic(every, (_) => syncNow());
    syncNow();
  }

  void stopAutoSync() => _auto?.cancel();

  Future<SyncSummary?> syncNow() async {
    if (_syncing || security.locked.value) return null;
    final p = await peer();
    if (p == null) return null;
    _syncing = true;
    try {
      final s = await client.sync(p);
      status.value = 'ok ${DateTime.now().toIso8601String()} $s';
      return s;
    } catch (e) {
      status.value = 'erreur $e';
      return null;
    } finally {
      _syncing = false;
    }
  }

  /// Déconnexion ; [forget] retire le compte de cet appareil (les données locales restent jusqu'à effacement).
  Future<void> signOut({bool forget = false}) async {
    stopAutoSync();
    if (keys is WebKeyStoreLike) (keys as WebKeyStoreLike).lock();
    if (forget) {
      final p = await peer();
      if (p != null) await keys.delete('peer:${p.id}');
      await repo.db.customStatement("DELETE FROM settings WHERE key IN ('account.url','account.peer','account.username')");
    }
    user.value = null;
    await security.logout();
  }
}

/// Coffre déverrouillable par mot de passe (navigateur).
abstract class WebKeyStoreLike implements KeyStore {
  Future<void> unlock(String username, String password);
  void lock();
}

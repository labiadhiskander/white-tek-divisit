import 'dart:async';
import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';

import '../../data/db.dart';
import '../../data/repository.dart';
import '../sync/sync_crypto.dart';

enum Perm { view, edit, delete, manageLibrary, writeReport, verifyReport, approveReport, issueReport, sync, backup, admin, useAi }

/// Matrice des droits par rôle.
const rolePerms = <String, Set<Perm>>{
  'admin': {...Perm.values},
  'ingenieur': {Perm.view, Perm.edit, Perm.delete, Perm.manageLibrary, Perm.writeReport, Perm.issueReport, Perm.sync, Perm.backup, Perm.useAi},
  'technicien': {Perm.view, Perm.edit, Perm.sync, Perm.useAi},
  'verificateur': {Perm.view, Perm.verifyReport, Perm.sync},
  'approbateur': {Perm.view, Perm.approveReport, Perm.issueReport, Perm.sync},
  'lecteur': {Perm.view},
};

class AuthResult {
  final bool ok;
  final String message;
  const AuthResult(this.ok, [this.message = '']);
}

/// Utilisateurs locaux, PIN (PBKDF2-HMAC-SHA256), verrouillage, droits.
class SecurityService {
  final EntityRepository repo;
  SecurityService(this.repo);

  AppDatabase get db => repo.db;
  final ValueNotifier<UserRow?> current = ValueNotifier(null);
  final ValueNotifier<bool> locked = ValueNotifier(true);
  Timer? _idle;
  Duration autoLock = const Duration(minutes: 5);

  static const _iterations = 120000;

  bool can(Perm p) {
    final u = current.value;
    if (u == null) return false;
    return rolePerms[u.role]?.contains(p) ?? false;
  }

  Future<List<UserRow>> users() => (db.select(db.users)..where((t) => t.active.equals(true))).get();

  Future<bool> hasUsers() async => (await users()).isNotEmpty;

  Future<String> _hash(String pin, List<int> salt) async {
    final k = await Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: _iterations, bits: 256)
        .deriveKey(secretKey: SecretKey(utf8.encode(pin)), nonce: salt);
    return base64Encode(await k.extractBytes());
  }

  static String? validatePin(String pin) {
    if (!RegExp(r'^[0-9]{6,8}$').hasMatch(pin)) return 'Le code PIN doit comporter 6 à 8 chiffres.';
    if (RegExp(r'^(\d)\1+$').hasMatch(pin) || '0123456789'.contains(pin) || '9876543210'.contains(pin)) {
      return 'Code PIN trop simple.';
    }
    return null;
  }

  Future<UserRow> createUser(String name, String role, String pin) async {
    final err = validatePin(pin);
    if (err != null) throw ArgumentError(err);
    final salt = SyncCrypto.randomBytes(16);
    final id = newId();
    await db.into(db.users).insert(UsersCompanion.insert(
          id: id,
          name: name,
          initials: Value(name.split(' ').where((p) => p.isNotEmpty).map((p) => p[0].toUpperCase()).take(3).join()),
          role: role,
          pinHash: await _hash(pin, salt),
          pinSalt: base64Encode(salt),
          createdAt: nowMs(),
        ));
    await repo.log('user_create', 'user', id, '$name ($role)');
    return (await (db.select(db.users)..where((t) => t.id.equals(id))).getSingle());
  }

  /// Utilisateur local lié à un compte du serveur (version web, connexion par mot de passe).
  /// Le mot de passe n'est conservé que sous forme de hachage PBKDF2, pour le déverrouillage hors ligne.
  Future<UserRow> upsertAccountUser(String username, String displayName, String role, String password) async {
    final id = 'acct:${username.trim().toLowerCase()}';
    final salt = SyncCrypto.randomBytes(16);
    final hash = await _hash(password, salt);
    final r = rolePerms.containsKey(role) ? role : 'lecteur';
    await db.into(db.users).insertOnConflictUpdate(UsersCompanion.insert(
          id: id,
          name: displayName.isEmpty ? username : displayName,
          initials: Value(displayName.split(' ').where((p) => p.isNotEmpty).map((p) => p[0].toUpperCase()).take(3).join()),
          role: r,
          pinHash: hash,
          pinSalt: base64Encode(salt),
          createdAt: nowMs(),
        ));
    return (await (db.select(db.users)..where((t) => t.id.equals(id))).getSingle());
  }

  /// Ouvre la session d'un utilisateur déjà authentifié par le serveur.
  Future<void> openAccountSession(UserRow u) => _open(u, 'account');

  Future<void> updateRole(String userId, String role) async {
    await (db.update(db.users)..where((t) => t.id.equals(userId))).write(UsersCompanion(role: Value(role)));
    await repo.log('user_role', 'user', userId, role);
  }

  Future<void> deactivate(String userId) async {
    await (db.update(db.users)..where((t) => t.id.equals(userId))).write(const UsersCompanion(active: Value(false)));
    await repo.log('user_disable', 'user', userId, '');
  }

  Future<void> changePin(String userId, String pin) async {
    final err = validatePin(pin);
    if (err != null) throw ArgumentError(err);
    final salt = SyncCrypto.randomBytes(16);
    await (db.update(db.users)..where((t) => t.id.equals(userId)))
        .write(UsersCompanion(pinHash: Value(await _hash(pin, salt)), pinSalt: Value(base64Encode(salt)), failedAttempts: const Value(0)));
    await repo.log('user_pin', 'user', userId, '');
  }

  Future<void> setBiometric(String userId, bool on) =>
      (db.update(db.users)..where((t) => t.id.equals(userId))).write(UsersCompanion(biometric: Value(on)));

  Future<AuthResult> loginWithPin(String userId, String pin) async {
    final u = await (db.select(db.users)..where((t) => t.id.equals(userId))).getSingleOrNull();
    if (u == null || !u.active) return const AuthResult(false, 'Utilisateur inconnu');
    final lockUntil = int.tryParse(await repo.setting('lock_until.$userId') ?? '') ?? 0;
    if (nowMs() < lockUntil) {
      return AuthResult(false, 'Trop d\'essais. Réessayez dans ${((lockUntil - nowMs()) / 1000).ceil()} s.');
    }
    final h = await _hash(pin, base64Decode(u.pinSalt));
    if (!SyncCrypto.constantTimeEquals(utf8.encode(h), utf8.encode(u.pinHash))) {
      final n = u.failedAttempts + 1;
      await (db.update(db.users)..where((t) => t.id.equals(userId))).write(UsersCompanion(failedAttempts: Value(n)));
      if (n >= 5) await repo.setSetting('lock_until.$userId', '${nowMs() + 30000 * (n - 4)}');
      await repo.log('login_failed', 'user', userId, 'essai $n');
      return AuthResult(false, u.id.startsWith('acct:') ? 'Mot de passe incorrect' : 'Code PIN incorrect');
    }
    await (db.update(db.users)..where((t) => t.id.equals(userId))).write(const UsersCompanion(failedAttempts: Value(0)));
    await _open(u, 'pin');
    return const AuthResult(true);
  }

  /// Appelé après une authentification biométrique réussie (Face ID / Touch ID / Windows Hello).
  Future<void> loginWithBiometric(UserRow u) => _open(u, 'biometric');

  Future<void> _open(UserRow u, String method) async {
    current.value = u;
    locked.value = false;
    repo.currentUser = () => current.value?.name ?? '';
    await repo.log('login', 'user', u.id, method);
    touch();
  }

  /// À appeler à chaque interaction : relance le délai de verrouillage automatique.
  void touch() {
    _idle?.cancel();
    if (autoLock.inSeconds > 0) _idle = Timer(autoLock, lock);
  }

  void lock() {
    if (locked.value) return;
    locked.value = true;
    _idle?.cancel();
    repo.log('lock', 'user', current.value?.id ?? '', '');
  }

  Future<void> logout() async {
    lock();
    current.value = null;
  }
}

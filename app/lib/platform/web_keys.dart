import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:drift/drift.dart';

import '../data/db.dart';
import '../services/account/account_service.dart';
import '../services/sync/sync_crypto.dart';

/// Coffre de secrets du navigateur : chaque secret (clé de session de synchronisation…)
/// est chiffré AES-256-GCM avec une clé dérivée du mot de passe du compte
/// (PBKDF2-HMAC-SHA256, 310 000 itérations). Tant que l'utilisateur ne s'est pas
/// identifié, aucun secret n'est lisible.
class WebKeyStore implements WebKeyStoreLike {
  final AppDatabase db;
  Uint8List? _key;
  WebKeyStore(this.db);

  bool get unlocked => _key != null;

  Future<void> _init() => db.customStatement('CREATE TABLE IF NOT EXISTS secret_store (k TEXT PRIMARY KEY, v BLOB NOT NULL)');

  /// Déverrouille le coffre avec le mot de passe ; un sel aléatoire est créé à la première utilisation.
  Future<void> unlock(String username, String password) async {
    await _init();
    final saltKey = 'salt:${username.trim().toLowerCase()}';
    var salt = await _raw(saltKey);
    if (salt == null) {
      salt = SyncCrypto.randomBytes(16);
      await _put(saltKey, salt);
    }
    final k = await Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: 310000, bits: 256)
        .deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt);
    _key = Uint8List.fromList(await k.extractBytes());
  }

  void lock() => _key = null;

  Future<Uint8List?> _raw(String k) async {
    final r = await db.customSelect('SELECT v FROM secret_store WHERE k = ?', variables: [Variable.withString(k)]).getSingleOrNull();
    return r?.read<Uint8List>('v');
  }

  Future<void> _put(String k, Uint8List v) => db.customStatement('INSERT OR REPLACE INTO secret_store (k, v) VALUES (?, ?)', [k, v]);

  @override
  Future<Uint8List?> read(String name) async {
    final key = _key;
    if (key == null) return null;
    await _init();
    final v = await _raw('sec:$name');
    if (v == null) return null;
    try {
      return await SyncCrypto.open(key, v, utf8.encode(name));
    } catch (_) {
      return null; // secret chiffré avec un ancien mot de passe
    }
  }

  @override
  Future<void> write(String name, Uint8List value) async {
    final key = _key;
    if (key == null) throw StateError('Coffre verrouillé : identifiez-vous.');
    await _init();
    await _put('sec:$name', await SyncCrypto.seal(key, value, utf8.encode(name)));
  }

  @override
  Future<void> delete(String name) async {
    await _init();
    await db.customStatement('DELETE FROM secret_store WHERE k = ?', ['sec:$name']);
  }
}

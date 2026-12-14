import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as hash;
import 'package:cryptography/cryptography.dart';

/// Primitives du protocole DiVisit v1 :
/// X25519 + HKDF-SHA256 (appairage authentifié par code) puis AES-256-GCM.
class SyncCrypto {
  static final _x = X25519();
  static final _aes = AesGcm.with256bits();
  static final _hmac = Hmac.sha256();
  static final _rnd = Random.secure();

  static const protocolVersion = 1;
  static const maxSkewMs = 5 * 60 * 1000;

  static Uint8List randomBytes(int n) => Uint8List.fromList(List.generate(n, (_) => _rnd.nextInt(256)));

  static String randomCode() => (_rnd.nextInt(900000) + 100000).toString();

  static Future<SimpleKeyPair> newKeyPair() => _x.newKeyPair();

  static Future<Uint8List> publicBytes(SimpleKeyPair kp) async => Uint8List.fromList((await kp.extractPublicKey()).bytes);

  static Future<Uint8List> privateBytes(SimpleKeyPair kp) async => Uint8List.fromList(await kp.extractPrivateKeyBytes());

  static Future<SimpleKeyPair> keyPairFromPrivate(List<int> priv) async => (await _x.newKeyPairFromSeed(priv)) as SimpleKeyPair;

  static Uint8List transcript(List<int> clientPub, List<int> hostPub, String deviceId, String hostId) {
    final b = BytesBuilder()
      ..add(clientPub)
      ..add(hostPub)
      ..add(utf8.encode(deviceId))
      ..add([0])
      ..add(utf8.encode(hostId));
    return Uint8List.fromList(sha256Sync(b.toBytes()));
  }

  static List<int> sha256Sync(List<int> data) => hash.sha256.convert(data).bytes;

  /// Dérive (clé de confirmation, clé de session) depuis le secret ECDH et le code.
  static Future<(Uint8List, Uint8List)> deriveKeys(SimpleKeyPair mine, List<int> theirPub, String code, Uint8List transcript) async {
    final shared = await _x.sharedSecretKey(keyPair: mine, remotePublicKey: SimplePublicKey(theirPub, type: KeyPairType.x25519));
    final hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 64);
    final okm = await hkdf.deriveKey(
      secretKey: shared,
      nonce: utf8.encode('divisit-code:$code'),
      info: [...utf8.encode('divisit-pair-v1'), ...transcript],
    );
    final b = Uint8List.fromList(await okm.extractBytes());
    return (Uint8List.fromList(b.sublist(0, 32)), Uint8List.fromList(b.sublist(32, 64)));
  }

  static Future<Uint8List> proof(Uint8List kc, String who, Uint8List transcript) async {
    final mac = await _hmac.calculateMac([...utf8.encode(who), ...transcript], secretKey: SecretKey(kc));
    return Uint8List.fromList(mac.bytes);
  }

  static bool constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var r = 0;
    for (var i = 0; i < a.length; i++) {
      r |= a[i] ^ b[i];
    }
    return r == 0;
  }

  static List<int> aad(String purpose, String path, String deviceId, int ts) => utf8.encode('$purpose $path $deviceId $ts');

  /// nonce(12) ‖ chiffré ‖ tag(16)
  static Future<Uint8List> seal(Uint8List key, List<int> plain, List<int> aad) async {
    final nonce = randomBytes(12);
    final box = await _aes.encrypt(plain, secretKey: SecretKey(key), nonce: nonce, aad: aad);
    return Uint8List.fromList([...nonce, ...box.cipherText, ...box.mac.bytes]);
  }

  static Future<Uint8List> open(Uint8List key, Uint8List sealed, List<int> aad) async {
    if (sealed.length < 28) throw const FormatException('Message chiffré invalide');
    final nonce = sealed.sublist(0, 12);
    final mac = sealed.sublist(sealed.length - 16);
    final ct = sealed.sublist(12, sealed.length - 16);
    final plain = await _aes.decrypt(SecretBox(ct, nonce: nonce, mac: Mac(mac)), secretKey: SecretKey(key), aad: aad);
    return Uint8List.fromList(plain);
  }
}

/// Stockage des clés (coffre sécurisé du système en production).
abstract class KeyStore {
  Future<Uint8List?> read(String name);
  Future<void> write(String name, Uint8List key);
  Future<void> delete(String name);
}

class MemoryKeyStore implements KeyStore {
  final _m = <String, Uint8List>{};
  @override
  Future<Uint8List?> read(String name) async => _m[name];
  @override
  Future<void> write(String name, Uint8List key) async => _m[name] = key;
  @override
  Future<void> delete(String name) async => _m.remove(name);
}

/// Adresses autorisées en mode LAN (RFC 1918, lien local, boucle locale).
bool isPrivateHost(String host) {
  if (host == 'localhost') return true;
  final parts = host.split('.').map(int.tryParse).toList();
  if (parts.length == 4 && parts.every((e) => e != null)) {
    final a = parts[0]!, b = parts[1]!;
    return a == 10 || a == 127 || (a == 172 && b >= 16 && b <= 31) || (a == 192 && b == 168) || (a == 169 && b == 254);
  }
  if (host.endsWith('.local')) return true;
  final h = host.toLowerCase().replaceAll('[', '').replaceAll(']', '');
  return h == '::1' || h.startsWith('fe80:') || h.startsWith('fd') || h.startsWith('fc');
}

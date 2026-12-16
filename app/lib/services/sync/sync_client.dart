import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:http/http.dart' as http;

import '../../data/db.dart';
import '../../data/entity.dart';
import '../../data/media_store.dart';
import '../../data/repository.dart';
import 'sync_crypto.dart';
import 'sync_host.dart';

class SyncException implements Exception {
  final String message;
  SyncException(this.message);
  @override
  String toString() => message;
}

class SyncProgress {
  final String phase;
  final int done;
  final int total;
  const SyncProgress(this.phase, this.done, this.total);
  double get ratio => total == 0 ? 0 : done / total;
}

class SyncSummary {
  int pushed = 0;
  int pulled = 0;
  int conflicts = 0;
  int filesUp = 0;
  int filesDown = 0;
  final List<String> errors = [];
  @override
  String toString() =>
      'Envoyés : $pushed · Reçus : $pulled · Fichiers ↑$filesUp ↓$filesDown · Conflits : $conflicts${errors.isEmpty ? '' : ' · Erreurs : ${errors.length}'}';
}

/// Client de synchronisation : appairage, envoi, réception, fichiers.
/// Chaque étape est idempotente ; une coupure reprend au dernier lot acquitté.
class SyncClient {
  final EntityRepository repo;
  final MediaStore media;
  final KeyStore keys;
  final String deviceId;
  final String deviceName;
  bool allowRemote;
  http.Client _http;
  Duration timeout;

  SyncClient({
    required this.repo,
    required this.media,
    required this.keys,
    required this.deviceId,
    required this.deviceName,
    this.allowRemote = false,
    http.Client? client,
    this.timeout = const Duration(seconds: 30),
  }) : _http = client ?? http.Client();

  AppDatabase get db => repo.db;

  void _checkUrl(String url, String kind) {
    final u = Uri.parse(url);
    if (kind == 'remote') {
      if (!allowRemote) throw SyncException('La synchronisation distante est désactivée par l\'administrateur.');
      if (u.scheme != 'https' && !isPrivateHost(u.host)) throw SyncException('HTTPS obligatoire pour un serveur distant.');
    } else if (!isPrivateHost(u.host)) {
      throw SyncException('Adresse hors réseau local refusée (${u.host}). Utilisez le mode distant.');
    }
  }

  Future<Map<String, dynamic>> hello(String baseUrl) async {
    final r = await _http.get(Uri.parse('$baseUrl/api/v1/hello')).timeout(timeout);
    if (r.statusCode != 200) throw SyncException('Hôte injoignable (${r.statusCode})');
    final m = jsonDecode(r.body) as Map<String, dynamic>;
    if (m['app'] != 'divisit') throw SyncException('Ce serveur n\'est pas un hôte DiVisit');
    return m;
  }

  /// Appairage par code (et clé publique attendue si lue dans le QR code).
  Future<SyncPeerRow> pair(String baseUrl, String code, {String kind = 'lan', String? expectedHostPubB64}) async {
    _checkUrl(baseUrl, kind);
    final kp = await SyncCrypto.newKeyPair();
    final clientPub = await SyncCrypto.publicBytes(kp);
    final r1 = await _http
        .post(Uri.parse('$baseUrl/api/v1/pair/start'),
            headers: {'content-type': 'application/json'},
            body: jsonEncode({'device_id': deviceId, 'device_name': deviceName, 'client_pub': base64Encode(clientPub)}))
        .timeout(timeout);
    if (r1.statusCode != 200) throw SyncException('Appairage refusé : fenêtre d\'appairage fermée sur l\'hôte');
    final m = jsonDecode(r1.body) as Map<String, dynamic>;
    final hostPub = base64Decode(m['host_pub'] as String);
    if (expectedHostPubB64 != null && base64Encode(hostPub) != expectedHostPubB64) {
      throw SyncException('Clé de l\'hôte différente du QR code : appairage interrompu (risque d\'interception)');
    }
    final hostId = m['host_id'] as String;
    final t = SyncCrypto.transcript(clientPub, hostPub, deviceId, hostId);
    final (kc, ks) = await SyncCrypto.deriveKeys(kp, hostPub, code.trim(), t);
    final expected = await SyncCrypto.proof(kc, 'host', t);
    final hostProof = base64Decode(m['proof'] as String);
    final codeOk = SyncCrypto.constantTimeEquals(expected, hostProof);
    final r2 = await _http
        .post(Uri.parse('$baseUrl/api/v1/pair/finish'),
            headers: {'content-type': 'application/json'},
            body: jsonEncode({'device_id': deviceId, 'proof': base64Encode(codeOk ? await SyncCrypto.proof(kc, 'client', t) : SyncCrypto.randomBytes(32))}))
        .timeout(timeout);
    if (!codeOk || r2.statusCode != 200) throw SyncException('Code d\'appairage incorrect');
    await keys.write('peer:$hostId', ks);
    final peer = SyncPeersCompanion.insert(id: hostId, name: (m['host_name'] ?? hostId).toString(), url: baseUrl, kind: Value(kind));
    await db.into(db.syncPeers).insertOnConflictUpdate(peer);
    await repo.log('pair_peer', 'peer', hostId, baseUrl);
    return (await (db.select(db.syncPeers)..where((t) => t.id.equals(hostId))).getSingle());
  }

  /// Connexion par compte (identifiant + mot de passe) à un serveur DiVisit.
  /// Le mot de passe est chiffré (X25519 + AES-256-GCM) en plus de HTTPS ; il n'est jamais
  /// conservé. Retourne l'hôte enregistré et le compte ({username, display_name, role…}).
  Future<(SyncPeerRow, Map<String, dynamic>)> login(String baseUrl, String username, String password, {String kind = 'remote'}) async {
    _checkUrl(baseUrl, kind);
    final kp = await SyncCrypto.newKeyPair();
    final clientPub = await SyncCrypto.publicBytes(kp);
    final r1 = await _http
        .post(Uri.parse('$baseUrl/api/v1/login/start'),
            headers: {'content-type': 'application/json'},
            body: jsonEncode({'device_id': deviceId, 'device_name': deviceName, 'username': username.trim(), 'client_pub': base64Encode(clientPub)}))
        .timeout(timeout);
    if (r1.statusCode != 200) throw SyncException('Serveur injoignable ou incompatible (${r1.statusCode})');
    final m = jsonDecode(r1.body) as Map<String, dynamic>;
    final hostPub = base64Decode(m['host_pub'] as String);
    final hostId = m['host_id'] as String;
    final t = SyncCrypto.transcript(clientPub, hostPub, deviceId, hostId);
    final (kc, ks) = await SyncCrypto.deriveKeys(kp, hostPub, 'login', t);
    final sealed = await SyncCrypto.seal(kc, utf8.encode(jsonEncode({'password': password})), [...utf8.encode('login '), ...t]);
    final r2 = await _http
        .post(Uri.parse('$baseUrl/api/v1/login/finish'),
            headers: {'content-type': 'application/json'}, body: jsonEncode({'device_id': deviceId, 'sealed': base64Encode(sealed)}))
        .timeout(timeout);
    if (r2.statusCode != 200) {
      var msg = 'Connexion refusée (${r2.statusCode})';
      try {
        final e = jsonDecode(r2.body) as Map<String, dynamic>;
        msg = (e['message'] as String?)?.isNotEmpty == true ? e['message'] as String : msg;
      } catch (_) {}
      throw SyncException(msg);
    }
    final out = jsonDecode(utf8.decode(await SyncCrypto.open(kc, base64Decode((jsonDecode(r2.body) as Map)['sealed'] as String), [...utf8.encode('login-ok '), ...t])))
        as Map<String, dynamic>;
    await keys.write('peer:$hostId', ks);
    final peer = SyncPeersCompanion.insert(id: hostId, name: (m['host_name'] ?? hostId).toString(), url: baseUrl, kind: Value(kind));
    await db.into(db.syncPeers).insertOnConflictUpdate(peer);
    await repo.log('account_login', 'peer', hostId, '${out['user']?['username']} @ $baseUrl');
    return ((await (db.select(db.syncPeers)..where((t) => t.id.equals(hostId))).getSingle()), Map<String, dynamic>.from(out['user'] as Map));
  }

  /// Appel chiffré JSON vers le serveur (gestion des comptes).
  Future<Map<String, dynamic>> callJson(SyncPeerRow peer, String path, Map<String, dynamic> body) => _json(peer, path, body);

  Future<Uint8List> _call(SyncPeerRow peer, String path, List<int> payload, {Map<String, String>? query}) async {
    _checkUrl(peer.url, peer.kind);
    final key = await keys.read('peer:${peer.id}');
    if (key == null) throw SyncException('Appareil non appairé avec ${peer.name}');
    final ts = nowMs();
    final uri = Uri.parse('${peer.url}$path').replace(queryParameters: query);
    final body = await SyncCrypto.seal(key, payload, SyncCrypto.aad('req', uri.path, deviceId, ts));
    final r = await _http
        .post(uri, headers: {'x-dv-device': deviceId, 'x-dv-time': '$ts', 'content-type': 'application/octet-stream'}, body: body)
        .timeout(timeout);
    if (r.statusCode != 200) {
      String err = '${r.statusCode}';
      try {
        err = (jsonDecode(r.body) as Map)['error'].toString();
      } catch (_) {}
      if (err == 'unknown_device') throw SyncException('Cet appareil a été révoqué ou n\'est plus reconnu par ${peer.name}');
      if (err == 'clock_skew') throw SyncException('Horloges des appareils trop éloignées (> 5 min)');
      String? msg;
      try {
        final m = (jsonDecode(r.body) as Map)['message'];
        if (m is String && m.isNotEmpty) msg = m;
      } catch (_) {}
      if (msg != null) throw SyncException(msg);
      if (err == 'admin_only') throw SyncException('Réservé aux administrateurs.');
      throw SyncException('Erreur $err ($path)');
    }
    return SyncCrypto.open(key, r.bodyBytes, SyncCrypto.aad('resp', uri.path, deviceId, ts));
  }

  Future<Map<String, dynamic>> _json(SyncPeerRow peer, String path, Map<String, dynamic> body) async =>
      jsonDecode(utf8.decode(await _call(peer, path, utf8.encode(jsonEncode(body))))) as Map<String, dynamic>;

  Future<SyncSummary> sync(SyncPeerRow peer, {void Function(SyncProgress)? onProgress}) async {
    final s = SyncSummary();
    void p(String phase, int d, int t) => onProgress?.call(SyncProgress(phase, d, t));
    try {
      await _json(peer, '/api/v1/ping', {});

      // 1. Fichiers locaux référencés par les modifications en attente.
      final pending = await repo.pendingChanges(limit: 100000);
      final shas = <String>{for (final e in pending) ...referencedShas(e.data)};
      final present = <String>[];
      for (final h in shas) {
        if (await media.has(h)) present.add(h);
      }
      final missing = present.isEmpty ? <String>[] : ((await _json(peer, '/api/v1/blobs/missing', {'hashes': present}))['missing'] as List).cast<String>();
      for (var i = 0; i < missing.length; i++) {
        p('Envoi des fichiers', i, missing.length);
        final info = await media.info(missing[i]);
        await _call(peer, '/api/v1/blobs/put/${missing[i]}', (await media.bytes(missing[i]))!, query: {'name': info?.fileName ?? 'file.bin'});
        s.filesUp++;
      }

      // 2. Envoi des enregistrements par lots de 100.
      final attempted = <String>{};
      while (true) {
        final batch = (await repo.pendingChanges(limit: 100 + attempted.length)).where((e) => !attempted.contains(e.id)).take(100).toList();
        if (batch.isEmpty) break;
        p('Envoi des données', attempted.length, pending.length);
        attempted.addAll(batch.map((e) => e.id));
        final res = await _json(peer, '/api/v1/sync/push', {
          'changes': [for (final e in batch) {'row': e.toSync(), 'base_version': e.syncedVersion}]
        });
        final byId = {for (final e in batch) e.id: e};
        for (final r in (res['results'] as List).cast<Map<String, dynamic>>()) {
          final e = byId[r['id']];
          if (e == null) continue;
          if (r['accepted_version'] != null) {
            await repo.markSynced(e.id, e.version, r['accepted_version'] as int);
            s.pushed++;
          } else if (r['conflict'] != null) {
            await repo.recordConflict(e, Entity.fromSync(Map<String, dynamic>.from(r['conflict'] as Map)), peer: peer.name);
            s.conflicts++;
          } else {
            s.errors.add('${e.type} ${e.id}: ${r['error']}');
          }
        }
      }

      // 3. Réception.
      var since = peer.lastSeq;
      var received = 0;
      while (true) {
        p('Réception des données', received, received + 200);
        final res = await _json(peer, '/api/v1/sync/pull', {'since': since, 'limit': 200});
        final changes = (res['changes'] as List).cast<Map<String, dynamic>>();
        for (final c in changes) {
          final row = Map<String, dynamic>.from(c)..remove('seq');
          final result = await repo.applyRemote(row, peer: peer.name);
          if (result == ApplyResult.applied) s.pulled++;
          if (result == ApplyResult.conflict) s.conflicts++;
          final data = Map<String, dynamic>.from(row['data'] as Map);
          for (final h in referencedShas(data)) {
            if (!await media.has(h)) {
              try {
                await _download(peer, h, name: h == data['sha'] ? data['fileName'] as String? : null);
                s.filesDown++;
              } catch (e) {
                s.errors.add('Fichier $h : $e');
              }
            }
          }
        }
        received += changes.length;
        since = res['next'] as int;
        await (db.update(db.syncPeers)..where((t) => t.id.equals(peer.id))).write(SyncPeersCompanion(lastSeq: Value(since)));
        if (res['more'] != true) break;
      }

      // 4. Fichiers manquants restants (reprise après interruption).
      for (final e in await repo.list(types: const ['photo', 'document'])) {
        for (final h in referencedShas(e.data)) {
          if (!await media.has(h)) {
            try {
              await _download(peer, h, name: h == e.s('sha') && e.s('fileName').isNotEmpty ? e.s('fileName') : null);
              s.filesDown++;
            } catch (_) {}
          }
        }
      }
      await _finish(peer, s.toString());
      p('Terminé', 1, 1);
      repo.revision.value++;
      return s;
    } catch (e) {
      await _finish(peer, 'Échec : $e');
      rethrow;
    }
  }

  Future<void> _download(SyncPeerRow peer, String sha, {String? name}) async {
    final bytes = await _call(peer, '/api/v1/blobs/get/$sha', const []);
    await media.put(bytes, name ?? _guessName(sha, bytes), expectedSha: sha);
  }

  String _guessName(String sha, Uint8List b) {
    if (b.length > 3 && b[0] == 0xFF && b[1] == 0xD8) return '$sha.jpg';
    if (b.length > 3 && b[0] == 0x89 && b[1] == 0x50) return '$sha.png';
    if (b.length > 4 && b[0] == 0x25 && b[1] == 0x50) return '$sha.pdf';
    return '$sha.bin';
  }

  Future<void> _finish(SyncPeerRow peer, String result) =>
      (db.update(db.syncPeers)..where((t) => t.id.equals(peer.id))).write(SyncPeersCompanion(lastSyncAt: Value(nowMs()), lastResult: Value(result)));

  void close() => _http.close();
}

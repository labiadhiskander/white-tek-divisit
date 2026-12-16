import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:shelf_router/shelf_router.dart';

import '../../data/db.dart';
import '../../data/entity.dart';
import '../../data/media_store.dart';
import '../../data/repository.dart';
import 'sync_crypto.dart';

/// Fichiers référencés par un enregistrement (photos, documents, logos, signatures).
Set<String> referencedShas(Map<String, dynamic> data) {
  final out = <String>{};
  void walk(dynamic v, [String key = '']) {
    if (v is Map) {
      v.forEach((k, x) => walk(x, '$k'));
    } else if (v is List) {
      for (final x in v) {
        walk(x, key);
      }
    } else if (v is String && (key == 'sha' || key.endsWith('Sha')) && RegExp(r'^[0-9a-f]{64}$').hasMatch(v)) {
      out.add(v);
    }
  }

  walk(data);
  return out;
}

/// Types qu'un appareil « caméra complémentaire » est autorisé à pousser.
const cameraRoleTypes = {'photo', 'observation', 'capture_target'};

class _PendingPair {
  final Uint8List kc;
  final Uint8List ks;
  final Uint8List transcript;
  final String name;
  final String role;
  _PendingPair(this.kc, this.ks, this.transcript, this.name, this.role);
}

/// Serveur de synchronisation embarqué (PC, ou iPad au premier plan).
class SyncHost {
  final EntityRepository repo;
  final MediaStore media;
  final KeyStore keys;
  final String hostId;
  String hostName;
  bool Function() hasUpstream;
  void Function(String event)? onEvent;

  HttpServer? _server;
  SimpleKeyPairHolder? _pairing;
  final _pending = <String, _PendingPair>{};
  final _seenNonces = <String, int>{};

  SyncHost({required this.repo, required this.media, required this.keys, required this.hostId, required this.hostName, bool Function()? hasUpstream, this.onEvent})
      : hasUpstream = hasUpstream ?? (() => false);

  AppDatabase get db => repo.db;
  bool get running => _server != null;
  int? get port => _server?.port;
  PairingWindow? get pairing => _pairing?.window;

  Future<int> start({int port = 47820, InternetAddress? address}) async {
    if (_server != null) return _server!.port;
    _server = await io.serve(_router().call, address ?? InternetAddress.anyIPv4, port);
    onEvent?.call('Serveur démarré sur le port ${_server!.port}');
    return _server!.port;
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
    _pairing = null;
  }

  /// Ouvre une fenêtre d'appairage (code à 6 chiffres, 5 minutes, 5 essais).
  Future<PairingWindow> openPairing({String role = 'full', Duration ttl = const Duration(minutes: 5)}) async {
    final kp = await SyncCrypto.newKeyPair();
    final w = PairingWindow(
      code: SyncCrypto.randomCode(),
      hostPub: await SyncCrypto.publicBytes(kp),
      expires: DateTime.now().add(ttl),
      role: role,
    );
    _pairing = SimpleKeyPairHolder(kp, w);
    return w;
  }

  void closePairing() => _pairing = null;

  static Future<List<String>> localAddresses() async {
    final out = <String>[];
    if (kIsWeb) return out; // pas d'interfaces réseau dans un navigateur
    for (final i in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
      for (final a in i.addresses) {
        if (!a.isLoopback && isPrivateHost(a.address)) out.add(a.address);
      }
    }
    return out;
  }

  Response _json(Object o, {int status = 200}) => Response(status, body: jsonEncode(o), headers: {'content-type': 'application/json'});

  Router _router() {
    final r = Router();
    r.get('/api/v1/hello', (Request req) => _json({
          'app': 'divisit',
          'protocol': SyncCrypto.protocolVersion,
          'host_id': hostId,
          'host_name': hostName,
          'pairing_open': _pairing != null && !_pairing!.window.expired,
        }));
    r.post('/api/v1/pair/start', _pairStart);
    r.post('/api/v1/pair/finish', _pairFinish);
    r.post('/api/v1/ping', (Request req) => _secure(req, (dev, body) async => {'host_time': nowMs(), 'max_seq': await repo.maxSeq()}));
    r.post('/api/v1/sync/push', (Request req) => _secure(req, _push));
    r.post('/api/v1/sync/pull', (Request req) => _secure(req, _pull));
    r.post('/api/v1/blobs/missing', (Request req) => _secure(req, (dev, body) async {
          final hashes = (body['hashes'] as List).cast<String>();
          final missing = <String>[];
          for (final h in hashes) {
            if (!await media.has(h)) missing.add(h);
          }
          return {'missing': missing};
        }));
    r.post('/api/v1/blobs/put/<sha>', _blobPut);
    r.post('/api/v1/blobs/get/<sha>', _blobGet);
    return r;
  }

  Future<Response> _pairStart(Request req) async {
    final p = _pairing;
    if (p == null || p.window.expired) return _json({'error': 'pairing_closed'}, status: 403);
    final b = jsonDecode(await req.readAsString()) as Map<String, dynamic>;
    final deviceId = b['device_id'] as String;
    final clientPub = base64Decode(b['client_pub'] as String);
    final t = SyncCrypto.transcript(clientPub, p.window.hostPub, deviceId, hostId);
    final (kc, ks) = await SyncCrypto.deriveKeys(p.keyPair, clientPub, p.window.code, t);
    _pending[deviceId] = _PendingPair(kc, ks, t, (b['device_name'] ?? deviceId).toString(), p.window.role);
    return _json({
      'host_id': hostId,
      'host_name': hostName,
      'host_pub': base64Encode(p.window.hostPub),
      'proof': base64Encode(await SyncCrypto.proof(kc, 'host', t)),
    });
  }

  Future<Response> _pairFinish(Request req) async {
    final p = _pairing;
    final b = jsonDecode(await req.readAsString()) as Map<String, dynamic>;
    final deviceId = b['device_id'] as String;
    final pend = _pending.remove(deviceId);
    if (p == null || p.window.expired || pend == null) return _json({'error': 'pairing_closed'}, status: 403);
    final expected = await SyncCrypto.proof(pend.kc, 'client', pend.transcript);
    if (!SyncCrypto.constantTimeEquals(expected, base64Decode(b['proof'] as String))) {
      p.window.attempts++;
      if (p.window.attempts >= 5) _pairing = null;
      await repo.log('pair_failed', 'device', deviceId, pend.name);
      return _json({'error': 'bad_code'}, status: 401);
    }
    await keys.write('device:$deviceId', pend.ks);
    await db.into(db.pairedDevices).insertOnConflictUpdate(PairedDevicesCompanion.insert(
          deviceId: deviceId,
          name: pend.name,
          role: Value(pend.role),
          pairedAt: nowMs(),
        ));
    _pairing = null; // code à usage unique
    await repo.log('pair', 'device', deviceId, pend.name);
    onEvent?.call('Appareil appairé : ${pend.name}');
    return _json({'ok': true, 'role': pend.role});
  }

  /// Déchiffre, authentifie, contrôle anti-rejeu, exécute, chiffre la réponse.
  Future<Response> _secure(Request req, Future<Map<String, dynamic>> Function(PairedDeviceRow dev, Map<String, dynamic> body) handler) async {
    final ctx = await _auth(req);
    if (ctx is Response) return ctx;
    final (dev, key, ts, plain) = ctx as (PairedDeviceRow, Uint8List, int, Uint8List);
    final body = plain.isEmpty ? <String, dynamic>{} : jsonDecode(utf8.decode(plain)) as Map<String, dynamic>;
    try {
      final result = await handler(dev, body);
      return await _sealed(req, dev.deviceId, key, ts, utf8.encode(jsonEncode(result)));
    } on _Forbidden catch (e) {
      return _json({'error': e.message}, status: 403);
    }
  }

  Future<Object> _auth(Request req) async {
    final deviceId = req.headers['x-dv-device'];
    final ts = int.tryParse(req.headers['x-dv-time'] ?? '');
    if (deviceId == null || ts == null) return _json({'error': 'unauthenticated'}, status: 401);
    if ((nowMs() - ts).abs() > SyncCrypto.maxSkewMs) return _json({'error': 'clock_skew'}, status: 401);
    final dev = await (db.select(db.pairedDevices)..where((t) => t.deviceId.equals(deviceId))).getSingleOrNull();
    final key = await keys.read('device:$deviceId');
    if (dev == null || dev.revoked || key == null) return _json({'error': 'unknown_device'}, status: 401);
    final sealed = Uint8List.fromList(await req.read().expand((e) => e).toList());
    final nonceKey = '$deviceId:${base64Encode(sealed.length >= 12 ? sealed.sublist(0, 12) : sealed)}';
    _purgeNonces();
    if (_seenNonces.containsKey(nonceKey)) return _json({'error': 'replay'}, status: 401);
    Uint8List plain;
    try {
      plain = await SyncCrypto.open(key, sealed, SyncCrypto.aad('req', req.requestedUri.path, deviceId, ts));
    } catch (_) {
      return _json({'error': 'bad_signature'}, status: 401);
    }
    _seenNonces[nonceKey] = nowMs();
    await (db.update(db.pairedDevices)..where((t) => t.deviceId.equals(deviceId))).write(PairedDevicesCompanion(lastSeen: Value(nowMs())));
    return (dev, key, ts, plain);
  }

  void _purgeNonces() {
    final limit = nowMs() - 2 * SyncCrypto.maxSkewMs;
    _seenNonces.removeWhere((_, t) => t < limit);
  }

  Future<Response> _sealed(Request req, String deviceId, Uint8List key, int ts, List<int> plain) async {
    final out = await SyncCrypto.seal(key, plain, SyncCrypto.aad('resp', req.requestedUri.path, deviceId, ts));
    return Response.ok(out, headers: {'content-type': 'application/octet-stream'});
  }

  Future<Map<String, dynamic>> _push(PairedDeviceRow dev, Map<String, dynamic> body) async {
    if (dev.role == 'read') throw _Forbidden('read_only_device');
    final results = <Map<String, dynamic>>[];
    for (final c in (body['changes'] as List).cast<Map<String, dynamic>>()) {
      final row = Map<String, dynamic>.from(c['row'] as Map);
      if (dev.role == 'camera' && !cameraRoleTypes.contains(row['type'])) {
        results.add({'id': row['id'], 'error': 'forbidden_type'});
        continue;
      }
      final (v, conflict) = await repo.acceptPush(row, (c['base_version'] ?? 0) as int, hasUpstream: hasUpstream());
      results.add(v != null ? {'id': row['id'], 'accepted_version': v} : {'id': row['id'], 'conflict': conflict});
    }
    if (results.isNotEmpty) onEvent?.call('${dev.name} : ${results.length} modification(s) reçue(s)');
    return {'results': results, 'max_seq': await repo.maxSeq()};
  }

  Future<Map<String, dynamic>> _pull(PairedDeviceRow dev, Map<String, dynamic> body) async {
    final since = (body['since'] ?? 0) as int;
    final limit = ((body['limit'] ?? 200) as int).clamp(1, 500);
    final changes = await repo.changesSince(since, limit: limit + 1);
    final more = changes.length > limit;
    final batch = changes.take(limit).toList();
    return {
      'changes': [for (final e in batch) e.toSync()..['seq'] = e.seq],
      'next': batch.isEmpty ? since : batch.last.seq,
      'more': more,
    };
  }

  Future<Response> _blobPut(Request req, String sha) async {
    final ctx = await _auth(req);
    if (ctx is Response) return ctx;
    final (dev, key, ts, plain) = ctx as (PairedDeviceRow, Uint8List, int, Uint8List);
    if (dev.role == 'read') return _json({'error': 'read_only_device'}, status: 403);
    final name = req.url.queryParameters['name'] ?? '$sha.bin';
    try {
      await media.put(plain, name, expectedSha: sha);
    } catch (_) {
      return _json({'error': 'integrity'}, status: 422);
    }
    return _sealed(req, dev.deviceId, key, ts, utf8.encode(jsonEncode({'ok': true})));
  }

  Future<Response> _blobGet(Request req, String sha) async {
    final ctx = await _auth(req);
    if (ctx is Response) return ctx;
    final (dev, key, ts, _) = ctx as (PairedDeviceRow, Uint8List, int, Uint8List);
    final bytes = await media.bytes(sha);
    if (bytes == null) return _json({'error': 'not_found'}, status: 404);
    final info = await media.info(sha);
    final r = await _sealed(req, dev.deviceId, key, ts, bytes);
    return r.change(headers: {'x-dv-name': Uri.encodeComponent(info?.fileName ?? '$sha.bin')});
  }

  Future<void> revoke(String deviceId) async {
    await (db.update(db.pairedDevices)..where((t) => t.deviceId.equals(deviceId))).write(const PairedDevicesCompanion(revoked: Value(true)));
    await keys.delete('device:$deviceId');
    await repo.log('revoke', 'device', deviceId, '');
  }
}

class _Forbidden implements Exception {
  final String message;
  _Forbidden(this.message);
}

class PairingWindow {
  final String code;
  final Uint8List hostPub;
  final DateTime expires;
  final String role;
  int attempts = 0;
  PairingWindow({required this.code, required this.hostPub, required this.expires, required this.role});
  bool get expired => DateTime.now().isAfter(expires);

  /// Contenu du QR code d'appairage.
  String qrPayload(String host, int port, String hostId) => jsonEncode({
        'dv': 1,
        'u': 'http://$host:$port',
        'h': hostId,
        'k': base64Encode(hostPub),
        'c': code,
      });
}

class SimpleKeyPairHolder {
  final dynamic keyPair;
  final PairingWindow window;
  SimpleKeyPairHolder(this.keyPair, this.window);
}

/// Utilitaire : entité → ligne JSON de synchronisation.
Map<String, dynamic> syncRow(Entity e) => e.toSync();

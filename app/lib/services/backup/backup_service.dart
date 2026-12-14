import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart' as h;
import 'package:cryptography/cryptography.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;

import '../../data/db.dart';
import '../../data/media_store.dart';
import '../../data/repository.dart';
import '../report/export_service.dart';
import '../sync/sync_crypto.dart';

class BackupInfo {
  final String path;
  final int createdAt;
  final bool encrypted;
  final int entities;
  final int files;
  final int size;
  final String sha256;
  BackupInfo(this.path, this.createdAt, this.encrypted, this.entities, this.files, this.size, this.sha256);
  Map<String, dynamic> toJson() => {'path': path, 'createdAt': createdAt, 'encrypted': encrypted, 'entities': entities, 'files': files, 'size': size, 'sha256': sha256};
  static BackupInfo fromJson(Map<String, dynamic> m) =>
      BackupInfo(m['path'], m['createdAt'], m['encrypted'], m['entities'], m['files'], m['size'], m['sha256'] ?? '');
}

class VerifyResult {
  final bool ok;
  final int checked;
  final List<String> errors;
  final Map<String, dynamic> header;
  VerifyResult(this.ok, this.checked, this.errors, this.header);
}

/// Sauvegardes cohérentes (instantané SQLite `VACUUM INTO`, jamais la base active),
/// chiffrées fichier par fichier (AES-256-GCM, clé PBKDF2), à mémoire bornée,
/// vérifiables (SHA-256) et restaurables totalement ou par projet.
class BackupService {
  final EntityRepository repo;
  final MediaStore media;
  final Directory dataDir;
  BackupService(this.repo, this.media, this.dataDir);

  AppDatabase get db => repo.db;
  static const _iterations = 200000;
  static const format = 'divisit-backup';

  Future<Uint8List> _key(String password, List<int> salt) async {
    final k = await Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: _iterations, bits: 256)
        .deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt);
    return Uint8List.fromList(await k.extractBytes());
  }

  Future<Uint8List> _wrap(Uint8List? key, String name, List<int> data) async =>
      key == null ? Uint8List.fromList(data) : SyncCrypto.seal(key, data, utf8.encode(name));

  Future<Uint8List> _unwrap(Uint8List? key, String name, Uint8List data) async =>
      key == null ? data : SyncCrypto.open(key, data, utf8.encode(name));

  String _stamp() {
    final n = DateTime.now();
    String t(int v) => v.toString().padLeft(2, '0');
    return '${n.year}${t(n.month)}${t(n.day)}_${t(n.hour)}${t(n.minute)}${t(n.second)}';
  }

  /// Crée une sauvegarde complète dans [destDir] (disque externe, clé USB, NAS, dossier OneDrive…).
  Future<BackupInfo> create(Directory destDir, {String? password, void Function(double)? onProgress}) async {
    await destDir.create(recursive: true);
    final tmp = Directory(p.join(dataDir.path, 'tmp'))..createSync(recursive: true);
    final snap = File(p.join(tmp.path, 'snapshot_${nowMs()}.db'));
    if (snap.existsSync()) snap.deleteSync();
    await db.customStatement("VACUUM INTO '${snap.path.replaceAll("'", "''")}'");
    final salt = SyncCrypto.randomBytes(16);
    final key = password == null || password.isEmpty ? null : await _key(password, salt);
    final out = File(p.join(destDir.path, 'divisit_sauvegarde_${_stamp()}.dvbak'));
    final enc = ZipFileEncoder()..create(out.path, level: 0);
    final header = {
      'format': format,
      'version': 1,
      'app': 'WHITE-TEK DiVisit 1.0.0',
      'created': DateTime.now().toUtc().toIso8601String(),
      'device': repo.deviceId,
      'schema': db.schemaVersion,
      'encrypted': key != null,
      if (key != null) 'kdf': {'alg': 'pbkdf2-hmac-sha256', 'iterations': _iterations, 'salt': base64Encode(salt)},
    };
    enc.addArchiveFile(ArchiveFile.bytes('header.json', utf8.encode(jsonEncode(header))));
    final entries = <Map<String, dynamic>>[];
    Future<void> add(String name, Uint8List plain) async {
      entries.add({'name': name, 'sha256': h.sha256.convert(plain).toString(), 'size': plain.length});
      enc.addArchiveFile(ArchiveFile.bytes(name, await _wrap(key, name, plain)));
    }

    await add('db/divisit.db', await snap.readAsBytes());
    snap.deleteSync();
    final blobs = await db.select(db.blobs).get();
    for (var i = 0; i < blobs.length; i++) {
      onProgress?.call(i / (blobs.length + 1));
      final b = await media.bytes(blobs[i].sha256);
      if (b != null) await add('files/${blobs[i].sha256}/${blobs[i].fileName}', b);
    }
    final count = await repo.db.customSelect('SELECT COUNT(*) AS c FROM entities').getSingle();
    final manifest = {'entries': entries, 'entities': count.read<int>('c'), 'files': blobs.length};
    enc.addArchiveFile(ArchiveFile.bytes('manifest.json', await _wrap(key, 'manifest.json', utf8.encode(jsonEncode(manifest)))));
    await enc.close();
    final digest = (await h.sha256.bind(out.openRead()).first).toString();
    final info = BackupInfo(out.path, nowMs(), key != null, count.read<int>('c'), blobs.length, await out.length(), digest);
    await _record(info);
    await repo.log('backup', '', '', '${out.path} enc=${key != null}');
    onProgress?.call(1);
    return info;
  }

  Future<void> _record(BackupInfo info) async {
    final list = await history();
    list.insert(0, info);
    await repo.setSetting('backup.history', jsonEncode(list.take(50).map((e) => e.toJson()).toList()));
    await repo.setSetting('backup.last', '${info.createdAt}');
  }

  Future<List<BackupInfo>> history() async {
    final s = await repo.setting('backup.history');
    if (s == null) return [];
    return (jsonDecode(s) as List).map((e) => BackupInfo.fromJson(Map<String, dynamic>.from(e))).toList();
  }

  Future<(Archive, Map<String, dynamic>, Uint8List?)> _open(String path, String? password) async {
    final arch = ZipDecoder().decodeStream(InputFileStream(path));
    final hf = arch.findFile('header.json');
    if (hf == null) throw const FormatException('Fichier de sauvegarde DiVisit invalide');
    final header = jsonDecode(utf8.decode(hf.readBytes()!)) as Map<String, dynamic>;
    if (header['format'] != format) throw const FormatException('Format de sauvegarde inconnu');
    Uint8List? key;
    if (header['encrypted'] == true) {
      if (password == null || password.isEmpty) throw const FormatException('Mot de passe requis');
      key = await _key(password, base64Decode(header['kdf']['salt'] as String));
    }
    return (arch, header, key);
  }

  Future<Map<String, dynamic>> _manifest(Archive arch, Uint8List? key) async {
    try {
      return jsonDecode(utf8.decode(await _unwrap(key, 'manifest.json', arch.findFile('manifest.json')!.readBytes()!))) as Map<String, dynamic>;
    } catch (_) {
      throw const FormatException('Mot de passe incorrect ou sauvegarde altérée');
    }
  }

  /// Vérification d'intégrité : déchiffrement + SHA-256 de chaque élément.
  Future<VerifyResult> verify(String path, {String? password}) async {
    final (arch, header, key) = await _open(path, password);
    final m = await _manifest(arch, key);
    final errors = <String>[];
    var n = 0;
    for (final e in (m['entries'] as List).cast<Map<String, dynamic>>()) {
      final f = arch.findFile(e['name'] as String);
      if (f == null) {
        errors.add('Absent : ${e['name']}');
        continue;
      }
      try {
        final plain = await _unwrap(key, e['name'] as String, f.readBytes()!);
        if (h.sha256.convert(plain).toString() != e['sha256']) errors.add('Empreinte différente : ${e['name']}');
      } catch (_) {
        errors.add('Déchiffrement impossible : ${e['name']}');
      }
      n++;
    }
    await repo.log('backup_verify', '', '', '$path ok=${errors.isEmpty}');
    return VerifyResult(errors.isEmpty, n, errors, header);
  }

  Future<File> _extractDb(Archive arch, Uint8List? key, File target) async {
    final f = arch.findFile('db/divisit.db')!;
    await target.parent.create(recursive: true);
    await target.writeAsBytes(await _unwrap(key, 'db/divisit.db', f.readBytes()!), flush: true);
    return target;
  }

  Future<int> _importFiles(Archive arch, Uint8List? key, {Set<String>? only}) async {
    var n = 0;
    for (final f in arch.files) {
      if (!f.isFile || !f.name.startsWith('files/')) continue;
      final parts = f.name.split('/');
      if (only != null && !only.contains(parts[1])) continue;
      if (await media.has(parts[1])) continue;
      await media.put(await _unwrap(key, f.name, f.readBytes()!), parts.sublist(2).join('/'), expectedSha: parts[1]);
      n++;
    }
    return n;
  }

  /// Liste des projets contenus dans une sauvegarde.
  Future<List<(String, String)>> projectsIn(String path, {String? password}) async {
    final (arch, _, key) = await _open(path, password);
    await _manifest(arch, key);
    final f = await _extractDb(arch, key, File(p.join(dataDir.path, 'tmp', 'inspect_${nowMs()}.db')));
    final other = AppDatabase(NativeDatabase(f));
    try {
      final rows = await other.customSelect("SELECT id, ref, title FROM entities WHERE type='project' AND deleted=0").get();
      return rows.map((r) => (r.read<String>('id'), '${r.read<String>('ref')} — ${r.read<String>('title')}')).toList();
    } finally {
      await other.close();
      f.deleteSync();
    }
  }

  /// Restauration d'un projet dans la base active (fusion, conflits enregistrés, rien d'écrasé silencieusement).
  Future<ImportReport> restoreProject(String path, String projectId, {String? password}) async {
    final (arch, _, key) = await _open(path, password);
    await _manifest(arch, key);
    final f = await _extractDb(arch, key, File(p.join(dataDir.path, 'tmp', 'project_${nowMs()}.db')));
    final other = AppDatabase(NativeDatabase(f));
    try {
      final src = EntityRepository(other, deviceId: 'backup');
      final ex = ExportService(src, media, const _NoFonts());
      final entities = await ex.projectEntities(projectId);
      final shas = <String>{};
      var applied = 0, conflicts = 0, unchanged = 0;
      for (final e in entities) {
        for (final k in ['sha', 'annotatedSha', 'logoSha']) {
          if (e.s(k).isNotEmpty) shas.add(e.s(k));
        }
        final r = await repo.applyRemote(e.toSync(), peer: 'restauration');
        if (r == ApplyResult.applied) applied++;
        if (r == ApplyResult.conflict) conflicts++;
        if (r == ApplyResult.unchanged || r == ApplyResult.stale) unchanged++;
      }
      final files = await _importFiles(arch, key, only: shas);
      await repo.log('restore_project', 'project', projectId, 'applied=$applied conflicts=$conflicts');
      return ImportReport(applied, conflicts, unchanged, files);
    } finally {
      await other.close();
      f.deleteSync();
    }
  }

  /// Restauration complète : préparée maintenant, appliquée au prochain démarrage
  /// (la base active n'est jamais remplacée pendant son utilisation).
  Future<void> stageFullRestore(String path, {String? password}) async {
    final v = await verify(path, password: password);
    if (!v.ok) throw FormatException('Sauvegarde invalide : ${v.errors.first}');
    final (arch, _, key) = await _open(path, password);
    final dir = Directory(p.join(dataDir.path, 'restore'))..createSync(recursive: true);
    await _extractDb(arch, key, File(p.join(dir.path, 'divisit.db')));
    await _importFiles(arch, key);
    await File(p.join(dir.path, 'PENDING')).writeAsString(path);
    await repo.log('restore_staged', '', '', path);
  }

  /// À appeler au démarrage, avant l'ouverture de la base.
  static Future<bool> applyPendingRestore(Directory dataDir, File dbFile) async {
    final flag = File(p.join(dataDir.path, 'restore', 'PENDING'));
    if (!flag.existsSync()) return false;
    final staged = File(p.join(dataDir.path, 'restore', 'divisit.db'));
    if (!staged.existsSync()) {
      flag.deleteSync();
      return false;
    }
    final safety = Directory(p.join(dataDir.path, 'safety'))..createSync(recursive: true);
    if (dbFile.existsSync()) dbFile.copySync(p.join(safety.path, 'avant_restauration_${DateTime.now().millisecondsSinceEpoch}.db'));
    for (final ext in ['', '-wal', '-shm']) {
      final f = File('${dbFile.path}$ext');
      if (f.existsSync()) f.deleteSync();
    }
    staged.copySync(dbFile.path);
    staged.deleteSync();
    flag.deleteSync();
    return true;
  }

  /// Sauvegarde automatique quotidienne si activée ; conserve les N dernières.
  Future<BackupInfo?> autoBackupIfDue({required String? password, Duration every = const Duration(hours: 24)}) async {
    if (await repo.setting('backup.auto') != 'true') return null;
    final last = int.tryParse(await repo.setting('backup.last') ?? '') ?? 0;
    if (nowMs() - last < every.inMilliseconds) return null;
    final dir = Directory(await repo.setting('backup.dir') ?? p.join(dataDir.path, 'backups'));
    final info = await create(dir, password: password);
    final keep = int.tryParse(await repo.setting('backup.keep') ?? '') ?? 10;
    final files = dir.listSync().whereType<File>().where((f) => f.path.endsWith('.dvbak')).toList()
      ..sort((a, b) => b.path.compareTo(a.path));
    for (final f in files.skip(keep)) {
      f.deleteSync();
    }
    return info;
  }
}

class _NoFonts {
  const _NoFonts();
}

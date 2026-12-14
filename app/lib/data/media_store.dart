import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

import 'db.dart';
import 'repository.dart';

/// Magasin de fichiers adressé par contenu (SHA-256).
/// Les originaux ne sont jamais modifiés ; miniatures et versions « rapport »
/// sont des fichiers dérivés régénérables.
class MediaStore {
  final AppDatabase db;
  final Directory root;
  MediaStore(this.db, this.root);

  Directory get _files => Directory(p.join(root.path, 'files'));
  Directory get _thumbs => Directory(p.join(root.path, 'thumbs'));
  Directory get _derived => Directory(p.join(root.path, 'derived'));

  Future<void> init() async {
    for (final d in [_files, _thumbs, _derived]) {
      await d.create(recursive: true);
    }
  }

  static String hash(Uint8List bytes) => sha256.convert(bytes).toString();

  static String extOf(String name) {
    final e = p.extension(name).toLowerCase();
    return e.isEmpty ? '.bin' : e;
  }

  static String mimeOf(String name) {
    switch (extOf(name)) {
      case '.jpg':
      case '.jpeg':
        return 'image/jpeg';
      case '.png':
        return 'image/png';
      case '.heic':
        return 'image/heic';
      case '.pdf':
        return 'application/pdf';
      case '.docx':
        return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
      case '.xlsx':
        return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
      case '.doc':
        return 'application/msword';
      case '.xls':
        return 'application/vnd.ms-excel';
      case '.dwg':
        return 'application/acad';
      case '.ifc':
        return 'application/x-step';
      case '.zip':
        return 'application/zip';
      case '.csv':
        return 'text/csv';
      case '.txt':
        return 'text/plain';
    }
    return 'application/octet-stream';
  }

  String _shard(String sha) => sha.substring(0, 2);

  Future<File?> fileFor(String sha) async {
    final row = await (db.select(db.blobs)..where((t) => t.sha256.equals(sha))).getSingleOrNull();
    if (row == null) return null;
    final f = File(p.join(_files.path, _shard(sha), '$sha${extOf(row.fileName)}'));
    return await f.exists() ? f : null;
  }

  Future<bool> has(String sha) async => (await fileFor(sha)) != null;

  Future<Uint8List?> bytes(String sha) async => (await fileFor(sha))?.readAsBytes();

  Future<BlobRow?> info(String sha) => (db.select(db.blobs)..where((t) => t.sha256.equals(sha))).getSingleOrNull();

  /// Enregistre des octets ; retourne le SHA-256. Idempotent (dé-duplication).
  Future<String> put(Uint8List data, String fileName, {String? expectedSha}) async {
    final sha = hash(data);
    if (expectedSha != null && expectedSha != sha) {
      throw StateError('Integrity check failed for $fileName');
    }
    final dir = Directory(p.join(_files.path, _shard(sha)));
    await dir.create(recursive: true);
    final f = File(p.join(dir.path, '$sha${extOf(fileName)}'));
    if (!await f.exists()) {
      final tmp = File('${f.path}.part');
      await tmp.writeAsBytes(data, flush: true);
      await tmp.rename(f.path);
    }
    await db.into(db.blobs).insertOnConflictUpdate(BlobsCompanion.insert(
          sha256: sha,
          fileName: p.basename(fileName),
          mime: mimeOf(fileName),
          size: data.length,
          createdAt: nowMs(),
        ));
    if (isImage(fileName)) {
      await thumbnail(sha);
    }
    return sha;
  }

  Future<String> importFile(String path) async => put(await File(path).readAsBytes(), p.basename(path));

  static bool isImage(String name) => const {'.jpg', '.jpeg', '.png'}.contains(extOf(name));

  /// Miniature 320 px (générée hors du fil UI).
  Future<File?> thumbnail(String sha) async {
    final t = File(p.join(_thumbs.path, '$sha.jpg'));
    if (await t.exists()) return t;
    final src = await bytes(sha);
    if (src == null) return null;
    final out = await compute(_resize, _ResizeJob(src, 320, 70));
    if (out == null) return null;
    await t.writeAsBytes(out, flush: true);
    return t;
  }

  /// Version compressée pour les rapports (côté long, qualité JPEG), mise en cache.
  Future<Uint8List?> reportImage(String sha, {int maxSide = 1600, int quality = 75}) async {
    final f = File(p.join(_derived.path, '${sha}_${maxSide}_$quality.jpg'));
    if (await f.exists()) return f.readAsBytes();
    final src = await bytes(sha);
    if (src == null) return null;
    final out = await compute(_resize, _ResizeJob(src, maxSide, quality));
    if (out == null) return null;
    await f.writeAsBytes(out, flush: true);
    return out;
  }

  /// Ré-encode une image sans métadonnées EXIF (GPS, appareil…).
  static Future<Uint8List?> stripMetadata(Uint8List src) => compute(_resize, _ResizeJob(src, 100000, 92));

  Future<List<String>> allShas() async => (await db.select(db.blobs).get()).map((b) => b.sha256).toList();

  Future<int> totalSize() async {
    final r = await db.customSelect('SELECT COALESCE(SUM(size),0) AS s FROM blobs').getSingle();
    return r.read<int>('s');
  }
}

class _ResizeJob {
  final Uint8List bytes;
  final int maxSide;
  final int quality;
  _ResizeJob(this.bytes, this.maxSide, this.quality);
}

Uint8List? _resize(_ResizeJob job) {
  final decoded = img.decodeImage(job.bytes);
  if (decoded == null) return null;
  final oriented = img.bakeOrientation(decoded);
  img.Image out = oriented;
  final longSide = oriented.width > oriented.height ? oriented.width : oriented.height;
  if (longSide > job.maxSide) {
    out = oriented.width >= oriented.height
        ? img.copyResize(oriented, width: job.maxSide, interpolation: img.Interpolation.average)
        : img.copyResize(oriented, height: job.maxSide, interpolation: img.Interpolation.average);
  }
  out.exif = img.ExifData();
  return Uint8List.fromList(img.encodeJpg(out, quality: job.quality));
}

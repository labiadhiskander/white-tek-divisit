import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

import '../platform/blob_fs.dart';
import 'db.dart';
import 'repository.dart';

/// Magasin de fichiers adressé par contenu (SHA-256).
/// Les originaux ne sont jamais modifiés ; miniatures et versions « rapport »
/// sont des fichiers dérivés régénérables.
class MediaStore {
  final AppDatabase db;
  final BlobFs fs;

  /// Fichiers dans [root] (Windows, iPadOS, iOS).
  MediaStore(this.db, Directory root) : fs = FileBlobFs(root.path);

  /// Stockage fourni (navigateur : DbBlobFs).
  MediaStore.withFs(this.db, this.fs);

  Future<void> init() => fs.init();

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

  Future<String?> _key(String sha) async {
    final row = await (db.select(db.blobs)..where((t) => t.sha256.equals(sha))).getSingleOrNull();
    if (row == null) return null;
    return 'files/${_shard(sha)}/$sha${extOf(row.fileName)}';
  }

  Future<bool> has(String sha) async {
    final k = await _key(sha);
    return k != null && await fs.exists(k);
  }

  Future<Uint8List?> bytes(String sha) async {
    final k = await _key(sha);
    return k == null ? null : fs.read(k);
  }

  Future<BlobRow?> info(String sha) => (db.select(db.blobs)..where((t) => t.sha256.equals(sha))).getSingleOrNull();

  /// Enregistre des octets ; retourne le SHA-256. Idempotent (dé-duplication).
  Future<String> put(Uint8List data, String fileName, {String? expectedSha}) async {
    final sha = hash(data);
    if (expectedSha != null && expectedSha != sha) {
      throw StateError('Integrity check failed for $fileName');
    }
    final key = 'files/${_shard(sha)}/$sha${extOf(fileName)}';
    if (!await fs.exists(key)) await fs.write(key, data);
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

  static bool isImage(String name) => const {'.jpg', '.jpeg', '.png'}.contains(extOf(name));

  /// Miniature 320 px (générée hors du fil UI quand la plateforme le permet).
  Future<Uint8List?> thumbnail(String sha) async {
    final key = 'thumbs/$sha.jpg';
    final cached = await fs.read(key);
    if (cached != null) return cached;
    final src = await bytes(sha);
    if (src == null) return null;
    final out = await compute(_resize, _ResizeJob(src, 320, 70));
    if (out == null) return null;
    await fs.write(key, out);
    return out;
  }

  /// Version compressée pour les rapports (côté long, qualité JPEG), mise en cache.
  Future<Uint8List?> reportImage(String sha, {int maxSide = 1600, int quality = 75}) async {
    final key = 'derived/${sha}_${maxSide}_$quality.jpg';
    final cached = await fs.read(key);
    if (cached != null) return cached;
    final src = await bytes(sha);
    if (src == null) return null;
    final out = await compute(_resize, _ResizeJob(src, maxSide, quality));
    if (out == null) return null;
    await fs.write(key, out);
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

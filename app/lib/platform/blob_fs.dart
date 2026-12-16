import 'dart:typed_data';

import 'package:drift/drift.dart';

import '../data/db.dart';

export 'blob_fs_stub.dart' if (dart.library.io) 'blob_fs_io.dart';

/// Stockage d'octets par clé relative (« files/ab/abcd….jpg », « thumbs/… »).
/// Fichiers sur Windows / iPad / iPhone ; table SQLite dans le navigateur.
abstract class BlobFs {
  Future<Uint8List?> read(String key);
  Future<void> write(String key, Uint8List data);
  Future<bool> exists(String key);
  Future<void> init() async {}
}

/// Version navigateur : les octets sont dans la base locale (OPFS / IndexedDB).
class DbBlobFs extends BlobFs {
  final AppDatabase db;
  DbBlobFs(this.db);

  @override
  Future<void> init() => db.customStatement('CREATE TABLE IF NOT EXISTS blob_store (k TEXT PRIMARY KEY, v BLOB NOT NULL)');

  @override
  Future<Uint8List?> read(String key) async {
    final r = await db.customSelect('SELECT v FROM blob_store WHERE k = ?', variables: [Variable.withString(key)]).getSingleOrNull();
    return r?.read<Uint8List>('v');
  }

  @override
  Future<void> write(String key, Uint8List data) =>
      db.customStatement('INSERT OR REPLACE INTO blob_store (k, v) VALUES (?, ?)', [key, data]);

  @override
  Future<bool> exists(String key) async =>
      (await db.customSelect('SELECT 1 FROM blob_store WHERE k = ?', variables: [Variable.withString(key)]).getSingleOrNull()) != null;
}

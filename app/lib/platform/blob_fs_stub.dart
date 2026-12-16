import 'dart:typed_data';

import 'blob_fs.dart';

/// Pas de système de fichiers dans le navigateur : utiliser DbBlobFs.
class FileBlobFs extends BlobFs {
  FileBlobFs(String root);
  @override
  Future<Uint8List?> read(String key) => throw UnsupportedError('fichiers indisponibles');
  @override
  Future<void> write(String key, Uint8List data) => throw UnsupportedError('fichiers indisponibles');
  @override
  Future<bool> exists(String key) => throw UnsupportedError('fichiers indisponibles');
}

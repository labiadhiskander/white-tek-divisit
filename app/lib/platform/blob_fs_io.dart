import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import 'blob_fs.dart';

/// Version fichiers (Windows, iPadOS, iOS, Linux) : écriture atomique (.part puis renommage).
class FileBlobFs extends BlobFs {
  final String root;
  FileBlobFs(this.root);

  File _f(String key) => File(p.joinAll([root, ...key.split('/')]));

  @override
  Future<void> init() => Directory(root).create(recursive: true);

  @override
  Future<Uint8List?> read(String key) async {
    final f = _f(key);
    return await f.exists() ? f.readAsBytes() : null;
  }

  @override
  Future<void> write(String key, Uint8List data) async {
    final f = _f(key);
    await f.parent.create(recursive: true);
    final tmp = File('${f.path}.part');
    await tmp.writeAsBytes(data, flush: true);
    await tmp.rename(f.path);
  }

  @override
  Future<bool> exists(String key) => _f(key).exists();
}

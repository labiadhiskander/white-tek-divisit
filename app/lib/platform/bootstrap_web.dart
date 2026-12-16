import 'package:drift_flutter/drift_flutter.dart';

import '../app_services.dart';
import '../data/db.dart';
import '../data/media_store.dart';
import 'blob_fs.dart';
import 'bootstrap_common.dart';
import 'web_keys.dart';

/// Navigateur (Safari iPad/iPhone, Edge, Chrome) : base SQLite WebAssembly persistée
/// dans le navigateur (OPFS ou IndexedDB), fichiers dans la base.
Future<AppServices> bootstrap() async {
  final db = AppDatabase(driftDatabase(
    name: 'divisit',
    web: DriftWebOptions(sqlite3Wasm: Uri.parse('sqlite3.wasm'), driftWorker: Uri.parse('drift_worker.js')),
  ));
  return finishBootstrap(
    db: db,
    media: (db) => MediaStore.withFs(db, DbBlobFs(db)),
    dataDir: null,
    keys: WebKeyStore(db),
    defaultDeviceName: 'Navigateur web',
  );
}

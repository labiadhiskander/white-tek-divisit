import 'dart:io';

import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../app_services.dart';
import '../data/db.dart';
import '../data/media_store.dart';
import '../services/backup/backup_service.dart';
import 'bootstrap_common.dart';

/// Windows / iPadOS / iOS : dossier de données, restauration en attente, SQLite (WAL), fichiers.
Future<AppServices> bootstrap() async {
  final support = await getApplicationSupportDirectory();
  final dataDir = Directory(p.join(support.path, 'WHITE-TEK DiVisit'))..createSync(recursive: true);
  final dbFile = File(p.join(dataDir.path, 'divisit.db'));
  await BackupService.applyPendingRestore(dataDir, dbFile);
  final db = AppDatabase(NativeDatabase.createInBackground(dbFile, setup: (raw) {
    raw.execute('PRAGMA journal_mode = WAL');
    raw.execute('PRAGMA synchronous = NORMAL');
  }));
  return finishBootstrap(
    db: db,
    media: (db) => MediaStore(db, Directory(p.join(dataDir.path, 'media'))),
    dataDir: dataDir,
    keys: SecureKeyStore(),
    defaultDeviceName: '${Platform.isIOS ? 'iPad/iPhone' : Platform.operatingSystem} — ${Platform.localHostname}',
  );
}

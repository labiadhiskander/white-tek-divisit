import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'app_services.dart';
import 'data/db.dart';
import 'data/media_store.dart';
import 'data/repository.dart';
import 'services/backup/backup_service.dart';
import 'ui/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final services = await bootstrap();
  runApp(ServicesScope(services: services, child: const DiVisitApp()));
}

/// Démarrage : dossier de données, restauration en attente, base SQLite (WAL),
/// magasin de médias, identifiant d'appareil, bibliothèques initiales.
Future<AppServices> bootstrap() async {
  final support = await getApplicationSupportDirectory();
  final dataDir = Directory(p.join(support.path, 'WHITE-TEK DiVisit'))..createSync(recursive: true);
  final dbFile = File(p.join(dataDir.path, 'divisit.db'));
  await BackupService.applyPendingRestore(dataDir, dbFile);
  final db = AppDatabase(NativeDatabase.createInBackground(dbFile, setup: (raw) {
    raw.execute('PRAGMA journal_mode = WAL');
    raw.execute('PRAGMA synchronous = NORMAL');
  }));
  final repo = EntityRepository(db, deviceId: 'pending');
  var deviceId = await repo.setting('device.id');
  if (deviceId == null) {
    deviceId = 'dev-${newId()}';
    await repo.setSetting('device.id', deviceId);
  }
  repo.deviceId = deviceId;
  final deviceName = await repo.setting('device.name') ?? '${Platform.isIOS ? 'iPad/iPhone' : Platform.operatingSystem} — ${Platform.localHostname}';
  final media = MediaStore(db, Directory(p.join(dataDir.path, 'media')));
  await media.init();
  final services = AppServices(repo: repo, media: media, dataDir: dataDir, keys: SecureKeyStore(), deviceName: deviceName);
  await services.visits.seedLibraries();
  await services.loadPrefs();
  return services;
}

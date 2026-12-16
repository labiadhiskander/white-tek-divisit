import '../app_services.dart';
import '../data/db.dart';
import '../data/media_store.dart';
import '../data/repository.dart';
import '../services/sync/sync_crypto.dart';

/// Partie commune du démarrage : identifiant d'appareil, services, bibliothèques initiales.
Future<AppServices> finishBootstrap({
  required AppDatabase db,
  required MediaStore Function(AppDatabase) media,
  required dynamic dataDir,
  required KeyStore keys,
  required String defaultDeviceName,
}) async {
  final repo = EntityRepository(db, deviceId: 'pending');
  var deviceId = await repo.setting('device.id');
  if (deviceId == null) {
    deviceId = 'dev-${newId()}';
    await repo.setSetting('device.id', deviceId);
  }
  repo.deviceId = deviceId;
  final deviceName = await repo.setting('device.name') ?? defaultDeviceName;
  final m = media(db);
  await m.init();
  final services = AppServices(repo: repo, media: m, dataDir: dataDir, keys: keys, deviceName: deviceName);
  await services.visits.seedLibraries();
  await services.loadPrefs();
  return services;
}

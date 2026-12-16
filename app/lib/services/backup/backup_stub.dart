import '../../data/media_store.dart';
import '../../data/repository.dart';
import '../report/export_service.dart';
import 'backup_types.dart';

export 'backup_types.dart';

/// Navigateur : pas de sauvegarde locale. Les données sont conservées sur le serveur
/// (sauvegardé par l'administrateur) et sur les appareils synchronisés.
class BackupService {
  BackupService(EntityRepository repo, MediaStore media, Object? dataDir);
  static const supported = false;
  Never _no() => throw UnsupportedError('Sauvegardes locales indisponibles dans le navigateur.');
  Future<BackupInfo> create(Object destDir, {String? password, void Function(double)? onProgress}) async => _no();
  Future<List<BackupInfo>> history() async => const [];
  Future<VerifyResult> verify(String path, {String? password}) async => _no();
  Future<List<(String, String)>> projectsIn(String path, {String? password}) async => _no();
  Future<ImportReport> restoreProject(String path, String projectId, {String? password}) async => _no();
  Future<void> stageFullRestore(String path, {String? password}) async => _no();
  Future<BackupInfo?> autoBackupIfDue({required String? password, Duration every = const Duration(hours: 24)}) async => null;
}

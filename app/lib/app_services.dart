import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'core/i18n.dart';
import 'data/media_store.dart';
import 'data/repository.dart';
import 'services/account/account_service.dart';
import 'services/ai/ai_service.dart';
import 'services/backup/backup.dart';
import 'services/report/export_service.dart';
import 'services/report/pdf_renderer.dart';
import 'services/security/security_service.dart';
import 'services/sync/sync_client.dart';
import 'services/sync/sync_crypto.dart';
import 'services/sync/sync_host.dart';
import 'services/visit_service.dart';

/// Coffre sécurisé du système (Trousseau iOS, DPAPI Windows).
class SecureKeyStore implements KeyStore {
  final _s = const FlutterSecureStorage();
  @override
  Future<Uint8List?> read(String name) async {
    final v = await _s.read(key: 'dv.$name');
    return v == null ? null : base64Decode(v);
  }

  @override
  Future<void> write(String name, Uint8List key) => _s.write(key: 'dv.$name', value: base64Encode(key));
  @override
  Future<void> delete(String name) => _s.delete(key: 'dv.$name');
}

/// Préférences d'affichage (persistées dans les paramètres).
class UiPrefs {
  final themeMode = ValueNotifier<String>('system');
  final textScale = ValueNotifier<double>(1.0);
  final primary = ValueNotifier<int>(0xFF0B1F3A);
  final accent = ValueNotifier<int>(0xFF1A73E8);
  final background = ValueNotifier<int>(0xFFF1F3F4);
}

/// Conteneur des services de l'application.
class AppServices {
  final EntityRepository repo;
  final MediaStore media;
  /// Dossier de données (null dans le navigateur).
  final Directory? dataDir;
  final KeyStore keys;
  late final VisitService visits = VisitService(repo);
  late final SecurityService security = SecurityService(repo);
  late final BackupService backup = BackupService(repo, media, dataDir as dynamic);
  late final AiService ai = AiService(repo, keys);
  late final AccountService account = AccountService(repo: repo, client: client, security: security, keys: keys);
  late final SyncHost host;
  late final SyncClient client;
  final prefs = UiPrefs();
  final syncStatus = ValueNotifier<String>('');
  ReportFonts? _fonts;
  String deviceName;

  AppServices({required this.repo, required this.media, this.dataDir, required this.keys, required this.deviceName}) {
    host = SyncHost(repo: repo, media: media, keys: keys, hostId: repo.deviceId, hostName: deviceName, hasUpstream: () => false);
    client = SyncClient(repo: repo, media: media, keys: keys, deviceId: repo.deviceId, deviceName: deviceName);
    // Traçabilité : chaque écriture est attribuée à l'utilisateur connecté.
    repo.currentUser = () => security.current.value?.name ?? '';
  }

  Future<ReportFonts> fonts() async {
    if (_fonts != null) return _fonts!;
    Future<Uint8List> load(String n) async => (await rootBundle.load('assets/fonts/$n')).buffer.asUint8List();
    _fonts = ReportFonts(await load('NotoSans-Regular.ttf'), await load('NotoSans-Bold.ttf'), await load('NotoSans-Italic.ttf'), await load('NotoSansMath-Regular.ttf'));
    return _fonts!;
  }

  Future<ExportService> exporter() async => ExportService(repo, media, await fonts());

  Future<void> loadPrefs() async {
    prefs.themeMode.value = await repo.setting('ui.theme') ?? 'system';
    prefs.textScale.value = double.tryParse(await repo.setting('ui.textScale') ?? '') ?? 1.0;
    prefs.primary.value = int.tryParse(await repo.setting('ui.primary') ?? await repo.setting('branding.primaryColor') ?? '') ?? 0xFF0B1F3A;
    prefs.accent.value = int.tryParse(await repo.setting('ui.accent') ?? '') ?? 0xFF1A73E8;
    prefs.background.value = int.tryParse(await repo.setting('ui.background') ?? '') ?? 0xFFF1F3F4;
    I18n.lang.value = await repo.setting('ui.lang') ?? 'fr';
    final lockMin = int.tryParse(await repo.setting('security.autoLockMinutes') ?? '') ?? 5;
    security.autoLock = Duration(minutes: lockMin);
    // Navigateur : le serveur qui sert la page est par définition le serveur distant autorisé.
    client.allowRemote = kIsWeb || await repo.setting('sync.remoteEnabled') == 'true';
  }

  Future<String?> backupPassword() async {
    final k = await keys.read('backup_password');
    return k == null ? null : utf8.decode(k);
  }

  static AppServices of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<ServicesScope>()!.services;
}

class ServicesScope extends InheritedWidget {
  final AppServices services;
  const ServicesScope({super.key, required this.services, required super.child});
  @override
  bool updateShouldNotify(ServicesScope oldWidget) => false;
}

bool get isWebPlatform => kIsWeb;
bool get isMobilePlatform => !kIsWeb && (Platform.isIOS || Platform.isAndroid);
bool get isDesktopPlatform => !kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux);

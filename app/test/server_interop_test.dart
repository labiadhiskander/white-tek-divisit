// Test d'interopérabilité client Dart ⇄ serveur FastAPI.
// Exécuté par scripts/run_tests.sh qui démarre le serveur et ouvre l'appairage :
//   DIVISIT_SERVER_URL=http://127.0.0.1:47899 DIVISIT_PAIR_CODE=123456 flutter test test/server_interop_test.dart
import 'dart:io';

import 'package:divisit/data/media_store.dart';
import 'package:divisit/seed/demo.dart';
import 'package:divisit/services/sync/sync_client.dart';
import 'package:divisit/services/sync/sync_crypto.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  final url = Platform.environment['DIVISIT_SERVER_URL'];
  final code = Platform.environment['DIVISIT_PAIR_CODE'];
  test('Dart client syncs with FastAPI server', () async {
    final tmp = Directory.systemTemp.createTempSync('divisit_interop');
    final repo = memoryRepo('interop-pc');
    final media = MediaStore(repo.db, tmp);
    await media.init();
    final visit = await DemoSeeder(repo, media).seed();
    await DemoSeeder(repo, media).fieldWork(visit, deviceLabel: 'PC');
    final client = SyncClient(repo: repo, media: media, keys: MemoryKeyStore(), deviceId: 'interop-pc', deviceName: 'PC interop');
    final peer = await client.pair(url!, code!);
    final s = await client.sync(peer);
    expect(s.errors, isEmpty);
    expect(s.pushed, greaterThan(100));
    expect(s.filesUp, 1);
    expect(await repo.pendingCount(), 0);

    // Second appareil : récupère tout depuis le serveur (sans appairage, on réutilise la clé).
    final repo2 = memoryRepo('interop-pc');
    final media2 = MediaStore(repo2.db, Directory('${tmp.path}/2'));
    await media2.init();
    final keys = MemoryKeyStore();
    final client2 = SyncClient(repo: repo2, media: media2, keys: keys, deviceId: 'interop-pc', deviceName: 'PC interop');
    // réutilise la clé du premier client (même identifiant d'appareil)
    // ignore: invalid_use_of_protected_member
    await keys.write('peer:${peer.id}', (await (client.keys).read('peer:${peer.id}'))!);
    await repo2.db.into(repo2.db.syncPeers).insert(peer);
    final s2 = await client2.sync(peer);
    expect(s2.pulled, s.pushed);
    expect(s2.filesDown, 1);
    expect(await repo2.count('anomaly'), 1);
    client.close();
    client2.close();
    tmp.deleteSync(recursive: true);
  }, skip: url == null || code == null ? 'DIVISIT_SERVER_URL / DIVISIT_PAIR_CODE non définis' : null);
}

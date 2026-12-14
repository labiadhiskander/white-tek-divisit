import 'dart:io';

import 'package:divisit/data/media_store.dart';
import 'package:divisit/seed/demo.dart';
import 'package:divisit/services/sync/sync_client.dart';
import 'package:divisit/services/sync/sync_crypto.dart';
import 'package:divisit/services/sync/sync_host.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  test('crypto: seal/open with AAD, tamper detection', () async {
    final key = SyncCrypto.randomBytes(32);
    final aad = SyncCrypto.aad('req', '/x', 'dev', 1);
    final sealed = await SyncCrypto.seal(key, [1, 2, 3], aad);
    expect(await SyncCrypto.open(key, sealed, aad), [1, 2, 3]);
    sealed[13] ^= 1;
    expect(() => SyncCrypto.open(key, sealed, aad), throwsA(anything));
    expect(isPrivateHost('192.168.1.10'), isTrue);
    expect(isPrivateHost('8.8.8.8'), isFalse);
  });

  test('LAN pairing + bidirectional sync with files over HTTP', () async {
    final tmp = Directory.systemTemp.createTempSync('divisit_sync');
    final pcRepo = memoryRepo('pc');
    final pcMedia = MediaStore(pcRepo.db, Directory('${tmp.path}/pc'));
    await pcMedia.init();
    final host = SyncHost(repo: pcRepo, media: pcMedia, keys: MemoryKeyStore(), hostId: 'host-pc', hostName: 'PC bureau');
    final port = await host.start(port: 0, address: InternetAddress.loopbackIPv4);
    final url = 'http://127.0.0.1:$port';

    // PC : client + projet + visite (étapes 1 à 3)
    final demo = DemoSeeder(pcRepo, pcMedia);
    final visit = await demo.seed();

    // iPad : appairage par code
    final ipadRepo = memoryRepo('ipad');
    final ipadMedia = MediaStore(ipadRepo.db, Directory('${tmp.path}/ipad'));
    await ipadMedia.init();
    final ipad = SyncClient(repo: ipadRepo, media: ipadMedia, keys: MemoryKeyStore(), deviceId: 'ipad', deviceName: 'iPad');
    // mauvais code refusé
    var w = await host.openPairing();
    await expectLater(ipad.pair(url, '000000'), throwsA(isA<SyncException>()));
    w = await host.openPairing();
    final peer = await ipad.pair(url, w.code, expectedHostPubB64: null);
    expect(host.pairing, isNull, reason: 'code à usage unique');

    // étape 4 : synchronisation vers l'iPad
    final s1 = await ipad.sync(peer);
    expect(s1.pulled, greaterThan(100));
    expect(await ipadRepo.count('visit'), 1);

    // étapes 5-13 hors ligne sur iPad (base locale uniquement)
    final ipadVisit = (await ipadRepo.get(visit.id))!;
    await DemoSeeder(ipadRepo, ipadMedia).fieldWork(ipadVisit);

    // iPhone : caméra complémentaire (rôle camera)
    final phoneRepo = memoryRepo('iphone');
    final phoneMedia = MediaStore(phoneRepo.db, Directory('${tmp.path}/iphone'));
    await phoneMedia.init();
    final phone = SyncClient(repo: phoneRepo, media: phoneMedia, keys: MemoryKeyStore(), deviceId: 'iphone', deviceName: 'iPhone');
    w = await host.openPairing(role: 'camera');
    final phonePeer = await phone.pair(url, w.code);
    await phone.sync(phonePeer);
    final sha = await phoneMedia.put(DemoSeeder.demoImage('iPhone'), 'iphone.jpg');
    final room = (await phoneRepo.list(type: 'room', projectId: visit.projectId)).firstWhere((r) => r.title == 'Local télécom');
    await phoneRepo.create('photo', {'sha': sha, 'fileName': 'iphone.jpg', 'number': 'P900', 'caption': 'Photo iPhone', 'includeInReport': true},
        visitId: visit.id, projectId: visit.projectId, roomId: room.id, lotCode: 'L09');
    // une modification interdite au rôle caméra
    await phoneRepo.update(visit.id, set: {'summary': 'forbidden'});
    final ps = await phone.sync((await phoneRepo.db.select(phoneRepo.db.syncPeers).get()).single);
    expect(ps.pushed, 1);
    expect(ps.errors.length, 1);
    expect(ps.filesUp, 1);

    // étape 18 : retour au bureau, synchronisation iPad -> PC
    final s2 = await ipad.sync((await ipadRepo.db.select(ipadRepo.db.syncPeers).get()).single);
    expect(s2.pushed, greaterThan(3));
    expect(s2.filesUp, 1);
    expect(s2.conflicts, 0);
    expect(s2.filesDown, 1, reason: 'photo iPhone récupérée sur l\'iPad');
    expect(await ipadMedia.has(sha), isTrue);
    expect(await pcRepo.count('anomaly'), 1);
    expect(await pcRepo.count('photo'), 2);
    expect(await pcRepo.count('measurement'), 1);

    // aucun doublon après re-synchronisation
    final s3 = await ipad.sync((await ipadRepo.db.select(ipadRepo.db.syncPeers).get()).single);
    expect(s3.pushed, 0);
    expect(await pcRepo.count('photo'), 2);
    expect(await ipadRepo.count('photo'), 2);
    expect(s3.filesDown, 0);

    // conflit : modification simultanée PC / iPad
    await pcRepo.update(visit.id, set: {'conclusion': 'Conclusion PC'});
    await ipadRepo.update(visit.id, set: {'conclusion': 'Conclusion iPad'});
    final s4 = await ipad.sync((await ipadRepo.db.select(ipadRepo.db.syncPeers).get()).single);
    expect(s4.conflicts, 1);
    expect((await pcRepo.get(visit.id))!.s('conclusion'), 'Conclusion PC', reason: 'pas d\'écrasement silencieux');

    // révocation
    await host.revoke('ipad');
    await expectLater(ipad.sync((await ipadRepo.db.select(ipadRepo.db.syncPeers).get()).single), throwsA(isA<SyncException>()));

    // refus d'adresse publique en mode LAN
    await expectLater(ipad.pair('http://8.8.8.8:47820', '123456'), throwsA(isA<SyncException>()));

    await host.stop();
    ipad.close();
    phone.close();
    tmp.deleteSync(recursive: true);
  }, timeout: const Timeout(Duration(minutes: 3)));
}

// Test d'interopérabilité « compte en ligne » : application (Dart) ⇄ serveur réel
// (module PHP pour OVH ou serveur Python), connexion par identifiant + mot de passe.
//   DIVISIT_ACCOUNT_URL=http://127.0.0.1:8080/divisit DIVISIT_ACCOUNT_USER=chef DIVISIT_ACCOUNT_PASSWORD=… \
//   flutter test test/account_interop_test.dart
import 'dart:io';

import 'package:divisit/data/media_store.dart';
import 'package:divisit/seed/demo.dart';
import 'package:divisit/services/account/account_service.dart';
import 'package:divisit/services/security/security_service.dart';
import 'package:divisit/services/sync/sync_client.dart';
import 'package:divisit/services/sync/sync_crypto.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  final url = Platform.environment['DIVISIT_ACCOUNT_URL'];
  final user = Platform.environment['DIVISIT_ACCOUNT_USER'];
  final pw = Platform.environment['DIVISIT_ACCOUNT_PASSWORD'];
  test('tablette (web) → serveur → PC, connexion par compte', () async {
    final tmp = Directory.systemTemp.createTempSync('divisit_account');
    // « Tablette » : crée la visite de démonstration et ses constats.
    final repo = memoryRepo('tablette-1');
    final media = MediaStore(repo.db, tmp);
    await media.init();
    final visit = await DemoSeeder(repo, media).seed();
    await DemoSeeder(repo, media).fieldWork(visit, deviceLabel: 'iPad');
    final client = SyncClient(repo: repo, media: media, keys: MemoryKeyStore(), deviceId: 'tablette-1', deviceName: 'iPad (web)', allowRemote: true);
    final acc = AccountService(repo: repo, client: client, security: SecurityService(repo), keys: client.keys);
    await acc.signIn(url!, user!, pw!, session: true);
    expect(acc.user.value?['username'], user);
    final s = await acc.syncNow();
    expect(s, isNotNull, reason: acc.status.value);
    expect(s!.errors, isEmpty);
    expect(s.pushed, greaterThan(100));
    expect(s.filesUp, 1);

    // Mauvais mot de passe : refus explicite.
    final other = SyncClient(repo: memoryRepo('pc-1'), media: media, keys: MemoryKeyStore(), deviceId: 'pc-x', deviceName: 'PC', allowRemote: true);
    expect(() => other.login(url, user, 'mauvais-mot-de-passe'), throwsA(isA<SyncException>()));

    // « PC » : se connecte avec le même compte et récupère tout.
    final repo2 = memoryRepo('pc-1');
    final media2 = MediaStore(repo2.db, Directory('${tmp.path}/pc'));
    await media2.init();
    final client2 = SyncClient(repo: repo2, media: media2, keys: MemoryKeyStore(), deviceId: 'pc-1', deviceName: 'PC bureau', allowRemote: true);
    // Sur le PC, l'utilisateur est déjà déverrouillé par son code PIN local.
    final acc2 = AccountService(repo: repo2, client: client2, security: SecurityService(repo2)..locked.value = false, keys: client2.keys);
    await acc2.signIn(url, user, pw, session: false);
    final s2 = await acc2.syncNow();
    expect(s2!.errors, isEmpty);
    expect(s2.pulled, s.pushed);
    expect(s2.filesDown, 1);
    expect(await repo2.count('anomaly'), 1);
    expect(await repo2.count('visit'), 1);

    // Administration des comptes depuis l'application.
    final users = await acc.users();
    expect(users.any((u) => u['username'] == user), isTrue);
    client.close();
    client2.close();
    other.close();
    tmp.deleteSync(recursive: true);
  }, skip: url == null ? 'DIVISIT_ACCOUNT_URL non défini' : null, timeout: const Timeout(Duration(minutes: 3)));
}

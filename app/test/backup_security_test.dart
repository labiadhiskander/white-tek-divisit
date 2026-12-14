import 'dart:io';

import 'package:divisit/data/media_store.dart';
import 'package:divisit/seed/demo.dart';
import 'package:divisit/services/backup/backup_service.dart';
import 'package:divisit/services/security/security_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  test('encrypted backup, verify, wrong password, project restore, tamper detection', () async {
    final tmp = Directory.systemTemp.createTempSync('divisit_bk');
    final repo = memoryRepo('pc');
    final media = MediaStore(repo.db, Directory('${tmp.path}/media'));
    await media.init();
    final visit = await DemoSeeder(repo, media).seed();
    await DemoSeeder(repo, media).fieldWork(visit);
    final bs = BackupService(repo, media, Directory('${tmp.path}/data'));
    final info = await bs.create(Directory('${tmp.path}/usb'), password: 'S3cret-pass');
    expect(info.encrypted, isTrue);
    expect(info.files, 1);
    expect((await bs.history()).length, 1);
    final v = await bs.verify(info.path, password: 'S3cret-pass');
    expect(v.ok, isTrue, reason: v.errors.join());
    await expectLater(bs.verify(info.path, password: 'wrong'), throwsA(isA<FormatException>()));
    // le contenu n'apparaît pas en clair
    final raw = File(info.path).readAsBytesSync();
    expect(String.fromCharCodes(raw).contains('DC-2027-001'), isFalse);

    final projects = await bs.projectsIn(info.path, password: 'S3cret-pass');
    expect(projects.single.$2, contains('DC-2027-001'));

    // restauration du projet dans une base vierge
    final repo2 = memoryRepo('pc2');
    final media2 = MediaStore(repo2.db, Directory('${tmp.path}/media2'));
    await media2.init();
    final bs2 = BackupService(repo2, media2, Directory('${tmp.path}/data2'));
    final rep = await bs2.restoreProject(info.path, projects.single.$1, password: 'S3cret-pass');
    expect(rep.conflicts, 0);
    expect(await repo2.count('anomaly'), 1);
    expect(rep.files, 1);

    // sauvegarde non chiffrée + restauration complète préparée puis appliquée
    final plain = await bs.create(Directory('${tmp.path}/usb'));
    await bs.stageFullRestore(plain.path);
    final dbFile = File('${tmp.path}/data/divisit.db')..writeAsStringSync('old');
    expect(await BackupService.applyPendingRestore(Directory('${tmp.path}/data'), dbFile), isTrue);
    expect(dbFile.readAsBytesSync().sublist(0, 6), 'SQLite'.codeUnits);

    // altération détectée
    final bytes = File(info.path).readAsBytesSync();
    bytes[bytes.length ~/ 2] ^= 0xFF;
    final bad = File('${tmp.path}/bad.dvbak')..writeAsBytesSync(bytes);
    var detected = false;
    try {
      final r = await bs.verify(bad.path, password: 'S3cret-pass');
      detected = !r.ok;
    } catch (_) {
      detected = true;
    }
    expect(detected, isTrue);
    tmp.deleteSync(recursive: true);
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('users, PIN policy, lockout, permissions', () async {
    final repo = memoryRepo('pc');
    final sec = SecurityService(repo);
    expect(SecurityService.validatePin('123456'), isNotNull);
    expect(SecurityService.validatePin('111111'), isNotNull);
    final admin = await sec.createUser('Admin Test', 'admin', '482913');
    final reader = await sec.createUser('Lecteur', 'lecteur', '739104');
    expect((await sec.loginWithPin(admin.id, '000000')).ok, isFalse);
    expect((await sec.loginWithPin(admin.id, '482913')).ok, isTrue);
    expect(sec.can(Perm.admin), isTrue);
    await sec.logout();
    expect((await sec.loginWithPin(reader.id, '739104')).ok, isTrue);
    expect(sec.can(Perm.edit), isFalse);
    expect(sec.can(Perm.view), isTrue);
    for (var i = 0; i < 5; i++) {
      await sec.loginWithPin(reader.id, '000001');
    }
    final r = await sec.loginWithPin(reader.id, '739104');
    expect(r.ok, isFalse, reason: 'verrouillage temporaire après 5 échecs');
  });
}

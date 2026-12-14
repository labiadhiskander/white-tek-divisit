import 'dart:io';

import 'package:divisit/data/db.dart';
import 'package:divisit/data/media_store.dart';
import 'package:divisit/data/repository.dart';
import 'package:divisit/seed/demo.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('durée du scénario de démonstration sur base fichier (WAL)', () async {
    final dir = Directory.systemTemp.createTempSync('dvperf');
    final db = AppDatabase(NativeDatabase.createInBackground(File('${dir.path}/t.db'), setup: (r) {
      r.execute('PRAGMA journal_mode = WAL');
      r.execute('PRAGMA synchronous = NORMAL');
    }));
    final repo = EntityRepository(db, deviceId: 'perf');
    final media = MediaStore(db, Directory('${dir.path}/m'));
    await media.init();
    final sw = Stopwatch()..start();
    final seeder = DemoSeeder(repo, media);
    final v = await seeder.seed();
    final t1 = sw.elapsedMilliseconds;
    await seeder.fieldWork(v);
    // ignore: avoid_print
    print('seed=${t1}ms fieldWork=${sw.elapsedMilliseconds - t1}ms entities=${await repo.maxSeq()}');
    await db.close();
  });
}

import 'package:divisit/data/repository.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  test('create, update, history, soft delete', () async {
    final repo = memoryRepo('dev-A');
    final c = await repo.create('client', {'name': 'Client fictif'});
    expect(c.version, 1);
    expect(c.title, 'Client fictif');
    final u = await repo.update(c.id, set: {'name': 'Client fictif SA'});
    expect(u.version, 2);
    expect(u.title, 'Client fictif SA');
    final same = await repo.update(c.id, set: {'name': 'Client fictif SA'});
    expect(same.version, 2, reason: 'no-op update must not bump the version');
    expect((await repo.history(c.id)).length, 2);
    final p = await repo.create('project', {'reference': 'DC-1', 'title': 'P'}, parentId: c.id);
    await repo.softDelete(c.id);
    expect((await repo.get(p.id))!.deleted, isTrue, reason: 'cascade');
    expect(await repo.count('client'), 0);
    await repo.restore(c.id);
    expect(await repo.count('client'), 1);
    await repo.db.close();
  });

  test('push/pull between two repositories with conflict detection', () async {
    final hub = memoryRepo('hub');
    final ipad = memoryRepo('ipad');
    final e = await ipad.create('room', {'name': 'Local télécom'});
    // push
    for (final p in await ipad.pendingChanges()) {
      final (v, conflict) = await hub.acceptPush(p.toSync(), p.syncedVersion);
      expect(conflict, isNull);
      await ipad.markSynced(p.id, p.version, v!);
    }
    expect(await ipad.pendingCount(), 0);
    expect((await hub.get(e.id))!.title, 'Local télécom');

    // concurrent edits
    await hub.update(e.id, set: {'name': 'Local télécom (hub)'});
    await ipad.update(e.id, set: {'name': 'Local télécom (ipad)'});
    final pending = (await ipad.pendingChanges()).single;
    final (v, conflict) = await hub.acceptPush(pending.toSync(), pending.syncedVersion);
    expect(v, isNull);
    expect(conflict, isNotNull);
    await ipad.recordConflict(pending, (await hub.get(e.id))!);
    expect((await ipad.get(e.id))!.syncState, 'conflict');
    final conflicts = await ipad.watchConflicts().first;
    expect(conflicts.length, 1);
    // resolve keeping local
    await ipad.resolveConflict(conflicts.single, (await ipad.get(e.id))!.toSync(), 'local');
    final again = (await ipad.pendingChanges()).single;
    final (v2, c2) = await hub.acceptPush(again.toSync(), again.syncedVersion);
    expect(c2, isNull);
    await ipad.markSynced(again.id, again.version, v2!);
    expect((await hub.get(e.id))!.title, 'Local télécom (ipad)');

    // pull applies remote change
    await hub.update(e.id, set: {'area': 12.5});
    final changes = await hub.changesSince(0);
    for (final ch in changes) {
      await ipad.applyRemote(ch.toSync());
    }
    expect((await ipad.get(e.id))!.d('area'), 12.5);
    expect((await ipad.get(e.id))!.syncState, 'synced');
    await hub.db.close();
    await ipad.db.close();
  });
}

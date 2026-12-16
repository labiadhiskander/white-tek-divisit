import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:uuid/uuid.dart';

import '../domain/schema.dart';
import 'db.dart';
import 'entity.dart';

const _uuid = Uuid();
String newId() => _uuid.v4();
int nowMs() => DateTime.now().toUtc().millisecondsSinceEpoch;

/// Résultat de l'application d'une modification provenant d'un autre appareil.
enum ApplyResult { applied, unchanged, conflict, stale }

/// Dépôt central : toutes les écritures passent ici (versions, historique,
/// journal, compteur de séquence pour la synchronisation).
class EntityRepository {
  final AppDatabase db;
  String deviceId;
  String Function() currentUser;

  /// Incrémenté après chaque synchronisation : les écrans non réactifs
  /// (tableau de bord) se rechargent.
  final revision = ValueNotifier<int>(0);

  EntityRepository(this.db, {required this.deviceId, String Function()? currentUser})
      : currentUser = currentUser ?? (() => '');

  // ------------------------------------------------------------------ lecture
  Future<Entity?> get(String id) async {
    final r = await (db.select(db.entities)..where((t) => t.id.equals(id))).getSingleOrNull();
    return r == null ? null : Entity.fromRow(r);
  }

  Stream<Entity?> watch(String id) =>
      (db.select(db.entities)..where((t) => t.id.equals(id)))
          .watchSingleOrNull()
          .map((r) => r == null ? null : Entity.fromRow(r));

  SimpleSelectStatement<$EntitiesTable, EntityRow> _query({
    String? type,
    Iterable<String>? types,
    String? parentId,
    String? projectId,
    String? visitId,
    String? roomId,
    String? lotCode,
    bool includeDeleted = false,
  }) {
    final q = db.select(db.entities);
    q.where((t) {
      Expression<bool> e = const Constant(true);
      if (type != null) e = e & t.type.equals(type);
      if (types != null) e = e & t.type.isIn(types);
      if (parentId != null) e = e & t.parentId.equals(parentId);
      if (projectId != null) e = e & t.projectId.equals(projectId);
      if (visitId != null) e = e & t.visitId.equals(visitId);
      if (roomId != null) e = e & t.roomId.equals(roomId);
      if (lotCode != null) e = e & t.lotCode.equals(lotCode);
      if (!includeDeleted) e = e & t.deleted.equals(false);
      return e;
    });
    q.orderBy([(t) => OrderingTerm.asc(t.sortOrder), (t) => OrderingTerm.asc(t.createdAt)]);
    return q;
  }

  Future<List<Entity>> list({
    String? type,
    Iterable<String>? types,
    String? parentId,
    String? projectId,
    String? visitId,
    String? roomId,
    String? lotCode,
    bool includeDeleted = false,
  }) async =>
      (await _query(
        type: type,
        types: types,
        parentId: parentId,
        projectId: projectId,
        visitId: visitId,
        roomId: roomId,
        lotCode: lotCode,
        includeDeleted: includeDeleted,
      ).get())
          .map(Entity.fromRow)
          .toList();

  Stream<List<Entity>> watchList({
    String? type,
    Iterable<String>? types,
    String? parentId,
    String? projectId,
    String? visitId,
    String? roomId,
    String? lotCode,
    bool includeDeleted = false,
  }) =>
      _query(
        type: type,
        types: types,
        parentId: parentId,
        projectId: projectId,
        visitId: visitId,
        roomId: roomId,
        lotCode: lotCode,
        includeDeleted: includeDeleted,
      ).watch().map((rows) => rows.map(Entity.fromRow).toList());

  Future<int> count(String type, {String? where, List<Object?> args = const []}) async {
    final sql = 'SELECT COUNT(*) AS c FROM entities WHERE type = ? AND deleted = 0${where == null ? '' : ' AND ($where)'}';
    final r = await db.customSelect(sql, variables: [Variable(type), ...args.map(_var)]).getSingle();
    return r.read<int>('c');
  }

  Variable _var(Object? o) {
    if (o is int) return Variable<int>(o);
    if (o is double) return Variable<double>(o);
    if (o is bool) return Variable<bool>(o);
    return Variable<String>(o?.toString());
  }

  /// Recherche globale plein texte (titre, référence, contenu JSON).
  Future<List<Entity>> search(String text, {int limit = 80}) async {
    final like = '%${text.replaceAll('%', '').replaceAll('_', '')}%';
    final rows = await db.customSelect(
      'SELECT * FROM entities WHERE deleted = 0 AND (title LIKE ? OR ref LIKE ? OR data LIKE ?) '
      'ORDER BY updated_at DESC LIMIT ?',
      variables: [Variable(like), Variable(like), Variable(like), Variable(limit)],
      readsFrom: {db.entities},
    ).get();
    return rows.map((r) => Entity.fromRow(db.entities.map(r.data))).toList();
  }

  Future<List<Entity>> recent({int limit = 12}) async {
    final q = db.select(db.entities)
      ..where((t) => t.deleted.equals(false) & t.type.isNotIn(const ['phrase', 'lot_def', 'room_type', 'standard', 'checklist', 'visit_template', 'instrument', 'capture_target']))
      ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)])
      ..limit(limit);
    return (await q.get()).map(Entity.fromRow).toList();
  }

  // ---------------------------------------------------------------- écriture
  Future<int> _nextSeq() async {
    final r = await db.customSelect('SELECT COALESCE(MAX(seq), 0) + 1 AS s FROM entities').getSingle();
    return r.read<int>('s');
  }

  Map<String, String> _indexed(String type, Map<String, dynamic> data) {
    final def = schema[type];
    String pick(String? k) {
      if (k == null) return '';
      final v = data[k];
      return v == null ? '' : v.toString();
    }

    if (def == null) {
      return {'title': (data['title'] ?? data['name'] ?? '').toString(), 'ref': '', 'status': '', 'criticality': ''};
    }
    var title = pick(def.titleKey);
    if (title.length > 240) title = '${title.substring(0, 237)}...';
    return {
      'title': title,
      'ref': pick(def.refKey),
      'status': pick(def.statusKey),
      'criticality': pick(def.criticalityKey),
    };
  }

  Future<Entity> create(
    String type,
    Map<String, dynamic> data, {
    String? id,
    String? parentId,
    String? projectId,
    String? visitId,
    String? roomId,
    String? lotCode,
    int? sortOrder,
    bool audit = true,
  }) async {
    return db.transaction(() async {
      final now = nowMs();
      final idx = _indexed(type, data);
      final e = Entity(
        id: id ?? newId(),
        type: type,
        parentId: parentId,
        projectId: projectId,
        visitId: visitId,
        roomId: roomId,
        lotCode: lotCode,
        ref: idx['ref']!,
        title: idx['title']!,
        status: idx['status']!,
        criticality: idx['criticality']!,
        sortOrder: sortOrder ?? now ~/ 1000,
        data: data,
        createdAt: now,
        updatedAt: now,
        createdBy: currentUser(),
        deviceId: deviceId,
        version: 1,
        syncedVersion: 0,
        syncState: 'pending',
        seq: await _nextSeq(),
      );
      await db.into(db.entities).insert(_companion(e));
      await _snapshot(e, 'local');
      if (audit) await log('create', type, e.id, e.title);
      return e;
    });
  }

  /// Met à jour les champs métier (fusion) et/ou les colonnes de rattachement.
  Future<Entity> update(
    String id, {
    Map<String, dynamic>? set,
    Iterable<String> remove = const [],
    String? parentId,
    String? roomId,
    String? lotCode,
    String? visitId,
    String? projectId,
    int? sortOrder,
    bool audit = true,
  }) async {
    return db.transaction(() async {
      final cur = await get(id);
      if (cur == null) throw StateError('Entity $id not found');
      final data = Map<String, dynamic>.from(cur.data);
      if (set != null) data.addAll(set);
      for (final k in remove) {
        data.remove(k);
      }
      final idx = _indexed(cur.type, data);
      final e = Entity(
        id: cur.id,
        type: cur.type,
        parentId: parentId ?? cur.parentId,
        projectId: projectId ?? cur.projectId,
        visitId: visitId ?? cur.visitId,
        roomId: roomId ?? cur.roomId,
        lotCode: lotCode ?? cur.lotCode,
        ref: idx['ref']!,
        title: idx['title']!,
        status: idx['status']!,
        criticality: idx['criticality']!,
        sortOrder: sortOrder ?? cur.sortOrder,
        data: data,
        createdAt: cur.createdAt,
        updatedAt: nowMs(),
        createdBy: cur.createdBy,
        deviceId: deviceId,
        version: cur.version + 1,
        syncedVersion: cur.syncedVersion,
        syncState: cur.syncState == 'conflict' ? 'conflict' : 'pending',
        seq: await _nextSeq(),
        deleted: cur.deleted,
      );
      if (e.contentFingerprint() == cur.contentFingerprint()) return cur;
      await db.into(db.entities).insertOnConflictUpdate(_companion(e));
      await _snapshot(e, 'local');
      if (audit) await log('update', cur.type, id, set?.keys.join(', ') ?? '');
      return e;
    });
  }

  Future<void> softDelete(String id, {bool cascade = true}) async {
    await db.transaction(() async {
      final e = await get(id);
      if (e == null) return;
      await _setDeleted(e, true);
      if (cascade) {
        final children = await (db.select(db.entities)..where((t) => t.parentId.equals(id) & t.deleted.equals(false))).get();
        for (final c in children) {
          await softDelete(c.id, cascade: true);
        }
      }
      await log('delete', e.type, id, e.title);
    });
  }

  Future<void> restore(String id) async {
    final e = await get(id);
    if (e == null) return;
    await _setDeleted(e, false);
    await log('restore', e.type, id, e.title);
  }

  Future<void> _setDeleted(Entity cur, bool deleted) async {
    final e = Entity.fromSync(cur.toSync()..['deleted'] = deleted..['version'] = cur.version + 1..['updated_at'] = nowMs()..['device_id'] = deviceId,
        syncedVersion: cur.syncedVersion, syncState: 'pending', seq: await _nextSeq());
    await db.into(db.entities).insertOnConflictUpdate(_companion(e));
    await _snapshot(e, 'local');
  }

  /// Purge définitive (administrateur) des éléments supprimés.
  Future<int> purgeDeleted() async {
    final n = await (db.delete(db.entities)..where((t) => t.deleted.equals(true) & t.syncState.equals('synced'))).go();
    await log('purge', '', '', '$n');
    return n;
  }

  Future<Entity> duplicate(String id, {Map<String, dynamic>? overrides, String? parentId, bool deep = false, String? visitId, String? projectId}) async {
    final src = await get(id);
    if (src == null) throw StateError('not found');
    final data = Map<String, dynamic>.from(src.data)..addAll(overrides ?? {});
    final copy = await create(src.type, data,
        parentId: parentId ?? src.parentId,
        projectId: projectId ?? src.projectId,
        visitId: visitId ?? src.visitId,
        roomId: src.roomId,
        lotCode: src.lotCode);
    if (deep) {
      for (final c in await list(parentId: id)) {
        await duplicate(c.id, parentId: copy.id, deep: true, visitId: src.type == 'visit' ? copy.id : null);
      }
    }
    return copy;
  }

  Future<void> _snapshot(Entity e, String origin) async {
    await db.into(db.entityVersions).insert(EntityVersionsCompanion.insert(
          entityId: e.id,
          version: e.version,
          snapshot: jsonEncode(e.toSync()),
          savedAt: nowMs(),
          deviceId: e.deviceId,
          origin: Value(origin),
        ));
  }

  Future<List<EntityVersionRow>> history(String id) =>
      (db.select(db.entityVersions)..where((t) => t.entityId.equals(id))..orderBy([(t) => OrderingTerm.desc(t.id)])).get();

  Future<void> log(String action, String type, String id, String details) async {
    await db.into(db.auditLog).insert(AuditLogCompanion.insert(
          ts: nowMs(),
          userName: Value(currentUser()),
          action: action,
          entityType: Value(type),
          entityId: Value(id),
          details: Value(details.length > 500 ? details.substring(0, 500) : details),
        ));
  }

  EntitiesCompanion _companion(Entity e) => EntitiesCompanion(
        id: Value(e.id),
        type: Value(e.type),
        parentId: Value(e.parentId),
        projectId: Value(e.projectId),
        visitId: Value(e.visitId),
        roomId: Value(e.roomId),
        lotCode: Value(e.lotCode),
        ref: Value(e.ref),
        title: Value(e.title),
        status: Value(e.status),
        criticality: Value(e.criticality),
        sortOrder: Value(e.sortOrder),
        data: Value(jsonEncode(e.data)),
        createdAt: Value(e.createdAt),
        updatedAt: Value(e.updatedAt),
        createdBy: Value(e.createdBy),
        deviceId: Value(e.deviceId),
        version: Value(e.version),
        syncedVersion: Value(e.syncedVersion),
        syncState: Value(e.syncState),
        seq: Value(e.seq),
        deleted: Value(e.deleted),
      );

  // -------------------------------------------------------------- numérotation
  /// Numéro séquentiel « PREFIX-001 » dans un périmètre (visite ou projet).
  Future<String> nextNumber(String type, String prefix, {String? visitId, String? projectId, int width = 3}) async {
    final where = StringBuffer('type = ?');
    final vars = <Variable>[Variable(type)];
    if (visitId != null) {
      where.write(' AND visit_id = ?');
      vars.add(Variable(visitId));
    }
    if (projectId != null) {
      where.write(' AND project_id = ?');
      vars.add(Variable(projectId));
    }
    final r = await db.customSelect('SELECT COUNT(*) AS c FROM entities WHERE $where', variables: vars).getSingle();
    final n = r.read<int>('c') + 1;
    return '$prefix${n.toString().padLeft(width, '0')}';
  }

  // ---------------------------------------------------------- synchronisation
  Future<List<Entity>> pendingChanges({int limit = 200}) async {
    final q = db.select(db.entities)
      ..where((t) => t.syncState.equals('pending'))
      ..orderBy([(t) => OrderingTerm.asc(t.seq)])
      ..limit(limit);
    return (await q.get()).map(Entity.fromRow).toList();
  }

  Future<int> pendingCount() async {
    final r = await db.customSelect("SELECT COUNT(*) AS c FROM entities WHERE sync_state = 'pending'").getSingle();
    return r.read<int>('c');
  }

  Future<List<Entity>> changesSince(int seq, {int limit = 200}) async {
    final q = db.select(db.entities)
      ..where((t) => t.seq.isBiggerThanValue(seq))
      ..orderBy([(t) => OrderingTerm.asc(t.seq)])
      ..limit(limit);
    return (await q.get()).map(Entity.fromRow).toList();
  }

  Future<int> maxSeq() async {
    final r = await db.customSelect('SELECT COALESCE(MAX(seq), 0) AS s FROM entities').getSingle();
    return r.read<int>('s');
  }

  /// Le hub a accepté notre version : elle devient la version de référence.
  /// [sentVersion] : version envoyée ; [acceptedVersion] : version retenue par le hub.
  /// Si l'enregistrement a été modifié localement depuis l'envoi, il reste « pending ».
  Future<void> markSynced(String id, int sentVersion, int acceptedVersion) async {
    await (db.update(db.entities)..where((t) => t.id.equals(id) & t.version.equals(sentVersion)))
        .write(EntitiesCompanion(
            version: Value(acceptedVersion),
            syncedVersion: Value(acceptedVersion),
            syncState: const Value('synced')));
    await (db.update(db.entities)..where((t) => t.id.equals(id) & t.version.isBiggerThanValue(sentVersion)))
        .write(EntitiesCompanion(syncedVersion: Value(acceptedVersion)));
  }

  /// Côté client : applique une ligne reçue d'un hub (pull).
  Future<ApplyResult> applyRemote(Map<String, dynamic> row, {String peer = ''}) async {
    return db.transaction(() async {
      final remote = Entity.fromSync(row);
      final local = await get(remote.id);
      if (local == null) {
        final e = Entity.fromSync(row, syncedVersion: remote.version, syncState: 'synced', seq: await _nextSeq());
        await db.into(db.entities).insert(_companion(e));
        await _snapshot(e, 'remote');
        return ApplyResult.applied;
      }
      if (local.syncState == 'synced' || local.syncState == '') {
        if (remote.contentFingerprint() == local.contentFingerprint()) {
          if (remote.version > local.version) {
            await (db.update(db.entities)..where((t) => t.id.equals(local.id)))
                .write(EntitiesCompanion(version: Value(remote.version), syncedVersion: Value(remote.version)));
          }
          return ApplyResult.unchanged;
        }
        if (remote.version < local.syncedVersion) return ApplyResult.stale;
        final e = Entity.fromSync(row, syncedVersion: remote.version, syncState: 'synced', seq: await _nextSeq());
        await db.into(db.entities).insertOnConflictUpdate(_companion(e));
        await _snapshot(e, 'remote');
        return ApplyResult.applied;
      }
      // Conflit déjà enregistré pour cette version distante : rien de nouveau.
      if (local.syncState == 'conflict') {
        final known = await (db.select(db.conflicts)..where((t) => t.id.equals('${local.id}:${remote.version}'))).getSingleOrNull();
        if (known != null) return ApplyResult.unchanged;
      }
      // Modification locale en attente.
      if (remote.contentFingerprint() == local.contentFingerprint()) {
        await (db.update(db.entities)..where((t) => t.id.equals(local.id))).write(EntitiesCompanion(
            syncedVersion: Value(remote.version),
            version: Value(remote.version > local.version ? remote.version : local.version),
            syncState: const Value('synced')));
        return ApplyResult.unchanged;
      }
      if (remote.version <= local.syncedVersion) return ApplyResult.stale; // déjà connu
      await recordConflict(local, remote, peer: peer);
      return ApplyResult.conflict;
    });
  }

  /// Côté hôte : traite une ligne poussée par un client.
  /// Retourne `(versionAcceptée, null)` ou `(null, ligneHôte)` en cas de conflit.
  Future<(int?, Map<String, dynamic>?)> acceptPush(Map<String, dynamic> row, int baseVersion, {bool hasUpstream = false}) async {
    return db.transaction(() async {
      final incoming = Entity.fromSync(row);
      final cur = await get(incoming.id);
      if (cur != null && cur.contentFingerprint() == incoming.contentFingerprint()) {
        return (cur.version > incoming.version ? cur.version : incoming.version, null);
      }
      if (cur == null || cur.version == baseVersion) {
        final v = cur == null ? incoming.version : (incoming.version > cur.version ? incoming.version : cur.version + 1);
        final e = Entity.fromSync(Map<String, dynamic>.from(row)..['version'] = v,
            syncedVersion: hasUpstream ? (cur?.syncedVersion ?? 0) : v,
            syncState: hasUpstream ? 'pending' : 'synced',
            seq: await _nextSeq());
        await db.into(db.entities).insertOnConflictUpdate(_companion(e));
        await _snapshot(e, 'remote');
        return (v, null);
      }
      return (null, cur.toSync());
    });
  }

  Future<void> recordConflict(Entity local, Entity remote, {String peer = ''}) async {
    await db.into(db.conflicts).insertOnConflictUpdate(ConflictsCompanion.insert(
          id: '${local.id}:${remote.version}',
          entityId: local.id,
          entityType: local.type,
          localSnapshot: jsonEncode(local.toSync()),
          remoteSnapshot: jsonEncode(remote.toSync()),
          peer: Value(peer),
          detectedAt: nowMs(),
        ));
    await (db.update(db.entities)..where((t) => t.id.equals(local.id)))
        .write(const EntitiesCompanion(syncState: Value('conflict')));
    await _snapshot(remote, 'conflict');
    await log('conflict', local.type, local.id, 'peer=$peer remote_v=${remote.version}');
  }

  Stream<List<ConflictRow>> watchConflicts() =>
      (db.select(db.conflicts)..where((t) => t.resolved.equals(false))..orderBy([(t) => OrderingTerm.desc(t.detectedAt)])).watch();

  /// Résolution : [merged] = données retenues (local, distant ou fusion champ à champ).
  Future<void> resolveConflict(ConflictRow c, Map<String, dynamic> mergedSync, String resolution) async {
    await db.transaction(() async {
      final remote = Entity.fromSync(jsonDecode(c.remoteSnapshot) as Map<String, dynamic>);
      final local = await get(c.entityId);
      final base = remote.version > (local?.version ?? 0) ? remote.version : local!.version;
      final merged = Map<String, dynamic>.from(mergedSync);
      final idx = _indexed('${merged['type']}', Map<String, dynamic>.from(merged['data'] as Map? ?? {}));
      merged.addAll({'title': idx['title'], 'ref': idx['ref'], 'status': idx['status'], 'criticality': idx['criticality']});
      final e = Entity.fromSync(merged
            ..['version'] = base + 1
            ..['updated_at'] = nowMs()
            ..['device_id'] = deviceId,
          syncedVersion: remote.version,
          syncState: 'pending',
          seq: await _nextSeq());
      await db.into(db.entities).insertOnConflictUpdate(_companion(e));
      await _snapshot(e, 'resolution');
      await (db.update(db.conflicts)..where((t) => t.id.equals(c.id)))
          .write(ConflictsCompanion(resolved: const Value(true), resolution: Value(resolution)));
      await log('resolve_conflict', c.entityType, c.entityId, resolution);
    });
  }

  // -------------------------------------------------------------- paramètres
  Future<String?> setting(String key) async =>
      (await (db.select(db.settings)..where((t) => t.key.equals(key))).getSingleOrNull())?.value;

  Future<void> setSetting(String key, String value) =>
      db.into(db.settings).insertOnConflictUpdate(SettingsCompanion.insert(key: key, value: value));
}

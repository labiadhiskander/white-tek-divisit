import '../data/entity.dart';
import '../data/repository.dart';
import '../domain/options.dart';
import '../seed/library.dart';

/// Règles métier des visites : numérotation, création depuis modèle / visite
/// précédente / checklist, génération des points de contrôle, progression.
class VisitService {
  final EntityRepository repo;
  VisitService(this.repo);

  // ------------------------------------------------------------ bibliothèques
  Future<void> seedLibraries() async {
    if (await repo.setting('seed_library_v1') == 'done') return;
    var order = 0;
    for (final l in lotSeeds) {
      await repo.create('lot_def', {'code': l.code, 'name': l.name, 'nameEn': l.nameEn, 'criterion': l.criterion, 'items': l.items},
          sortOrder: order++, audit: false, id: 'lot-${l.code}');
    }
    order = 0;
    for (final e in roomTypeSeeds.entries) {
      await repo.create('room_type', {'name': e.key, 'defaultLots': e.value}, sortOrder: order++, audit: false);
    }
    order = 0;
    for (final s in standardSeeds) {
      await repo.create('standard', {
        'code': s.code,
        'title': s.title,
        'scope': s.scope,
        'edition': '',
        'source': '',
        'note': 'Édition à préciser. Ne pas reproduire le texte de la norme.'
      }, sortOrder: order++, audit: false);
    }
    order = 0;
    for (final p in phraseSeeds) {
      await repo.create('phrase', {'text': p.fr, 'textEn': p.en, 'category': p.category, 'lot': p.lot}, sortOrder: order++, audit: false);
    }
    order = 0;
    for (final t in visitTemplateSeeds) {
      await repo.create('visit_template', {'name': t.name, 'visitType': t.visitType, 'rooms': t.rooms, 'lots': t.lots}, sortOrder: order++, audit: false);
    }
    await repo.create('checklist', {
      'name': 'Contrôle rapide — local télécom (exemple)',
      'description': 'Exemple de checklist personnalisée. À valider par un ingénieur compétent avant usage contractuel.',
      'items': [
        {'lot': 'L04', 'description': 'Repérage des baies et des câbles', 'criterion': 'Repérage présent et lisible', 'standardRef': '', 'unit': '', 'expected': '', 'criticality': 'mineure'},
        {'lot': 'L04', 'description': 'Séparation CFO/CFA', 'criterion': 'Cheminements distincts', 'standardRef': '', 'unit': '', 'expected': '', 'criticality': 'moderee'},
        {'lot': 'L09', 'description': 'Niveau d\'éclairement moyen', 'criterion': 'Mesure au luxmètre à hauteur de plan de travail', 'standardRef': 'NF EN 12464-1', 'unit': 'lux', 'expected': '', 'criticality': 'mineure'},
        {'lot': 'L05', 'description': 'Température ambiante', 'criterion': 'Relevé au thermomètre étalonné', 'standardRef': '', 'unit': '°C', 'expected': '', 'criticality': 'moderee'},
      ],
    }, audit: false);
    await repo.setSetting('seed_library_v1', 'done');
  }

  Future<List<Entity>> lots() => repo.list(type: 'lot_def');

  Future<Entity?> lotByCode(String code) async {
    for (final l in await lots()) {
      if (l.s('code') == code) return l;
    }
    return null;
  }

  // ------------------------------------------------------------------ visites
  Future<String> nextVisitNumber(Entity project) async {
    final ref = project.s('reference').isEmpty ? 'V' : project.s('reference');
    final n = await repo.count('visit', where: 'project_id = ?', args: [project.id]);
    return '$ref-V${(n + 1).toString().padLeft(2, '0')}';
  }

  Future<Entity> createVisit(Entity project, Map<String, dynamic> data,
      {Entity? template, Entity? fromVisit, Entity? checklist}) async {
    final number = await nextVisitNumber(project);
    final base = <String, dynamic>{
      'number': number,
      'status': 'planifiee',
      'date': DateTime.now().toIso8601String().substring(0, 10),
      'visitType': 'technique',
      'roomLots': <String, dynamic>{},
    };
    if (fromVisit != null) {
      for (final k in ['visitType', 'address', 'access', 'participants', 'companies', 'siteManager', 'objectives', 'scope', 'referenceDocs', 'constraints', 'safety', 'roomLots']) {
        if (fromVisit.data.containsKey(k)) base[k] = fromVisit.data[k];
      }
      base['previousVisitId'] = fromVisit.id;
    }
    if (template != null) {
      base['visitType'] = template.s('visitType').isEmpty ? base['visitType'] : template.s('visitType');
      if (template.s('objectives').isNotEmpty) base['objectives'] = template.s('objectives');
      if (template.s('scope').isNotEmpty) base['scope'] = template.s('scope');
      base['templateId'] = template.id;
    }
    base.addAll(data);
    base['number'] = number;
    final visit = await repo.create('visit', base, parentId: project.id, projectId: project.id);

    if (template != null) {
      await _applyTemplate(visit, project, template);
    }
    if (fromVisit != null) {
      final roomLots = Map<String, dynamic>.from(fromVisit.data['roomLots'] ?? {});
      for (final e in roomLots.entries) {
        for (final lot in List<String>.from(e.value as List)) {
          await generateCheckpoints(visit, e.key, lot);
        }
      }
      // Reprise des réserves non levées pour suivi.
    }
    if (checklist != null) {
      await applyChecklist(visit, checklist);
    }
    return (await repo.get(visit.id))!;
  }

  /// Crée (si besoin) les locaux du modèle dans le projet et génère les contrôles.
  Future<void> _applyTemplate(Entity visit, Entity project, Entity template) async {
    final roomTypes = template.strings('rooms');
    final lots = template.strings('lots');
    if (roomTypes.isEmpty) return;
    final level = await ensureDefaultLevel(project);
    final existing = await repo.list(type: 'room', projectId: project.id);
    for (final rt in roomTypes) {
      Entity? room;
      for (final r in existing) {
        if (r.s('roomType') == rt || r.s('name') == rt) room = r;
      }
      room ??= await repo.create('room', {'name': rt, 'roomType': rt, 'condition': 'inconnu'},
          parentId: level.id, projectId: project.id);
      final defaults = await _defaultLotsFor(rt);
      final applicable = lots.isEmpty ? defaults : lots.where((l) => defaults.isEmpty || defaults.contains(l)).toList();
      await addRoomToVisit(visit, room, applicable);
    }
  }

  Future<List<String>> _defaultLotsFor(String roomType) async {
    for (final t in await repo.list(type: 'room_type')) {
      if (t.s('name') == roomType) return t.strings('defaultLots');
    }
    return const [];
  }

  Future<List<String>> defaultLotsForRoom(Entity room) => _defaultLotsFor(room.s('roomType'));

  /// Garantit Site → Bâtiment → Niveau par défaut pour un projet.
  Future<Entity> ensureDefaultLevel(Entity project) async {
    var sites = await repo.list(type: 'site', parentId: project.id);
    final site = sites.isNotEmpty
        ? sites.first
        : await repo.create('site', {'name': 'Site principal', 'address': project.s('siteAddress')}, parentId: project.id, projectId: project.id);
    final buildings = await repo.list(type: 'building', parentId: site.id);
    final building = buildings.isNotEmpty
        ? buildings.first
        : await repo.create('building', {'name': 'Bâtiment principal'}, parentId: site.id, projectId: project.id);
    final levels = await repo.list(type: 'level', parentId: building.id);
    return levels.isNotEmpty
        ? levels.first
        : await repo.create('level', {'name': 'RDC'}, parentId: building.id, projectId: project.id);
  }

  Future<void> addRoomToVisit(Entity visit, Entity room, List<String> lots) => repo.db.transaction(() => _addRoomToVisit(visit, room, lots));

  Future<void> _addRoomToVisit(Entity visit, Entity room, List<String> lots) async {
    final cur = await repo.get(visit.id) ?? visit;
    final roomLots = Map<String, dynamic>.from(cur.data['roomLots'] ?? {});
    final existing = List<String>.from((roomLots[room.id] ?? const []) as List);
    for (final l in lots) {
      if (!existing.contains(l)) existing.add(l);
    }
    roomLots[room.id] = existing;
    await repo.update(visit.id, set: {'roomLots': roomLots});
    for (final l in lots) {
      await generateCheckpoints(cur, room.id, l);
    }
  }

  Future<void> removeRoomFromVisit(Entity visit, String roomId) async {
    final cur = await repo.get(visit.id) ?? visit;
    final roomLots = Map<String, dynamic>.from(cur.data['roomLots'] ?? {})..remove(roomId);
    await repo.update(visit.id, set: {'roomLots': roomLots});
  }

  Future<void> addLotToRoom(Entity visit, String roomId, String lot) async {
    final room = await repo.get(roomId);
    if (room != null) await addRoomToVisit(visit, room, [lot]);
  }

  /// Génère les points de contrôle d'un lot pour un local (idempotent).
  Future<int> generateCheckpoints(Entity visit, String roomId, String lotCode) => repo.db.transaction(() => _generateCheckpoints(visit, roomId, lotCode));

  Future<int> _generateCheckpoints(Entity visit, String roomId, String lotCode) async {
    final existing = await repo.list(type: 'checkpoint', visitId: visit.id, roomId: roomId, lotCode: lotCode);
    if (existing.isNotEmpty) return 0;
    final lot = await lotByCode(lotCode);
    if (lot == null) return 0;
    var i = 1;
    for (final item in lot.strings('items')) {
      await repo.create('checkpoint', {
        'code': '$lotCode-${i.toString().padLeft(2, '0')}',
        'description': item,
        'criterion': lot.s('criterion'),
        'standardRef': '',
        'result': 'non_controle',
        'unit': measuredItems[item] ?? '',
        'nature': measuredItems.containsKey(item) ? 'mesure' : 'visuel',
      },
          parentId: visit.id, visitId: visit.id, projectId: visit.projectId, roomId: roomId, lotCode: lotCode, sortOrder: i, audit: false);
      i++;
    }
    return i - 1;
  }

  /// Applique une checklist personnalisée aux locaux de la visite.
  Future<int> applyChecklist(Entity visit, Entity checklist, {String? roomId}) => repo.db.transaction(() => _applyChecklist(visit, checklist, roomId: roomId));

  Future<int> _applyChecklist(Entity visit, Entity checklist, {String? roomId}) async {
    final cur = await repo.get(visit.id) ?? visit;
    final rooms = roomId != null ? [roomId] : Map<String, dynamic>.from(cur.data['roomLots'] ?? {}).keys.toList();
    var n = 0;
    for (final r in rooms) {
      var i = 100;
      for (final item in checklist.maps('items')) {
        final lot = (item['lot'] ?? '').toString();
        await repo.create('checkpoint', {
          'code': '${lot.isEmpty ? 'CL' : lot}-${i.toString()}',
          'description': item['description'] ?? '',
          'criterion': item['criterion'] ?? '',
          'standardRef': item['standardRef'] ?? '',
          'unit': item['unit'] ?? '',
          'expected': item['expected'] ?? '',
          'criticality': item['criticality'] ?? '',
          'result': 'non_controle',
          'checklistId': checklist.id,
        }, parentId: visit.id, visitId: visit.id, projectId: visit.projectId, roomId: r, lotCode: lot, sortOrder: i, audit: false);
        i++;
        n++;
      }
    }
    return n;
  }

  /// Progression : part des points de contrôle dont le résultat est renseigné.
  Future<VisitProgress> progress(String visitId, {String? roomId}) async {
    final cps = await repo.list(type: 'checkpoint', visitId: visitId, roomId: roomId);
    final done = cps.where((c) => c.status.isNotEmpty && c.status != 'non_controle').length;
    final nc = cps.where((c) => c.status == 'non_conforme').length;
    return VisitProgress(cps.length, done, nc);
  }

  // -------------------------------------------------------------- anomalies
  Future<Entity> createAnomaly(Entity visit, Map<String, dynamic> data, {String? roomId, String? lotCode, String? checkpointId, String? equipmentId}) async {
    final number = await repo.nextNumber('anomaly', 'A-', projectId: visit.projectId);
    return repo.create('anomaly', {
      'number': number,
      'date': DateTime.now().toIso8601String().substring(0, 10),
      'status': 'ouverte',
      'criticality': 'moderee',
      if (checkpointId != null) 'checkpointId': checkpointId,
      if (equipmentId != null) 'equipmentId': equipmentId,
      ...data,
    }, parentId: visit.projectId, projectId: visit.projectId, visitId: visit.id, roomId: roomId, lotCode: lotCode);
  }

  /// Crée une anomalie à partir d'un point de contrôle non conforme.
  Future<Entity> anomalyFromCheckpoint(Entity visit, Entity cp) => createAnomaly(visit, {
        'description': cp.s('observation').isNotEmpty ? cp.s('observation') : cp.s('description'),
        'criticality': cp.criticality.isEmpty ? 'moderee' : cp.criticality,
        'recommendation': cp.s('recommendation'),
        'responsible': cp.s('responsible'),
        'dueDate': cp.s('dueDate'),
      }, roomId: cp.roomId, lotCode: cp.lotCode, checkpointId: cp.id);

  Future<Entity> createMeasurement(Entity visit, Map<String, dynamic> data, {String? roomId, String? lotCode}) async {
    final number = await repo.nextNumber('measurement', 'M-', visitId: visit.id);
    return repo.create('measurement', {
      'number': number,
      'measuredAt': DateTime.now().toIso8601String().substring(0, 16).replaceAll('T', ' '),
      ...data,
    }, parentId: visit.id, visitId: visit.id, projectId: visit.projectId, roomId: roomId, lotCode: lotCode);
  }

  Future<String> nextPhotoNumber(String visitId) => repo.nextNumber('photo', 'P', visitId: visitId);
}

class VisitProgress {
  final int total;
  final int done;
  final int nonCompliant;
  const VisitProgress(this.total, this.done, this.nonCompliant);
  double get ratio => total == 0 ? 0 : done / total;
}

/// Évaluation d'un seuil configuré. Ne renvoie qu'une *proposition* : le statut
/// « Conforme » n'est jamais posé automatiquement.
class ThresholdEval {
  /// Formats acceptés : « ≥ 500 », « >=500 », « ≤ 27 », « 18-27 », « 18..27 », « 500 ».
  static ThresholdSuggestion evaluate(double? measured, String expected) {
    if (measured == null || expected.trim().isEmpty) return ThresholdSuggestion.none;
    final e = expected.replaceAll(',', '.').replaceAll(' ', '');
    double? n(String s) => double.tryParse(s.replaceAll(RegExp(r'[^0-9.\-]'), ''));
    if (e.startsWith('≥') || e.startsWith('>=')) {
      final v = n(e.replaceFirst(RegExp(r'^(≥|>=)'), ''));
      if (v == null) return ThresholdSuggestion.none;
      return measured >= v ? ThresholdSuggestion.within : ThresholdSuggestion.outside;
    }
    if (e.startsWith('≤') || e.startsWith('<=')) {
      final v = n(e.replaceFirst(RegExp(r'^(≤|<=)'), ''));
      if (v == null) return ThresholdSuggestion.none;
      return measured <= v ? ThresholdSuggestion.within : ThresholdSuggestion.outside;
    }
    final range = RegExp(r'^(-?[0-9.]+)(?:-|\.\.|à|to)(-?[0-9.]+)').firstMatch(e);
    if (range != null) {
      final a = double.tryParse(range.group(1)!);
      final b = double.tryParse(range.group(2)!);
      if (a == null || b == null) return ThresholdSuggestion.none;
      return measured >= a && measured <= b ? ThresholdSuggestion.within : ThresholdSuggestion.outside;
    }
    final v = n(e);
    if (v == null) return ThresholdSuggestion.none;
    return (measured - v).abs() < 1e-9 ? ThresholdSuggestion.within : ThresholdSuggestion.outside;
  }
}

enum ThresholdSuggestion { none, within, outside }

String suggestionLabel(ThresholdSuggestion s) {
  switch (s) {
    case ThresholdSuggestion.within:
      return 'Valeur dans le seuil configuré — conformité à confirmer par l\'ingénieur';
    case ThresholdSuggestion.outside:
      return 'Écart par rapport au seuil configuré — à analyser';
    case ThresholdSuggestion.none:
      return '';
  }
}

String lotLabel(List<Entity> lots, String? code) {
  for (final l in lots) {
    if (l.s('code') == code) return '${l.s('code')} — ${l.s('name')}';
  }
  return code ?? '';
}

bool isOpenAnomaly(Entity a) => openAnomalyStatuses.contains(a.status);

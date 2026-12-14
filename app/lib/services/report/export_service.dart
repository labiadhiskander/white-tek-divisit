import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../../data/entity.dart';
import '../../data/media_store.dart';
import '../../data/repository.dart';
import '../../domain/options.dart';
import '../visit_service.dart';
import 'docx_renderer.dart';
import 'pdf_renderer.dart';
import 'report_builder.dart';
import 'report_model.dart';
import 'xlsx_writer.dart';

/// Exports : PDF, DOCX, XLSX, CSV, ZIP du dossier de visite, photographies,
/// et paquet projet (.divisit) pour l'import sur un autre poste.
class ExportService {
  final EntityRepository repo;
  final MediaStore media;
  final ReportFonts? _fonts;
  ExportService(this.repo, this.media, Object fonts) : _fonts = fonts is ReportFonts ? fonts : null;
  ReportFonts get fonts => _fonts ?? (throw StateError('Polices non chargées'));

  Future<ReportModel> model(Entity visit, Entity report) => ReportBuilder(repo, media).build(visit, report);

  Future<Uint8List> pdf(Entity visit, Entity report) async => PdfRenderer(fonts).render(await model(visit, report));

  Future<Uint8List> docx(Entity visit, Entity report) async => DocxRenderer().render(await model(visit, report));

  Future<Map<String, String>> _roomNames(Entity visit) async {
    final out = <String, String>{};
    for (final id in Map<String, dynamic>.from(visit.data['roomLots'] ?? {}).keys) {
      final r = await repo.get(id);
      if (r != null) out[id] = r.title;
    }
    return out;
  }

  Future<List<SheetData>> sheets(Entity visit) async {
    final rooms = await _roomNames(visit);
    final anomalies = await repo.list(type: 'anomaly', visitId: visit.id);
    final measurements = await repo.list(type: 'measurement', visitId: visit.id);
    final checkpoints = await repo.list(type: 'checkpoint', visitId: visit.id);
    final equipment = <Entity>[];
    for (final id in rooms.keys) {
      equipment.addAll(await repo.list(type: 'equipment', parentId: id));
    }
    return [
      SheetData('Anomalies et réserves', ['N°', 'Date', 'Local', 'Lot', 'Description', 'Criticité', 'Risque', 'Recommandation', 'Action corrective', 'Responsable', 'Échéance', 'Statut', 'Date de clôture', 'Preuve'], [
        for (final a in anomalies)
          [a.ref, a.s('date'), rooms[a.roomId] ?? '', a.lotCode ?? '', a.s('description'), optLabel(criticalities, a.criticality), a.s('risk'), a.s('recommendation'), a.s('correctiveAction'), a.s('responsible'), a.s('dueDate'), optLabel(anomalyStatuses, a.status), a.s('closedDate'), a.s('proof')]
      ], widths: [8, 11, 18, 6, 50, 12, 30, 40, 40, 18, 11, 14, 11, 30]),
      SheetData('Relevés', ['N°', 'Local', 'Grandeur', 'Libellé', 'Valeur', 'Unité', 'Attendu', 'Date', 'Instrument', 'Réf. instrument', 'Étalonnage', 'Conditions', 'Commentaire'], [
        for (final m in measurements)
          [m.ref, rooms[m.roomId] ?? '', optLabel(measurementKinds, m.s('kind')), m.s('label'), m.d('value'), m.s('unit'), m.s('expected'), m.s('measuredAt'), m.s('instrument'), m.s('instrumentRef'), m.s('calibration'), m.s('conditions'), m.s('comment')]
      ], widths: [8, 18, 16, 30, 10, 8, 12, 16, 18, 16, 14, 30, 30]),
      SheetData('Points de contrôle', ['Réf.', 'Local', 'Lot', 'Description', 'Critère', 'Référence', 'Résultat', 'Valeur', 'Unité', 'Attendu', 'Nature', 'Observation', 'Diagnostic', 'Recommandation', 'Criticité', 'Responsable', 'Échéance'], [
        for (final c in checkpoints)
          [c.ref, rooms[c.roomId] ?? '', c.lotCode ?? '', c.s('description'), c.s('criterion'), c.s('standardRef'), optLabel(checkResults, c.status), c.d('measuredValue'), c.s('unit'), c.s('expected'), optLabel(observationNatures, c.s('nature')), c.s('observation'), c.s('diagnosis'), c.s('recommendation'), optLabel(criticalities, c.criticality), c.s('responsible'), c.s('dueDate')]
      ], widths: [9, 18, 6, 30, 30, 14, 14, 9, 7, 10, 14, 40, 30, 30, 12, 16, 11]),
      SheetData('Équipements', ['Repère', 'Désignation', 'Local', 'Famille', 'Fabricant', 'Modèle', 'N° série', 'Année', 'Mise en service', 'Puissance', 'Capacité', 'Dimensions', 'État', 'Dernière maintenance', 'Observations', 'Recommandations'], [
        for (final e in equipment)
          [e.ref, e.title, rooms[e.parentId] ?? '', e.s('family'), e.s('manufacturer'), e.s('model'), e.s('serial'), e.d('year'), e.s('commissioning'), e.s('power'), e.s('capacity'), e.s('dimensions'), optLabel(conditionStates, e.s('condition')), e.s('lastMaintenance'), e.s('observations'), e.s('recommendations')]
      ], widths: [10, 26, 18, 14, 16, 16, 16, 7, 12, 12, 12, 14, 12, 12, 30, 30]),
    ];
  }

  Future<Uint8List> xlsx(Entity visit) async => XlsxWriter.build(await sheets(visit));

  /// Tableau de suivi des réserves d'un projet (toutes visites).
  Future<Uint8List> reservesXlsx(String projectId) async {
    final anomalies = await repo.list(type: 'anomaly', projectId: projectId);
    final rooms = {for (final r in await repo.list(type: 'room', projectId: projectId)) r.id: r.title};
    final visits = {for (final v in await repo.list(type: 'visit', projectId: projectId)) v.id: v.s('number')};
    return XlsxWriter.build([
      SheetData('Suivi des réserves', ['N°', 'Visite', 'Date', 'Local', 'Lot', 'Description', 'Criticité', 'Responsable', 'Échéance', 'Statut', 'Clôture', 'Preuve'], [
        for (final a in anomalies)
          [a.ref, visits[a.visitId] ?? '', a.s('date'), rooms[a.roomId] ?? '', a.lotCode ?? '', a.s('description'), optLabel(criticalities, a.criticality), a.s('responsible'), a.s('dueDate'), optLabel(anomalyStatuses, a.status), a.s('closedDate'), a.s('proof')]
      ], widths: [8, 16, 11, 18, 6, 50, 12, 18, 11, 14, 11, 30]),
    ]);
  }

  Future<Uint8List> csv(Entity visit, String sheetName) async {
    final s = (await sheets(visit)).firstWhere((e) => e.name == sheetName);
    return CsvWriter.build(s.headers, s.rows);
  }

  /// Photographies originales et/ou annotées de la visite, nommées par numéro.
  Future<List<(String, Uint8List)>> photoFiles(Entity visit, {bool originals = true, bool annotated = true, bool stripMetadata = false}) async {
    final out = <(String, Uint8List)>[];
    for (final p in await repo.list(type: 'photo', visitId: visit.id)) {
      final base = '${p.ref}_${_safe(p.s('caption'))}';
      if (originals) {
        var b = await media.bytes(p.s('sha'));
        if (b != null) {
          if (stripMetadata) b = await MediaStore.stripMetadata(b) ?? b;
          out.add(('originales/$base${MediaStore.extOf(p.s('fileName').isEmpty ? '.jpg' : p.s('fileName'))}', b));
        }
      }
      if (annotated && p.s('annotatedSha').isNotEmpty) {
        final b = await media.bytes(p.s('annotatedSha'));
        if (b != null) out.add(('annotees/${base}_annotee.jpg', b));
      }
    }
    return out;
  }

  String _safe(String s) {
    final t = s.replaceAll(RegExp(r'[^A-Za-z0-9À-ÿ_\- ]'), '').trim().replaceAll(' ', '_');
    return t.length > 40 ? t.substring(0, 40) : t;
  }

  /// Dossier complet de visite : rapport PDF + DOCX, tableaux, données, photos, documents.
  Future<Uint8List> visitZip(Entity visit, Entity? report) async {
    final arch = Archive();
    void add(String n, List<int> b) => arch.addFile(ArchiveFile(n, b.length, b));
    final prefix = _safe(visit.s('number').isEmpty ? 'visite' : visit.s('number'));
    if (report != null) {
      final m = await model(visit, report);
      add('$prefix/rapport/${_safe(m.meta.docRef.isEmpty ? 'rapport' : m.meta.docRef)}_${m.meta.revision}.pdf', await PdfRenderer(fonts).render(m));
      add('$prefix/rapport/${_safe(m.meta.docRef.isEmpty ? 'rapport' : m.meta.docRef)}_${m.meta.revision}.docx', DocxRenderer().render(m));
    }
    add('$prefix/tableaux/tableaux_visite.xlsx', await xlsx(visit));
    for (final s in await sheets(visit)) {
      add('$prefix/tableaux/${_safe(s.name)}.csv', CsvWriter.build(s.headers, s.rows));
    }
    for (final (name, b) in await photoFiles(visit)) {
      add('$prefix/photos/$name', b);
    }
    final docs = [...await repo.list(type: 'document', parentId: visit.id), ...await repo.list(type: 'document', visitId: visit.id)];
    for (final d in {for (final d in docs) d.id: d}.values) {
      final b = await media.bytes(d.s('sha'));
      if (b != null) add('$prefix/documents/${d.s('fileName').isEmpty ? d.title : d.s('fileName')}', b);
    }
    add('$prefix/donnees/visite.json', utf8.encode(const JsonEncoder.withIndent('  ').convert(await _visitData(visit))));
    return Uint8List.fromList(ZipEncoder().encode(arch));
  }

  Future<List<Map<String, dynamic>>> _visitData(Entity visit) async => [
        visit.toSync(),
        ...(await repo.list(visitId: visit.id)).map((e) => e.toSync()),
      ];

  // ------------------------------------------------------- paquet projet
  /// Toutes les entités rattachées au projet + client + bibliothèques utilisées.
  Future<List<Entity>> projectEntities(String projectId) async {
    final project = await repo.get(projectId);
    if (project == null) return [];
    final out = <String, Entity>{project.id: project};
    if (project.parentId != null) {
      final c = await repo.get(project.parentId!);
      if (c != null) out[c.id] = c;
    }
    for (final e in await repo.list(projectId: projectId, includeDeleted: true)) {
      out[e.id] = e;
    }
    // Enfants non indexés par projet (photos/documents/repères rattachés).
    final queue = [...out.keys];
    while (queue.isNotEmpty) {
      final id = queue.removeLast();
      for (final c in await repo.list(parentId: id, includeDeleted: true)) {
        if (!out.containsKey(c.id)) {
          out[c.id] = c;
          queue.add(c.id);
        }
      }
    }
    return out.values.toList();
  }

  Future<Uint8List> exportProject(String projectId) async {
    final entities = await projectEntities(projectId);
    final shas = <String>{};
    for (final e in entities) {
      for (final k in ['sha', 'annotatedSha', 'logoSha', 'signatureSha']) {
        if (e.s(k).isNotEmpty) shas.add(e.s(k));
      }
      final appr = e.data['approvals'];
      if (appr is Map) {
        for (final v in appr.values) {
          if (v is Map && v['signatureSha'] != null) shas.add('${v['signatureSha']}');
        }
      }
    }
    final arch = Archive();
    void add(String n, List<int> b) => arch.addFile(ArchiveFile(n, b.length, b));
    add('manifest.json', utf8.encode(jsonEncode({'format': 'divisit-project', 'version': 1, 'projectId': projectId, 'exportedAt': DateTime.now().toUtc().toIso8601String(), 'entities': entities.length, 'files': shas.length})));
    add('entities.json', utf8.encode(jsonEncode(entities.map((e) => e.toSync()).toList())));
    for (final sha in shas) {
      final info = await media.info(sha);
      final b = await media.bytes(sha);
      if (b != null && info != null) add('files/$sha/${info.fileName}', b);
    }
    return Uint8List.fromList(ZipEncoder().encode(arch));
  }

  /// Import d'un paquet projet : jamais d'écrasement silencieux (conflits enregistrés).
  Future<ImportReport> importProject(Uint8List bytes) async {
    final arch = ZipDecoder().decodeBytes(bytes);
    final manifest = arch.findFile('manifest.json');
    if (manifest == null) throw const FormatException('Paquet DiVisit invalide (manifest absent)');
    final m = jsonDecode(utf8.decode(manifest.content as List<int>)) as Map<String, dynamic>;
    if (m['format'] != 'divisit-project') throw const FormatException('Format non reconnu');
    var files = 0;
    for (final f in arch.files) {
      if (f.isFile && f.name.startsWith('files/')) {
        final parts = f.name.split('/');
        await media.put(Uint8List.fromList(f.content as List<int>), parts.last, expectedSha: parts[1]);
        files++;
      }
    }
    final rows = (jsonDecode(utf8.decode(arch.findFile('entities.json')!.content as List<int>)) as List).cast<Map<String, dynamic>>();
    var applied = 0, conflicts = 0, unchanged = 0;
    for (final r in rows) {
      switch (await repo.applyRemote(r, peer: 'import')) {
        case ApplyResult.applied:
          applied++;
          break;
        case ApplyResult.conflict:
          conflicts++;
          break;
        default:
          unchanged++;
      }
    }
    await repo.log('import_project', 'project', '${m['projectId']}', 'applied=$applied conflicts=$conflicts files=$files');
    return ImportReport(applied, conflicts, unchanged, files);
  }
}

class ImportReport {
  final int applied;
  final int conflicts;
  final int unchanged;
  final int files;
  const ImportReport(this.applied, this.conflicts, this.unchanged, this.files);
}

/// Statistiques utilisées par le tableau de bord et les rapports de suivi.
Future<Map<String, int>> dashboardStats(EntityRepository repo) async {
  final open = openAnomalyStatuses.map((e) => "'$e'").join(',');
  return {
    'clients': await repo.count('client'),
    'projects': await repo.count('project'),
    'sites': await repo.count('site'),
    'visits': await repo.count('visit'),
    'visitsInProgress': await repo.count('visit', where: "status = 'en_cours'"),
    'visitsDone': await repo.count('visit', where: "status = 'terminee'"),
    'reportsPending': await repo.count('report', where: "status IN ('a_verifier','a_approuver')"),
    'reportsValidated': await repo.count('report', where: "status IN ('valide','diffuse','archive')"),
    'anomalies': await repo.count('anomaly'),
    'reservesOpen': await repo.count('anomaly', where: 'status IN ($open)'),
    'critical': await repo.count('anomaly', where: "criticality = 'critique' AND status IN ($open)"),
    'photos': await repo.count('photo'),
    'pendingSync': await repo.pendingCount(),
  };
}

String visitLabel(Entity v) => '${v.s('number')} — ${v.title}';

/// Utilitaire pour les tests de bout en bout.
Future<int> visitProgressPercent(EntityRepository repo, String visitId) async =>
    ((await VisitService(repo).progress(visitId)).ratio * 100).round();

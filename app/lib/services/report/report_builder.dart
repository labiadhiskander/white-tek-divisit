import 'dart:typed_data';

import '../../data/entity.dart';
import '../../data/media_store.dart';
import '../../data/repository.dart';
import '../../domain/options.dart';
import '../visit_service.dart';
import 'report_model.dart';

/// Options de génération (stockées dans l'entité `report`).
class ReportOptions {
  String kind;
  String level;
  bool landscape;
  String photoLayout;
  int photoMaxSide;
  int photoQuality;
  bool onlySelectedPhotos;
  Set<String> disabledSections;
  ReportOptions({
    this.kind = 'rapport_technique',
    this.level = 'standard',
    this.landscape = false,
    this.photoLayout = 'left',
    this.photoMaxSide = 1600,
    this.photoQuality = 75,
    this.onlySelectedPhotos = true,
    Set<String>? disabledSections,
  }) : disabledSections = disabledSections ?? {};

  factory ReportOptions.fromReport(Entity r) => ReportOptions(
        kind: r.s('kind').isEmpty ? 'rapport_technique' : r.s('kind'),
        level: r.s('level').isEmpty ? 'standard' : r.s('level'),
        landscape: r.s('orientation') == 'landscape',
        photoLayout: r.s('photoLayout').isEmpty ? 'left' : r.s('photoLayout'),
        photoMaxSide: (r.data['photoMaxSide'] as num?)?.toInt() ?? 1600,
        photoQuality: (r.data['photoQuality'] as num?)?.toInt() ?? 75,
        onlySelectedPhotos: r.data['onlySelectedPhotos'] != false,
        disabledSections: r.strings('disabledSections').toSet(),
      );
}

/// Identifiants des sections du rapport (structure documentaire du cahier des charges).
const reportSectionIds = <String, String>{
  'objet': 'Objet de la visite',
  'perimetre': 'Périmètre et limites de la visite',
  'participants': 'Liste des participants',
  'documents': 'Documents de référence',
  'site': 'Présentation du site',
  'locaux': 'Description des locaux',
  'synthese': 'Synthèse générale',
  'constats_local': 'Constats détaillés par local',
  'constats_lot': 'Constats détaillés par lot technique',
  'releves': 'Relevés et mesures',
  'equipements': 'Inventaire des équipements',
  'photos': 'Reportage photographique',
  'anomalies': 'Liste des anomalies',
  'recommandations': 'Recommandations',
  'plan_action': 'Plan d\'action',
  'conclusion': 'Conclusion',
  'annexes': 'Annexes',
  'signatures': 'Signatures et validations',
};

final _levelSections = <String, Set<String>>{
  'synthetique': {'objet', 'perimetre', 'participants', 'synthese', 'anomalies', 'recommandations', 'plan_action', 'conclusion', 'signatures'},
  'standard': {'objet', 'perimetre', 'participants', 'documents', 'site', 'locaux', 'synthese', 'constats_local', 'releves', 'photos', 'anomalies', 'recommandations', 'plan_action', 'conclusion', 'signatures'},
  'detaille': {...reportSectionIds.keys},
  'photo': {'objet', 'photos', 'signatures'},
};

class ReportBuilder {
  final EntityRepository repo;
  final MediaStore media;
  ReportBuilder(this.repo, this.media);

  Future<Uint8List?> _img(String? sha, ReportOptions o) async {
    if (sha == null || sha.isEmpty) return null;
    return media.reportImage(sha, maxSide: o.photoMaxSide, quality: o.photoQuality);
  }

  Future<ReportModel> build(Entity visit, Entity report) async {
    final o = ReportOptions.fromReport(report);
    final project = await repo.get(visit.projectId ?? visit.parentId ?? '');
    final client = project?.parentId == null ? null : await repo.get(project!.parentId!);
    final lots = await repo.list(type: 'lot_def');
    final roomLots = Map<String, dynamic>.from(visit.data['roomLots'] ?? {});
    final rooms = <Entity>[];
    for (final id in roomLots.keys) {
      final r = await repo.get(id);
      if (r != null && !r.deleted) rooms.add(r);
    }
    final roomName = {for (final r in rooms) r.id: r.title};
    String lotName(String? c) => lotLabel(lots, c);
    final checkpoints = await repo.list(type: 'checkpoint', visitId: visit.id);
    final measurements = await repo.list(type: 'measurement', visitId: visit.id);
    final anomalies = (await repo.list(type: 'anomaly', visitId: visit.id))
      ..sort((a, b) => criticalityRank(a.criticality).compareTo(criticalityRank(b.criticality)));
    final allPhotos = await repo.list(type: 'photo', visitId: visit.id);
    final photos = allPhotos.where((p) => !o.onlySelectedPhotos || p.data['includeInReport'] != false).toList()
      ..sort((a, b) => a.ref.compareTo(b.ref));
    final observations = await repo.list(type: 'observation', visitId: visit.id);
    final equipment = <Entity>[];
    for (final r in rooms) {
      equipment.addAll(await repo.list(type: 'equipment', parentId: r.id));
    }
    final documents = <Entity>[
      ...await repo.list(type: 'document', parentId: visit.id),
      if (project != null) ...await repo.list(type: 'document', parentId: project.id),
    ];
    final sites = project == null ? <Entity>[] : await repo.list(type: 'site', parentId: project.id);

    // ------------------------------------------------------------- méta
    final branding = await _branding();
    final m = ReportMeta()
      ..title = report.s('title').isEmpty ? optLabel(reportKinds, o.kind) : report.s('title')
      ..kindLabel = optLabel(reportKinds, o.kind)
      ..docRef = report.s('docRef')
      ..revision = report.s('revision').isEmpty ? 'V0.1' : report.s('revision')
      ..date = _fmtDate(report.s('date').isEmpty ? _today() : report.s('date'))
      ..statusLabel = optLabel(reportStatuses, report.status)
      ..confidentiality = project?.s('confidentiality').isNotEmpty == true
          ? project!.s('confidentiality')
          : (branding['confidentiality'] ?? 'Document confidentiel — diffusion restreinte')
      ..companyName = branding['companyName'] ?? 'WHITE-TEK Engineering & Consulting'
      ..companyAddress = branding['companyAddress'] ?? ''
      ..companyLogo = await media.bytes(branding['companyLogoSha'] ?? '')
      ..clientName = client?.title ?? ''
      ..clientLogo = await media.bytes(client?.s('logoSha') ?? '')
      ..projectRef = project?.s('reference') ?? ''
      ..projectTitle = project?.s('title') ?? ''
      ..siteAddress = visit.s('address').isNotEmpty ? visit.s('address') : (project?.s('siteAddress') ?? '')
      ..visitNumber = visit.s('number')
      ..landscape = o.landscape
      ..demo = (project?.b('demo') ?? false) || (client?.b('demo') ?? false)
      ..primaryColor = int.tryParse(branding['primaryColor'] ?? '') ?? 0xFF0B1F3A;

    final revisions = report.maps('revisions').map((r) => RevisionLine('${r['index'] ?? ''}', '${r['date'] ?? ''}', '${r['author'] ?? ''}', '${r['description'] ?? ''}')).toList();
    if (revisions.isEmpty) revisions.add(RevisionLine(m.revision, m.date, report.createdBy, 'Création du document'));

    final appr = Map<String, dynamic>.from(report.data['approvals'] ?? {});
    Future<ApprovalLine> line(String key, String label) async {
      final a = Map<String, dynamic>.from(appr[key] ?? {});
      return ApprovalLine(label, '${a['name'] ?? ''}', '${a['date'] ?? ''}', '${a['comment'] ?? ''}', await media.bytes('${a['signatureSha'] ?? ''}'));
    }

    final approvals = [
      await line('author', 'Rédaction'),
      await line('checker', 'Vérification'),
      await line('approver', 'Approbation'),
    ];

    // --------------------------------------------------------- sections
    final enabled = {...?_levelSections[o.level]}..removeAll(o.disabledSections);
    if (o.kind == 'photographique') enabled.retainAll({'objet', 'photos', 'signatures'});
    if (o.kind == 'reserves') enabled.addAll({'anomalies', 'plan_action'});
    final sections = <RSection>[];
    var n = 0;
    void add(String id, List<RBlock> blocks, {String? title}) {
      if (!enabled.contains(id)) return;
      n++;
      sections.add(RSection('$n', title ?? reportSectionIds[id]!, blocks.isEmpty ? [RParagraph('Sans objet.', italic: true)] : blocks));
    }

    add('objet', [
      RKeyValues([
        ('Objet', visit.s('subject')),
        ('Type de visite', optLabel(visitTypes, visit.s('visitType'))),
        ('Date', _fmtDate(visit.s('date'))),
        ('Horaires', [visit.s('startTime'), visit.s('endTime')].where((e) => e.isNotEmpty).join(' – ')),
        ('Numéro de visite', visit.s('number')),
      ]),
      if (visit.s('objectives').isNotEmpty) RParagraph(visit.s('objectives')),
    ]);

    add('perimetre', [
      if (visit.s('scope').isNotEmpty) RParagraph(visit.s('scope')),
      if (visit.s('access').isNotEmpty) RKeyValues([('Conditions d\'accès', visit.s('access'))]),
      if (visit.s('constraints').isNotEmpty) RKeyValues([('Contraintes particulières', visit.s('constraints'))]),
      if (visit.s('safety').isNotEmpty) RKeyValues([('Conditions de sécurité', visit.s('safety'))]),
      RParagraph(
          'Les constats ont été établis visuellement et, le cas échéant, à l\'aide de mesures ponctuelles, dans les limites d\'accès accordées le jour de la visite. Ils ne constituent ni une vérification réglementaire ni une certification.',
          italic: true, note: true),
    ]);

    final people = visit.maps('participants');
    add('participants', [
      if (people.isNotEmpty)
        RTable(['Nom', 'Société', 'Fonction', 'Contact', 'Présent'],
            people.map((p) => [RCell('${p['name'] ?? ''}'), RCell('${p['company'] ?? ''}'), RCell('${p['role'] ?? ''}'), RCell([p['email'], p['phone']].where((e) => e != null && '$e'.isNotEmpty).join('\n')), RCell(p['present'] == false ? 'Non' : 'Oui')]).toList(),
            [3, 3, 3, 3, 1.2]),
      if (visit.strings('companies').isNotEmpty) RKeyValues([('Entreprises représentées', visit.strings('companies').join(', '))]),
      if (visit.s('siteManager').isNotEmpty) RKeyValues([('Responsable du site', visit.s('siteManager'))]),
    ]);

    add('documents', [
      if (visit.strings('referenceDocs').isNotEmpty) RBullets(visit.strings('referenceDocs')),
      ...documents.where((d) => d.b('isReference')).map((d) => RParagraph('• ${d.title}${d.s('revision').isEmpty ? '' : ' — indice ${d.s('revision')}'}')),
    ]);

    add('site', [
      for (final s in sites) ...[
        RKeyValues([('Site', s.title), ('Adresse', s.s('address')), ('Accès', s.s('access')), ('Responsable', s.s('siteManager'))].where((e) => e.$2.isNotEmpty).toList()),
        if (s.s('description').isNotEmpty) RParagraph(s.s('description')),
      ],
      if (project?.s('description').isNotEmpty == true) RParagraph(project!.s('description')),
    ]);

    add('locaux', [
      if (rooms.isNotEmpty)
        RTable(['Local', 'Type', 'L × l × H (m)', 'Surface', 'État', 'Accès / contraintes'], [
          for (final r in rooms)
            [
              RCell(r.title, bold: true),
              RCell(r.s('roomType')),
              RCell([r.s('length'), r.s('width'), r.s('height')].where((e) => e.isNotEmpty).join(' × ')),
              RCell(r.s('area').isEmpty ? '' : '${r.s('area')} m²'),
              RCell(optLabel(conditionStates, r.s('condition')), color: optColor(conditionStates, r.s('condition'))?.toARGB32()),
              RCell([r.s('access'), r.s('constraints')].where((e) => e.isNotEmpty).join('\n')),
            ]
        ], [3, 3, 2.2, 1.5, 1.6, 4]),
      for (final r in rooms)
        if (r.s('observations').isNotEmpty) RParagraph('${r.title} : ${r.s('observations')}'),
    ]);

    // Synthèse chiffrée
    final byResult = <String, int>{};
    for (final c in checkpoints) {
      byResult[c.status] = (byResult[c.status] ?? 0) + 1;
    }
    final byCrit = <String, int>{};
    for (final a in anomalies) {
      byCrit[a.criticality] = (byCrit[a.criticality] ?? 0) + 1;
    }
    add('synthese', [
      if (visit.s('summary').isNotEmpty) RParagraph(visit.s('summary')),
      RTable(['Résultat des points de contrôle', 'Nombre'], [
        for (final r in checkResults) [RCell(r.fr, color: r.color?.toARGB32()), RCell('${byResult[r.code] ?? 0}')],
        [const RCell('Total', bold: true), RCell('${checkpoints.length}', bold: true)],
      ], [5, 1.5]),
      RTable(['Anomalies par criticité', 'Nombre'], [
        for (final c in criticalities) [RCell(c.fr, color: c.color?.toARGB32()), RCell('${byCrit[c.code] ?? 0}')],
        [const RCell('Total', bold: true), RCell('${anomalies.length}', bold: true)],
      ], [5, 1.5]),
      RParagraph('Les résultats « Conforme » ont été attribués par l\'intervenant sur la base des constats et mesures réalisés ; ils ne valent pas attestation de conformité réglementaire.', italic: true, note: true),
    ]);

    List<List<RCell>> cpRows(Iterable<Entity> cps, {bool withRoom = false, bool withLot = true}) => [
          for (final c in cps)
            [
              RCell(c.ref),
              if (withRoom) RCell(roomName[c.roomId] ?? ''),
              if (withLot) RCell(c.lotCode ?? ''),
              RCell([c.s('description'), if (c.s('standardRef').isNotEmpty) 'Réf. : ${c.s('standardRef')}'].join('\n')),
              RCell(optLabel(checkResults, c.status), color: optColor(checkResults, c.status)?.toARGB32()),
              RCell([
                if (c.s('measuredValue').isNotEmpty) 'Mesure : ${c.s('measuredValue')} ${c.s('unit')}${c.s('expected').isEmpty ? '' : ' (attendu : ${c.s('expected')})'}',
                if (c.s('observation').isNotEmpty) '${optLabel(observationNatures, c.s('nature'))} — ${c.s('observation')}',
                if (c.s('diagnosis').isNotEmpty) 'Diagnostic préliminaire : ${c.s('diagnosis')}',
                if (c.s('recommendation').isNotEmpty) 'Recommandation : ${c.s('recommendation')}',
              ].join('\n')),
              RCell(optLabel(criticalities, c.criticality), color: optColor(criticalities, c.criticality)?.toARGB32()),
            ]
        ];
    bool relevant(Entity c) => o.level == 'detaille' ? c.status != 'non_controle' || c.s('observation').isNotEmpty : (c.status != 'non_controle' && c.status != 'na') || c.s('observation').isNotEmpty;

    final roomBlocks = <RBlock>[];
    for (final r in rooms) {
      final cps = checkpoints.where((c) => c.roomId == r.id && relevant(c)).toList();
      final obs = observations.where((ob) => ob.roomId == r.id).toList();
      if (cps.isEmpty && obs.isEmpty) continue;
      roomBlocks.add(RParagraph(r.title, bold: true));
      for (final ob in obs) {
        roomBlocks.add(RParagraph('[${optLabel(observationNatures, ob.s('nature'))}] ${ob.s('text')}'));
      }
      if (cps.isNotEmpty) roomBlocks.add(RTable(['Réf.', 'Lot', 'Point de contrôle', 'Résultat', 'Constat / mesure / recommandation', 'Criticité'], cpRows(cps), [1.4, 1, 4, 1.8, 6, 1.6]));
    }
    add('constats_local', roomBlocks);

    final lotBlocks = <RBlock>[];
    for (final l in lots) {
      final cps = checkpoints.where((c) => c.lotCode == l.s('code') && relevant(c)).toList();
      if (cps.isEmpty) continue;
      lotBlocks.add(RParagraph(lotName(l.s('code')), bold: true));
      lotBlocks.add(RTable(['Réf.', 'Local', 'Point de contrôle', 'Résultat', 'Constat / mesure / recommandation', 'Criticité'], cpRows(cps, withRoom: true, withLot: false), [1.4, 2, 4, 1.8, 6, 1.6]));
    }
    add('constats_lot', lotBlocks);

    add('releves', [
      if (measurements.isNotEmpty)
        RTable(['N°', 'Local', 'Grandeur / libellé', 'Valeur', 'Attendu', 'Instrument', 'Date', 'Conditions / commentaire'], [
          for (final x in measurements)
            [
              RCell(x.ref),
              RCell(roomName[x.roomId] ?? ''),
              RCell('${optLabel(measurementKinds, x.s('kind'))}\n${x.s('label')}'),
              RCell('${x.s('value')} ${x.s('unit')}', bold: true),
              RCell(x.s('expected')),
              RCell([x.s('instrument'), x.s('instrumentRef'), if (x.s('calibration').isNotEmpty) 'Étal. ${x.s('calibration')}'].where((e) => e.isNotEmpty).join('\n')),
              RCell(x.s('measuredAt')),
              RCell([x.s('conditions'), x.s('comment'), if (x.s('calcFormula').isNotEmpty) 'Calcul : ${x.s('calcFormula')}'].where((e) => e.isNotEmpty).join('\n')),
            ]
        ], [1.1, 2, 3, 1.8, 1.6, 2.4, 1.8, 3.5]),
    ]);

    add('equipements', [
      if (equipment.isNotEmpty)
        RTable(['Repère', 'Désignation', 'Local', 'Fabricant / modèle', 'N° série', 'Puissance / capacité', 'État', 'Observations'], [
          for (final e in equipment)
            [
              RCell(e.ref),
              RCell(e.title, bold: true),
              RCell(roomName[e.parentId] ?? ''),
              RCell([e.s('manufacturer'), e.s('model')].where((x) => x.isNotEmpty).join(' / ')),
              RCell(e.s('serial')),
              RCell([e.s('power'), e.s('capacity')].where((x) => x.isNotEmpty).join(' / ')),
              RCell(optLabel(conditionStates, e.s('condition')), color: optColor(conditionStates, e.s('condition'))?.toARGB32()),
              RCell([e.s('observations'), e.s('recommendations')].where((x) => x.isNotEmpty).join('\n')),
            ]
        ], [1.4, 2.6, 2, 2.4, 1.8, 2, 1.5, 3.5]),
    ]);

    // Photos
    final cpById = {for (final c in checkpoints) c.id: c};
    final anById = {for (final a in anomalies) a.id: a};
    final entries = <RPhotoEntry>[];
    for (final p in photos) {
      final cp = cpById[p.s('checkpointId')] ?? cpById[p.parentId];
      final an = anById[p.s('anomalyId')] ?? anById[p.parentId];
      final sha = p.s('annotatedSha').isNotEmpty ? p.s('annotatedSha') : p.s('sha');
      entries.add(RPhotoEntry(
        number: p.ref,
        image: await _img(sha, o),
        caption: '${p.ref} — ${p.s('caption').isEmpty ? (roomName[p.roomId] ?? '') : p.s('caption')}',
        room: roomName[p.roomId] ?? '',
        lot: p.lotCode ?? '',
        description: {p.s('observation'), if (cp != null) cp.s('observation').isNotEmpty ? cp.s('observation') : cp.s('description'), if (an != null) an.s('description')}.where((e) => e.isNotEmpty).join('\n'),
        state: cp == null ? (an == null ? '' : optLabel(anomalyStatuses, an.status)) : optLabel(checkResults, cp.status),
        stateColor: cp == null ? optColor(anomalyStatuses, an?.status)?.toARGB32() : optColor(checkResults, cp.status)?.toARGB32(),
        criticality: optLabel(criticalities, an?.criticality ?? cp?.criticality),
        criticalityColor: optColor(criticalities, an?.criticality ?? cp?.criticality)?.toARGB32(),
        recommendation: an?.s('recommendation') ?? cp?.s('recommendation') ?? '',
        action: an?.s('correctiveAction') ?? '',
      ));
    }
    final photoBlocks = <RBlock>[];
    if (o.photoLayout == 'beforeafter') {
      final pairs = <RPhotoEntry>[];
      for (final a in anomalies) {
        final before = a.strings('beforePhotos');
        final after = a.strings('afterPhotos');
        if (before.isEmpty && after.isEmpty) continue;
        final b = before.isEmpty ? null : await repo.get(before.first);
        final af = after.isEmpty ? null : await repo.get(after.first);
        pairs.add(RPhotoEntry(
          number: a.ref,
          image: await _img(b?.s('annotatedSha').isNotEmpty == true ? b!.s('annotatedSha') : b?.s('sha'), o),
          imageAfter: await _img(af?.s('annotatedSha').isNotEmpty == true ? af!.s('annotatedSha') : af?.s('sha'), o),
          caption: '${a.ref} — avant / après correction',
          room: roomName[a.roomId] ?? '',
          lot: a.lotCode ?? '',
          description: a.s('description'),
          state: optLabel(anomalyStatuses, a.status),
          stateColor: optColor(anomalyStatuses, a.status)?.toARGB32(),
          criticality: optLabel(criticalities, a.criticality),
          criticalityColor: optColor(criticalities, a.criticality)?.toARGB32(),
          recommendation: a.s('recommendation'),
          action: a.s('correctiveAction'),
        ));
      }
      photoBlocks.add(RPhotoTable('beforeafter', pairs));
    } else if (entries.isNotEmpty) {
      photoBlocks.add(RPhotoTable(o.photoLayout, entries));
    }
    add('photos', photoBlocks);

    List<RCell> anRow(Entity a) => [
          RCell(a.ref, bold: true),
          RCell(_fmtDate(a.s('date'))),
          RCell(roomName[a.roomId] ?? ''),
          RCell(a.lotCode ?? ''),
          RCell([a.s('description'), if (a.s('risk').isNotEmpty) 'Risque : ${a.s('risk')}'].join('\n')),
          RCell(optLabel(criticalities, a.criticality), color: optColor(criticalities, a.criticality)?.toARGB32()),
          RCell(optLabel(anomalyStatuses, a.status), color: optColor(anomalyStatuses, a.status)?.toARGB32()),
        ];
    final shownAnomalies = o.level == 'synthetique' ? anomalies.where((a) => criticalityRank(a.criticality) <= 1).toList() : anomalies;
    add('anomalies', [
      if (o.level == 'synthetique' && shownAnomalies.length != anomalies.length)
        RParagraph('Seules les anomalies critiques et majeures sont listées (${shownAnomalies.length} sur ${anomalies.length}).', italic: true),
      if (shownAnomalies.isNotEmpty) RTable(['N°', 'Date', 'Local', 'Lot', 'Description', 'Criticité', 'Statut'], shownAnomalies.map(anRow).toList(), [1.2, 1.6, 2, 1, 6, 1.6, 1.8]),
    ]);

    final recos = <String>[
      ...anomalies.where((a) => a.s('recommendation').isNotEmpty).map((a) => '${a.ref} — ${a.s('recommendation')}'),
      ...checkpoints.where((c) => c.s('recommendation').isNotEmpty).map((c) => '${c.ref} (${roomName[c.roomId] ?? ''}) — ${c.s('recommendation')}'),
    ];
    add('recommandations', [if (recos.isNotEmpty) RBullets(recos)]);

    add('plan_action', [
      if (anomalies.isNotEmpty)
        RTable(['N°', 'Action corrective', 'Criticité', 'Responsable', 'Échéance', 'Statut'], [
          for (final a in anomalies.where((a) => o.kind == 'reserves' || isOpenAnomaly(a)))
            [
              RCell(a.ref, bold: true),
              RCell(a.s('correctiveAction').isNotEmpty ? a.s('correctiveAction') : a.s('recommendation')),
              RCell(optLabel(criticalities, a.criticality), color: optColor(criticalities, a.criticality)?.toARGB32()),
              RCell(a.s('responsible')),
              RCell(_fmtDate(a.s('dueDate'))),
              RCell(optLabel(anomalyStatuses, a.status), color: optColor(anomalyStatuses, a.status)?.toARGB32()),
            ]
        ], [1.2, 6, 1.6, 2.2, 1.6, 1.8]),
      if (visit.s('actions').isNotEmpty) RParagraph(visit.s('actions')),
    ]);

    add('conclusion', [
      if (visit.s('conclusion').isNotEmpty) RParagraph(visit.s('conclusion')),
      if (visit.s('nextVisit').isNotEmpty) RKeyValues([('Prochaine visite prévue', _fmtDate(visit.s('nextVisit')))]),
    ]);

    add('annexes', [
      if (documents.where((d) => d.b('includeInAnnex') || d.b('isReference')).isNotEmpty)
        RTable(['Document', 'Catégorie', 'Indice', 'Fichier'], [
          for (final d in documents.where((d) => d.b('includeInAnnex') || d.b('isReference')))
            [RCell(d.title), RCell(optLabel(documentCategories, d.s('category'))), RCell(d.s('revision')), RCell(d.s('fileName'))]
        ], [5, 2.5, 1.2, 4]),
    ]);

    add('signatures', [
      RParagraph('Voir tableau de rédaction, vérification et approbation en page 2.', italic: true),
    ]);

    return ReportModel(
      meta: m,
      revisions: revisions,
      approvals: approvals,
      sections: sections,
      disclaimer: 'Ce document a été établi par ${m.companyName} sur la base des constats réalisés lors de la visite et des informations communiquées. '
          'Il ne constitue pas une certification et ne se substitue pas aux vérifications réglementaires réalisées par un organisme habilité. '
          'Les références normatives citées le sont à titre d\'identification ; leur applicabilité doit être confirmée pour chaque installation.',
      signatureNotice: 'Signatures manuscrites numérisées apposées sur écran tactile : elles ne constituent pas des signatures électroniques qualifiées au sens du règlement (UE) n° 910/2014 (eIDAS).',
    );
  }

  Future<Map<String, String>> _branding() async {
    final out = <String, String>{};
    for (final k in ['companyName', 'companyAddress', 'companyLogoSha', 'confidentiality', 'primaryColor']) {
      final v = await repo.setting('branding.$k');
      if (v != null && v.isNotEmpty) out[k] = v;
    }
    return out;
  }
}

String _today() => DateTime.now().toIso8601String().substring(0, 10);

String _fmtDate(String iso) {
  if (iso.length >= 10 && iso[4] == '-') {
    return '${iso.substring(8, 10)}/${iso.substring(5, 7)}/${iso.substring(0, 4)}';
  }
  return iso;
}

String fmtDate(String iso) => _fmtDate(iso);

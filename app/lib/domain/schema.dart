import '../core/i18n.dart';
import 'options.dart';

enum FieldKind {
  text,
  multiline,
  integer,
  decimal,
  date,
  time,
  select,
  multiselect,
  boolean,
  ref, // référence vers une autre entité (refType)
  people, // liste de personnes {name, company, role, email, phone, present}
  stringList, // liste de chaînes
  dynamicSelect, // options provenant d'une bibliothèque (refType = type bibliothèque)
}

class FieldDef {
  final String key;
  final String fr;
  final String en;
  final FieldKind kind;
  final List<Opt> options;
  final String? refType;
  final bool required;
  final String? unit;
  final String? section;
  final bool dictation;
  const FieldDef(this.key, this.fr, this.en, this.kind,
      {this.options = const [],
      this.refType,
      this.required = false,
      this.unit,
      this.section,
      this.dictation = false});
  String get label => tr(fr, en);
}

/// Description d'un type d'entité : libellés, champs et colonnes indexées.
class TypeDef {
  final String type;
  final String fr;
  final String en;
  final String frPlural;
  final String enPlural;
  final List<FieldDef> fields;
  final String titleKey;
  final String? refKey;
  final String? statusKey;
  final String? criticalityKey;
  final String? parentType;
  final bool library;
  const TypeDef({
    required this.type,
    required this.fr,
    required this.en,
    required this.frPlural,
    required this.enPlural,
    required this.fields,
    required this.titleKey,
    this.refKey,
    this.statusKey,
    this.criticalityKey,
    this.parentType,
    this.library = false,
  });
  String get label => tr(fr, en);
  String get plural => tr(frPlural, enPlural);
  FieldDef? field(String key) {
    for (final f in fields) {
      if (f.key == key) return f;
    }
    return null;
  }
}

const _t = FieldKind.text;
const _m = FieldKind.multiline;
const _d = FieldKind.date;

final Map<String, TypeDef> schema = {
  for (final t in _types) t.type: t,
};

TypeDef typeDef(String type) =>
    schema[type] ?? TypeDef(type: type, fr: type, en: type, frPlural: type, enPlural: type, fields: const [], titleKey: 'title');

const _types = <TypeDef>[
  TypeDef(
    type: 'client', fr: 'Client', en: 'Client', frPlural: 'Clients', enPlural: 'Clients',
    titleKey: 'name',
    fields: [
      FieldDef('name', 'Raison sociale', 'Company name', _t, required: true),
      FieldDef('logoSha', 'Logo', 'Logo', _t),
      FieldDef('address', 'Adresse', 'Address', _m),
      FieldDef('phone', 'Téléphone', 'Phone', _t),
      FieldDef('email', 'E-mail', 'E-mail', _t),
      FieldDef('website', 'Site web', 'Website', _t),
      FieldDef('technicalManager', 'Responsable technique', 'Technical manager', _t),
      FieldDef('projectManager', 'Responsable projet', 'Project manager', _t),
      FieldDef('contacts', 'Contacts', 'Contacts', FieldKind.people),
      FieldDef('notes', 'Notes', 'Notes', _m),
    ],
  ),
  TypeDef(
    type: 'project', fr: 'Projet', en: 'Project', frPlural: 'Projets', enPlural: 'Projects',
    titleKey: 'title', refKey: 'reference', parentType: 'client',
    fields: [
      FieldDef('reference', 'Référence projet', 'Project reference', _t, required: true),
      FieldDef('title', 'Intitulé', 'Title', _t, required: true),
      FieldDef('siteAddress', 'Adresse du site', 'Site address', _m),
      FieldDef('projectLead', 'Chef de projet', 'Project lead', _t),
      FieldDef('engineer', 'Ingénieur responsable', 'Engineer in charge', _t),
      FieldDef('missionType', 'Type de mission', 'Mission type', FieldKind.select, options: missionTypes),
      FieldDef('phase', 'Phase du projet', 'Project phase', FieldKind.select, options: projectPhases),
      FieldDef('startDate', 'Date de début', 'Start date', _d),
      FieldDef('endDate', 'Date de fin', 'End date', _d),
      FieldDef('description', 'Description', 'Description', _m),
      FieldDef('confidentiality', 'Mention de confidentialité', 'Confidentiality notice', _t),
    ],
  ),
  TypeDef(
    type: 'site', fr: 'Site', en: 'Site', frPlural: 'Sites', enPlural: 'Sites',
    titleKey: 'name', parentType: 'project',
    fields: [
      FieldDef('name', 'Nom du site', 'Site name', _t, required: true),
      FieldDef('address', 'Adresse', 'Address', _m),
      FieldDef('access', 'Conditions d\'accès', 'Access conditions', _m),
      FieldDef('siteManager', 'Responsable du site', 'Site manager', _t),
      FieldDef('description', 'Présentation du site', 'Site description', _m),
    ],
  ),
  TypeDef(
    type: 'building', fr: 'Bâtiment', en: 'Building', frPlural: 'Bâtiments', enPlural: 'Buildings',
    titleKey: 'name', parentType: 'site',
    fields: [
      FieldDef('name', 'Nom du bâtiment', 'Building name', _t, required: true),
      FieldDef('description', 'Description', 'Description', _m),
    ],
  ),
  TypeDef(
    type: 'level', fr: 'Niveau', en: 'Level', frPlural: 'Niveaux', enPlural: 'Levels',
    titleKey: 'name', parentType: 'building',
    fields: [
      FieldDef('name', 'Niveau', 'Level', _t, required: true),
      FieldDef('elevation', 'Altitude / cote (m)', 'Elevation (m)', FieldKind.decimal),
    ],
  ),
  TypeDef(
    type: 'room', fr: 'Local', en: 'Room', frPlural: 'Locaux', enPlural: 'Rooms',
    titleKey: 'name', refKey: 'reference', parentType: 'level',
    fields: [
      FieldDef('name', 'Nom', 'Name', _t, required: true),
      FieldDef('reference', 'Référence', 'Reference', _t),
      FieldDef('roomType', 'Type de local', 'Room type', FieldKind.dynamicSelect, refType: 'room_type'),
      FieldDef('length', 'Longueur', 'Length', FieldKind.decimal, unit: 'm'),
      FieldDef('width', 'Largeur', 'Width', FieldKind.decimal, unit: 'm'),
      FieldDef('height', 'Hauteur', 'Height', FieldKind.decimal, unit: 'm'),
      FieldDef('area', 'Surface', 'Area', FieldKind.decimal, unit: 'm²'),
      FieldDef('volume', 'Volume', 'Volume', FieldKind.decimal, unit: 'm³'),
      FieldDef('use', 'Affectation', 'Use', _t),
      FieldDef('condition', 'État général', 'General condition', FieldKind.select, options: conditionStates),
      FieldDef('access', 'Conditions d\'accès', 'Access conditions', _m),
      FieldDef('equipmentSummary', 'Équipements présents', 'Equipment present', _m),
      FieldDef('observations', 'Observations', 'Observations', _m, dictation: true),
      FieldDef('constraints', 'Contraintes techniques', 'Technical constraints', _m),
    ],
  ),
  TypeDef(
    type: 'equipment', fr: 'Équipement', en: 'Equipment', frPlural: 'Équipements', enPlural: 'Equipment',
    titleKey: 'designation', refKey: 'tag', parentType: 'room',
    fields: [
      FieldDef('tag', 'Identifiant / repère', 'Tag', _t),
      FieldDef('designation', 'Désignation', 'Designation', _t, required: true),
      FieldDef('family', 'Famille', 'Family', _t),
      FieldDef('lot', 'Lot technique', 'Technical lot', FieldKind.dynamicSelect, refType: 'lot_def'),
      FieldDef('manufacturer', 'Fabricant', 'Manufacturer', _t),
      FieldDef('model', 'Modèle', 'Model', _t),
      FieldDef('serial', 'Numéro de série', 'Serial number', _t),
      FieldDef('year', 'Année de fabrication', 'Year of manufacture', FieldKind.integer),
      FieldDef('commissioning', 'Date de mise en service', 'Commissioning date', _d),
      FieldDef('power', 'Puissance', 'Power', _t),
      FieldDef('capacity', 'Capacité', 'Capacity', _t),
      FieldDef('dimensions', 'Dimensions', 'Dimensions', _t),
      FieldDef('condition', 'État', 'Condition', FieldKind.select, options: conditionStates),
      FieldDef('lastMaintenance', 'Dernière maintenance', 'Last maintenance', _d),
      FieldDef('barcode', 'QR code / code-barres', 'QR / barcode', _t),
      FieldDef('observations', 'Observations', 'Observations', _m, dictation: true),
      FieldDef('recommendations', 'Recommandations', 'Recommendations', _m),
    ],
  ),
  TypeDef(
    type: 'visit', fr: 'Visite', en: 'Visit', frPlural: 'Visites', enPlural: 'Visits',
    titleKey: 'subject', refKey: 'number', statusKey: 'status', parentType: 'project',
    fields: [
      FieldDef('number', 'Numéro de visite', 'Visit number', _t, section: 'id'),
      FieldDef('subject', 'Objet de la visite', 'Visit subject', _t, required: true, section: 'id'),
      FieldDef('visitType', 'Type de visite', 'Visit type', FieldKind.select, options: visitTypes, section: 'id'),
      FieldDef('status', 'Statut', 'Status', FieldKind.select, options: visitStatuses, section: 'id'),
      FieldDef('date', 'Date', 'Date', _d, section: 'id'),
      FieldDef('startTime', 'Heure de début', 'Start time', FieldKind.time, section: 'id'),
      FieldDef('endTime', 'Heure de fin', 'End time', FieldKind.time, section: 'id'),
      FieldDef('address', 'Adresse', 'Address', _m, section: 'id'),
      FieldDef('access', 'Conditions d\'accès', 'Access conditions', _m, section: 'context'),
      FieldDef('participants', 'Participants', 'Participants', FieldKind.people, section: 'context'),
      FieldDef('companies', 'Entreprises représentées', 'Companies represented', FieldKind.stringList, section: 'context'),
      FieldDef('siteManager', 'Responsable du site', 'Site manager', _t, section: 'context'),
      FieldDef('objectives', 'Objectifs de la visite', 'Visit objectives', _m, section: 'context'),
      FieldDef('scope', 'Périmètre et limites de la visite', 'Scope and limits', _m, section: 'context'),
      FieldDef('referenceDocs', 'Documents de référence', 'Reference documents', FieldKind.stringList, section: 'context'),
      FieldDef('constraints', 'Contraintes particulières', 'Particular constraints', _m, section: 'context'),
      FieldDef('safety', 'Conditions de sécurité', 'Safety conditions', _m, section: 'context'),
      FieldDef('summary', 'Synthèse générale', 'General summary', _m, dictation: true, section: 'conclusion'),
      FieldDef('conclusion', 'Conclusion', 'Conclusion', _m, dictation: true, section: 'conclusion'),
      FieldDef('actions', 'Actions à réaliser', 'Actions to be taken', _m, section: 'conclusion'),
      FieldDef('nextVisit', 'Date prévisionnelle de la prochaine visite', 'Planned next visit', _d, section: 'conclusion'),
    ],
  ),
  TypeDef(
    type: 'checkpoint', fr: 'Point de contrôle', en: 'Checkpoint', frPlural: 'Points de contrôle', enPlural: 'Checkpoints',
    titleKey: 'description', refKey: 'code', statusKey: 'result', criticalityKey: 'criticality', parentType: 'visit',
    fields: [
      FieldDef('code', 'Identifiant', 'ID', _t),
      FieldDef('description', 'Description du contrôle', 'Check description', _t, required: true),
      FieldDef('criterion', 'Critère de vérification', 'Verification criterion', _m),
      FieldDef('standardRef', 'Référence documentaire ou normative', 'Document / standard reference', _t),
      FieldDef('result', 'Résultat', 'Result', FieldKind.select, options: checkResults),
      FieldDef('measuredValue', 'Valeur mesurée', 'Measured value', FieldKind.decimal),
      FieldDef('unit', 'Unité', 'Unit', _t),
      FieldDef('expected', 'Valeur attendue', 'Expected value', _t),
      FieldDef('nature', 'Nature de l\'information', 'Information type', FieldKind.select, options: observationNatures),
      FieldDef('observation', 'Observation', 'Observation', _m, dictation: true),
      FieldDef('diagnosis', 'Diagnostic préliminaire', 'Preliminary diagnosis', _m, dictation: true),
      FieldDef('recommendation', 'Recommandation', 'Recommendation', _m, dictation: true),
      FieldDef('criticality', 'Niveau de criticité', 'Criticality', FieldKind.select, options: criticalities),
      FieldDef('responsible', 'Responsable de l\'action', 'Action owner', _t),
      FieldDef('dueDate', 'Échéance', 'Due date', _d),
    ],
  ),
  TypeDef(
    type: 'observation', fr: 'Observation', en: 'Observation', frPlural: 'Observations', enPlural: 'Observations',
    titleKey: 'text', parentType: 'visit',
    fields: [
      FieldDef('nature', 'Nature', 'Type', FieldKind.select, options: observationNatures),
      FieldDef('text', 'Observation', 'Observation', _m, required: true, dictation: true),
      FieldDef('quickNote', 'Note rapide', 'Quick note', FieldKind.boolean),
    ],
  ),
  TypeDef(
    type: 'anomaly', fr: 'Anomalie / réserve', en: 'Issue / snag', frPlural: 'Anomalies et réserves', enPlural: 'Issues and snags',
    titleKey: 'description', refKey: 'number', statusKey: 'status', criticalityKey: 'criticality', parentType: 'project',
    fields: [
      FieldDef('number', 'Numéro', 'Number', _t),
      FieldDef('date', 'Date de constat', 'Finding date', _d),
      FieldDef('description', 'Description', 'Description', _m, required: true, dictation: true),
      FieldDef('criticality', 'Criticité', 'Criticality', FieldKind.select, options: criticalities),
      FieldDef('risk', 'Risque identifié', 'Identified risk', _m),
      FieldDef('recommendation', 'Recommandation', 'Recommendation', _m),
      FieldDef('correctiveAction', 'Action corrective', 'Corrective action', _m),
      FieldDef('responsible', 'Responsable', 'Owner', _t),
      FieldDef('dueDate', 'Échéance', 'Due date', _d),
      FieldDef('status', 'Statut', 'Status', FieldKind.select, options: anomalyStatuses),
      FieldDef('closedDate', 'Date de clôture', 'Closing date', _d),
      FieldDef('proof', 'Preuve de correction', 'Proof of correction', _m),
    ],
  ),
  TypeDef(
    type: 'measurement', fr: 'Relevé / mesure', en: 'Measurement', frPlural: 'Relevés et mesures', enPlural: 'Measurements',
    titleKey: 'label', refKey: 'number', parentType: 'visit',
    fields: [
      FieldDef('number', 'Numéro', 'Number', _t),
      FieldDef('label', 'Libellé', 'Label', _t, required: true),
      FieldDef('kind', 'Grandeur', 'Quantity', FieldKind.select, options: measurementKinds),
      FieldDef('value', 'Valeur', 'Value', FieldKind.decimal, required: true),
      FieldDef('unit', 'Unité', 'Unit', _t),
      FieldDef('expected', 'Valeur attendue / seuil', 'Expected / threshold', _t),
      FieldDef('measuredAt', 'Date et heure', 'Date and time', _t),
      FieldDef('instrument', 'Instrument utilisé', 'Instrument', _t),
      FieldDef('instrumentRef', 'Référence de l\'instrument', 'Instrument reference', _t),
      FieldDef('calibration', 'Étalonnage', 'Calibration', _t),
      FieldDef('conditions', 'Conditions de mesure', 'Measurement conditions', _m),
      FieldDef('comment', 'Commentaire', 'Comment', _m, dictation: true),
    ],
  ),
  TypeDef(
    type: 'photo', fr: 'Photographie', en: 'Photo', frPlural: 'Photographies', enPlural: 'Photos',
    titleKey: 'caption', refKey: 'number',
    fields: [
      FieldDef('number', 'Numéro', 'Number', _t),
      FieldDef('caption', 'Légende', 'Caption', _t),
      FieldDef('observation', 'Observation', 'Observation', _m, dictation: true),
      FieldDef('includeInReport', 'Intégrer au rapport', 'Include in report', FieldKind.boolean),
    ],
  ),
  TypeDef(
    type: 'document', fr: 'Document', en: 'Document', frPlural: 'Documents', enPlural: 'Documents',
    titleKey: 'name',
    fields: [
      FieldDef('name', 'Nom', 'Name', _t, required: true),
      FieldDef('category', 'Catégorie', 'Category', FieldKind.select, options: documentCategories),
      FieldDef('revision', 'Indice', 'Revision', _t),
      FieldDef('description', 'Description', 'Description', _m),
      FieldDef('isReference', 'Document de référence', 'Reference document', FieldKind.boolean),
      FieldDef('includeInAnnex', 'Joindre en annexe', 'Attach as appendix', FieldKind.boolean),
    ],
  ),
  TypeDef(
    type: 'plan_pin', fr: 'Repère sur plan', en: 'Plan marker', frPlural: 'Repères', enPlural: 'Markers',
    titleKey: 'label', refKey: 'number',
    fields: [
      FieldDef('number', 'Numéro', 'Number', FieldKind.integer),
      FieldDef('label', 'Libellé', 'Label', _t),
      FieldDef('note', 'Observation', 'Note', _m),
    ],
  ),
  TypeDef(
    type: 'report', fr: 'Rapport', en: 'Report', frPlural: 'Rapports', enPlural: 'Reports',
    titleKey: 'title', refKey: 'docRef', statusKey: 'status', parentType: 'visit',
    fields: [
      FieldDef('title', 'Titre du rapport', 'Report title', _t, required: true),
      FieldDef('docRef', 'Référence documentaire', 'Document reference', _t),
      FieldDef('kind', 'Type de rapport', 'Report type', FieldKind.select, options: reportKinds),
      FieldDef('level', 'Niveau de détail', 'Level of detail', FieldKind.select, options: reportLevels),
      FieldDef('status', 'Statut', 'Status', FieldKind.select, options: reportStatuses),
    ],
  ),
  // ---- Bibliothèques configurables ----
  TypeDef(
    type: 'room_type', fr: 'Type de local', en: 'Room type', frPlural: 'Types de locaux', enPlural: 'Room types',
    titleKey: 'name', library: true,
    fields: [
      FieldDef('name', 'Nom', 'Name', _t, required: true),
      FieldDef('defaultLots', 'Lots par défaut (codes)', 'Default lots (codes)', FieldKind.stringList),
      FieldDef('description', 'Description', 'Description', _m),
    ],
  ),
  TypeDef(
    type: 'lot_def', fr: 'Lot technique', en: 'Technical lot', frPlural: 'Lots techniques', enPlural: 'Technical lots',
    titleKey: 'name', refKey: 'code', library: true,
    fields: [
      FieldDef('code', 'Code', 'Code', _t, required: true),
      FieldDef('name', 'Intitulé', 'Name', _t, required: true),
      FieldDef('items', 'Points de contrôle types', 'Standard checkpoints', FieldKind.stringList),
    ],
  ),
  TypeDef(
    type: 'checklist', fr: 'Checklist', en: 'Checklist', frPlural: 'Checklists', enPlural: 'Checklists',
    titleKey: 'name', library: true,
    fields: [
      FieldDef('name', 'Nom', 'Name', _t, required: true),
      FieldDef('description', 'Description', 'Description', _m),
      FieldDef('validatedBy', 'Validée par (ingénieur)', 'Validated by (engineer)', _t),
      FieldDef('validatedOn', 'Date de validation', 'Validation date', _d),
    ],
  ),
  TypeDef(
    type: 'visit_template', fr: 'Modèle de visite', en: 'Visit template', frPlural: 'Modèles de visites', enPlural: 'Visit templates',
    titleKey: 'name', library: true,
    fields: [
      FieldDef('name', 'Nom', 'Name', _t, required: true),
      FieldDef('visitType', 'Type de visite', 'Visit type', FieldKind.select, options: visitTypes),
      FieldDef('rooms', 'Locaux (types)', 'Rooms (types)', FieldKind.stringList),
      FieldDef('lots', 'Lots (codes)', 'Lots (codes)', FieldKind.stringList),
      FieldDef('objectives', 'Objectifs', 'Objectives', _m),
      FieldDef('scope', 'Périmètre', 'Scope', _m),
    ],
  ),
  TypeDef(
    type: 'phrase', fr: 'Formulation', en: 'Phrase', frPlural: 'Formulations', enPlural: 'Phrases',
    titleKey: 'text', library: true,
    fields: [
      FieldDef('text', 'Formulation', 'Phrase', _m, required: true),
      FieldDef('textEn', 'Traduction anglaise', 'English translation', _m),
      FieldDef('category', 'Catégorie', 'Category', FieldKind.select, options: [
        Opt('observation', 'Observation', 'Observation'),
        Opt('diagnostic', 'Diagnostic', 'Diagnosis'),
        Opt('recommandation', 'Recommandation', 'Recommendation'),
        Opt('conclusion', 'Conclusion', 'Conclusion'),
      ]),
      FieldDef('lot', 'Lot', 'Lot', FieldKind.dynamicSelect, refType: 'lot_def'),
    ],
  ),
  TypeDef(
    type: 'standard', fr: 'Référentiel', en: 'Standard', frPlural: 'Référentiels', enPlural: 'Standards',
    titleKey: 'title', refKey: 'code', library: true,
    fields: [
      FieldDef('code', 'Code', 'Code', _t, required: true),
      FieldDef('title', 'Intitulé', 'Title', _t, required: true),
      FieldDef('edition', 'Édition', 'Edition', _t),
      FieldDef('scope', 'Domaine d\'application', 'Scope', _m),
      FieldDef('source', 'Source documentaire', 'Source', _t),
      FieldDef('note', 'Remarque', 'Note', _m),
    ],
  ),
  TypeDef(
    type: 'instrument', fr: 'Instrument de mesure', en: 'Instrument', frPlural: 'Instruments de mesure', enPlural: 'Instruments',
    titleKey: 'name', refKey: 'reference', library: true,
    fields: [
      FieldDef('name', 'Désignation', 'Name', _t, required: true),
      FieldDef('reference', 'Référence / n° de série', 'Reference / serial', _t),
      FieldDef('calibrationDate', 'Date d\'étalonnage', 'Calibration date', _d),
      FieldDef('calibrationRef', 'Certificat d\'étalonnage', 'Calibration certificate', _t),
    ],
  ),
];

/// Types pouvant porter des photographies via l'icône caméra.
const photoTargets = {'room', 'equipment', 'checkpoint', 'anomaly', 'measurement', 'visit', 'observation'};

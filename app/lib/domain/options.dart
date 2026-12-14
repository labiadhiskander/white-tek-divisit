import 'package:flutter/material.dart';
import '../core/i18n.dart';

class Opt {
  final String code;
  final String fr;
  final String en;
  final Color? color;
  const Opt(this.code, this.fr, this.en, [this.color]);
  String get label => tr(fr, en);
}

String optLabel(List<Opt> opts, String? code) {
  if (code == null || code.isEmpty) return '';
  for (final o in opts) {
    if (o.code == code) return o.label;
  }
  return code;
}

Color? optColor(List<Opt> opts, String? code) {
  for (final o in opts) {
    if (o.code == code) return o.color;
  }
  return null;
}

const kGreen = Color(0xFF1E8E3E);
const kOrange = Color(0xFFE8710A);
const kRed = Color(0xFFD93025);
const kGrey = Color(0xFF80868B);
const kBlue = Color(0xFF1A73E8);
const kPurple = Color(0xFF8E24AA);

/// Résultats des points de contrôle.
const checkResults = <Opt>[
  Opt('conforme', 'Conforme', 'Compliant', kGreen),
  Opt('non_conforme', 'Non conforme', 'Non-compliant', kRed),
  Opt('a_verifier', 'À vérifier', 'To be verified', kOrange),
  Opt('na', 'Non applicable', 'Not applicable', kGrey),
  Opt('non_controle', 'Non contrôlé', 'Not inspected', Color(0xFFBDC1C6)),
  Opt('info_manquante', 'Information manquante', 'Missing information', kPurple),
];

/// Criticité.
const criticalities = <Opt>[
  Opt('critique', 'Critique', 'Critical', kRed),
  Opt('majeure', 'Majeure', 'Major', Color(0xFFF4511E)),
  Opt('moderee', 'Modérée', 'Moderate', kOrange),
  Opt('mineure', 'Mineure', 'Minor', Color(0xFFF9AB00)),
  Opt('observation', 'Observation simple', 'Simple observation', kBlue),
];

int criticalityRank(String? c) {
  switch (c) {
    case 'critique':
      return 0;
    case 'majeure':
      return 1;
    case 'moderee':
      return 2;
    case 'mineure':
      return 3;
    case 'observation':
      return 4;
  }
  return 5;
}

/// Statuts des anomalies / réserves.
const anomalyStatuses = <Opt>[
  Opt('ouverte', 'Ouverte', 'Open', kRed),
  Opt('en_cours', 'En cours de traitement', 'In progress', kOrange),
  Opt('en_attente', 'En attente', 'On hold', kGrey),
  Opt('a_verifier', 'À vérifier', 'To be verified', kPurple),
  Opt('levee', 'Levée', 'Lifted', kGreen),
  Opt('cloturee', 'Clôturée', 'Closed', Color(0xFF137333)),
];
const openAnomalyStatuses = {'ouverte', 'en_cours', 'en_attente', 'a_verifier'};

/// Workflow documentaire.
const reportStatuses = <Opt>[
  Opt('brouillon', 'Brouillon', 'Draft', kGrey),
  Opt('redaction', 'En cours de rédaction', 'Being written', kBlue),
  Opt('a_verifier', 'À vérifier', 'To be checked', kOrange),
  Opt('a_approuver', 'À approuver', 'To be approved', kPurple),
  Opt('valide', 'Validé', 'Validated', kGreen),
  Opt('diffuse', 'Diffusé', 'Issued', Color(0xFF137333)),
  Opt('archive', 'Archivé', 'Archived', Color(0xFF5F6368)),
];

const visitStatuses = <Opt>[
  Opt('planifiee', 'Planifiée', 'Planned', kGrey),
  Opt('en_cours', 'En cours', 'In progress', kOrange),
  Opt('terminee', 'Terminée', 'Completed', kGreen),
];

const visitTypes = <Opt>[
  Opt('technique', 'Visite technique', 'Technical visit'),
  Opt('reconnaissance', 'Visite de reconnaissance', 'Reconnaissance visit'),
  Opt('releve', 'Relevé technique sur site', 'On-site survey'),
  Opt('prealable_etude', 'Visite préalable aux études', 'Pre-study visit'),
  Opt('diagnostic', 'Diagnostic d\'installation existante', 'Existing installation diagnosis'),
  Opt('inspection', 'Inspection technique', 'Technical inspection'),
  Opt('audit', 'Audit interne', 'Internal audit'),
  Opt('avant_travaux', 'Visite avant travaux', 'Pre-works visit'),
  Opt('chantier', 'Visite de chantier', 'Site works visit'),
  Opt('reception', 'Visite de réception', 'Acceptance visit'),
  Opt('opr', 'Opérations préalables à la réception (OPR)', 'Pre-acceptance inspection'),
  Opt('levee_reserves', 'Suivi / levée des réserves', 'Snag follow-up'),
  Opt('maintenance', 'Visite de maintenance', 'Maintenance visit'),
  Opt('etat_lieux', 'État des lieux technique', 'Technical condition survey'),
  Opt('photo', 'Compte rendu photographique', 'Photographic report'),
  Opt('mesures', 'Campagne de mesures', 'Measurement campaign'),
  Opt('contradictoire', 'Visite contradictoire', 'Joint inspection'),
];

const projectPhases = <Opt>[
  Opt('faisabilite', 'Faisabilité', 'Feasibility'),
  Opt('esq', 'Esquisse', 'Sketch'),
  Opt('aps', 'APS', 'Preliminary design'),
  Opt('apd', 'APD', 'Detailed design'),
  Opt('pro', 'PRO', 'Project'),
  Opt('dce', 'DCE', 'Tender documents'),
  Opt('act', 'ACT', 'Contract award'),
  Opt('exe', 'EXE / VISA', 'Execution'),
  Opt('det', 'DET (suivi de chantier)', 'Works supervision'),
  Opt('opr', 'OPR / AOR', 'Acceptance'),
  Opt('exploitation', 'Exploitation', 'Operation'),
];

const missionTypes = <Opt>[
  Opt('moe', 'Maîtrise d\'œuvre', 'Project management'),
  Opt('amo', 'Assistance à maîtrise d\'ouvrage', 'Owner assistance'),
  Opt('audit', 'Audit / diagnostic', 'Audit / diagnosis'),
  Opt('expertise', 'Expertise technique', 'Technical expertise'),
  Opt('etude', 'Étude de faisabilité', 'Feasibility study'),
  Opt('exploitation', 'Assistance exploitation', 'Operations support'),
];

const conditionStates = <Opt>[
  Opt('bon', 'Bon état', 'Good', kGreen),
  Opt('moyen', 'État moyen', 'Fair', kOrange),
  Opt('mauvais', 'Mauvais état', 'Poor', kRed),
  Opt('hs', 'Hors service', 'Out of service', Color(0xFF7B1FA2)),
  Opt('inconnu', 'Non évalué', 'Not assessed', kGrey),
];

/// Nature de l'information (distinction exigée dans les rapports).
const observationNatures = <Opt>[
  Opt('visuel', 'Constat visuel', 'Visual finding'),
  Opt('mesure', 'Mesure réalisée', 'Measurement'),
  Opt('declaratif', 'Information déclarative', 'Declared information'),
  Opt('conclusion', 'Conclusion technique', 'Technical conclusion'),
];

const roles = <Opt>[
  Opt('admin', 'Administrateur', 'Administrator'),
  Opt('ingenieur', 'Ingénieur', 'Engineer'),
  Opt('technicien', 'Technicien', 'Technician'),
  Opt('verificateur', 'Vérificateur', 'Checker'),
  Opt('approbateur', 'Approbateur', 'Approver'),
  Opt('lecteur', 'Lecteur', 'Reader'),
];

const documentCategories = <Opt>[
  Opt('plan', 'Plan', 'Drawing'),
  Opt('schema', 'Schéma électrique / synoptique', 'Diagram'),
  Opt('notice', 'Notice technique', 'Technical manual'),
  Opt('maintenance', 'Rapport de maintenance', 'Maintenance report'),
  Opt('doe', 'DOE / dossier technique', 'As-built file'),
  Opt('photo', 'Image', 'Image'),
  Opt('autre', 'Autre', 'Other'),
];

const reportKinds = <Opt>[
  Opt('cr_visite', 'Compte rendu de visite', 'Visit minutes'),
  Opt('rapport_technique', 'Rapport de visite technique', 'Technical visit report'),
  Opt('releves', 'Rapport de relevés sur site', 'On-site survey report'),
  Opt('photographique', 'Rapport photographique', 'Photographic report'),
  Opt('diagnostic', 'Rapport de diagnostic préliminaire', 'Preliminary diagnosis report'),
  Opt('inspection', 'Rapport d\'inspection', 'Inspection report'),
  Opt('audit', 'Rapport d\'audit interne', 'Internal audit report'),
  Opt('etat_lieux', 'Rapport d\'état des lieux', 'Condition survey report'),
  Opt('reserves', 'Rapport de suivi des réserves', 'Snag-list report'),
  Opt('reception', 'Rapport de visite de réception', 'Acceptance visit report'),
];

const reportLevels = <Opt>[
  Opt('synthetique', 'Rapport synthétique', 'Summary report'),
  Opt('standard', 'Compte rendu standard', 'Standard report'),
  Opt('detaille', 'Rapport technique détaillé', 'Detailed technical report'),
  Opt('photo', 'Rapport photographique uniquement', 'Photographic report only'),
];

const photoLayouts = <Opt>[
  Opt('row', 'Une photographie par ligne', 'One photo per row'),
  Opt('two', 'Deux photographies côte à côte', 'Two photos side by side'),
  Opt('left', 'Photo à gauche, commentaire à droite', 'Photo left, comment right'),
  Opt('full', 'Photographie pleine largeur', 'Full-width photo'),
  Opt('beforeafter', 'Comparaison avant / après', 'Before / after comparison'),
];

/// Unités de mesure proposées.
const measurementUnits = <String>[
  'mm', 'cm', 'm', 'm²', 'm³', 'V', 'A', 'W', 'kW', 'MW', 'kVA', 'cos φ',
  '°C', '%HR', 'lux', 'm³/h', 'Pa', 'bar', 'dB(A)', 'Ω', 'Ah', 'min', 'h',
  'baies', 'u', '%',
];

const measurementKinds = <Opt>[
  Opt('dimension', 'Dimension', 'Dimension'),
  Opt('surface', 'Surface', 'Area'),
  Opt('volume', 'Volume', 'Volume'),
  Opt('tension', 'Tension', 'Voltage'),
  Opt('intensite', 'Intensité', 'Current'),
  Opt('puissance', 'Puissance', 'Power'),
  Opt('cosphi', 'Facteur de puissance', 'Power factor'),
  Opt('temperature', 'Température', 'Temperature'),
  Opt('humidite', 'Humidité relative', 'Relative humidity'),
  Opt('eclairement', 'Éclairement', 'Illuminance'),
  Opt('debit_air', 'Débit d\'air', 'Air flow'),
  Opt('pression', 'Pression', 'Pressure'),
  Opt('bruit', 'Niveau sonore', 'Sound level'),
  Opt('terre', 'Résistance de terre', 'Earth resistance'),
  Opt('batterie', 'Capacité batteries', 'Battery capacity'),
  Opt('autonomie', 'Autonomie', 'Autonomy'),
  Opt('nb_baies', 'Nombre de baies', 'Number of racks'),
  Opt('nb_equipements', 'Nombre d\'équipements', 'Number of devices'),
  Opt('occupation', 'Taux d\'occupation', 'Occupancy rate'),
  Opt('autre', 'Autre', 'Other'),
];

const defaultUnitForKind = <String, String>{
  'dimension': 'm', 'surface': 'm²', 'volume': 'm³', 'tension': 'V',
  'intensite': 'A', 'puissance': 'kW', 'cosphi': 'cos φ', 'temperature': '°C',
  'humidite': '%HR', 'eclairement': 'lux', 'debit_air': 'm³/h', 'pression': 'Pa',
  'bruit': 'dB(A)', 'terre': 'Ω', 'batterie': 'Ah', 'autonomie': 'min',
  'nb_baies': 'baies', 'nb_equipements': 'u', 'occupation': '%',
};

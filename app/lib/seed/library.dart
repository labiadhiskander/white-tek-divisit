// Bibliothèques initiales (modifiables par l'utilisateur dans l'application).
// Les checklists sont des trames de contrôle génériques : elles ne reproduisent
// aucun texte normatif et doivent être validées par un ingénieur compétent
// avant toute utilisation contractuelle.

class LotSeed {
  final String code;
  final String name;
  final String nameEn;
  final String criterion;
  final List<String> items;
  const LotSeed(this.code, this.name, this.nameEn, this.criterion, this.items);
}

const lotSeeds = <LotSeed>[
  LotSeed('L01', 'Génie civil et bâtiment', 'Civil works and building',
      'Contrôle visuel : état, intégrité, absence de désordre apparent ; documents disponibles.', [
    'Structure', 'Murs', 'Cloisons', 'Sols', 'Plafonds', 'Faux plafonds', 'Faux planchers techniques',
    'Portes', 'Portes coupe-feu', 'Étanchéité', 'Infiltrations', 'Fissures', 'Traversées techniques',
    'Calfeutrements coupe-feu', 'Cheminements', 'Accessibilité', 'Charges admissibles documentées',
    'État des revêtements',
  ]),
  LotSeed('L02', 'Courants forts CFO', 'High-voltage / power (CFO)',
      'Contrôle visuel et documentaire ; repérage présent ; absence d\'échauffement ou de dégradation apparente.', [
    'Alimentation électrique', 'Tableaux électriques', 'TGBT', 'Tableaux divisionnaires', 'Disjoncteurs',
    'Transformateurs', 'Distribution électrique', 'Chemins de câbles', 'Protections électriques',
    'Mise à la terre', 'Liaisons équipotentielles', 'Repérage', 'Prises de courant', 'Éclairage normal',
    'Éclairage de sécurité', 'BAES', 'Mesures électriques', 'Distribution A et B',
  ]),
  LotSeed('L03', 'Énergie secourue', 'Backup power',
      'Contrôle visuel, relevé des indications de l\'équipement, consultation des registres de maintenance.', [
    'Onduleurs UPS', 'Batteries', 'Ateliers d\'énergie 48 V', 'Redresseurs', 'Groupes électrogènes',
    'Inverseurs de sources', 'ATS', 'STS', 'Réservoirs de carburant', 'Autonomie', 'Redondance',
    'Puissance nominale', 'Puissance disponible', 'Charge actuelle', 'Historique de maintenance',
    'Alarmes', 'État des équipements',
  ]),
  LotSeed('L04', 'Courants faibles et télécommunications', 'Low current and telecom',
      'Contrôle visuel : organisation, repérage, séparation, capacités disponibles.', [
    'Baies informatiques', 'Baies télécoms', 'Câblage cuivre', 'Fibres optiques', 'Tiroirs optiques',
    'Brassage', 'Répartiteurs', 'Chemins de câbles CFA', 'Équipements actifs', 'Distribution réseau',
    'Adduction télécom', 'Diversité des cheminements', 'Repérage', 'Séparation CFO/CFA',
    'Réserves de capacité',
  ]),
  LotSeed('L05', 'Climatisation, ventilation et CVC', 'HVAC',
      'Contrôle visuel, relevé des consignes et mesures, consultation des registres.', [
    'Climatiseurs de précision', 'CRAC', 'CRAH', 'Unités InRow', 'Groupes froids', 'Unités extérieures',
    'CTA', 'Ventilation mécanique', 'Pompes', 'Réseaux hydrauliques', 'Tuyauteries frigorifiques',
    'Condensats', 'Filtres', 'Température', 'Humidité', 'Débit d\'air', 'Pression différentielle',
    'Puissance frigorifique', 'Confinement des allées', 'Redondance', 'Alarmes', 'Maintenance',
  ]),
  LotSeed('L06', 'Sécurité incendie et extinction', 'Fire safety and suppression',
      'Contrôle visuel et documentaire ; présence et état apparent ; registres de vérification.', [
    'Détection incendie', 'SSI', 'CMSI', 'Détection précoce', 'Détecteurs', 'Déclencheurs manuels',
    'Alarmes', 'Extinction automatique', 'Extinction par gaz', 'Bouteilles de gaz', 'Réseaux de diffusion',
    'Buses', 'Signalisation', 'Compartimentage', 'Désenfumage', 'Étanchéité des locaux',
    'Moyens de première intervention', 'Documents de maintenance',
  ]),
  LotSeed('L07', 'Sûreté et sécurité physique', 'Physical security',
      'Contrôle visuel et fonctionnel lorsque autorisé par l\'exploitant.', [
    'Contrôle d\'accès', 'Badges', 'Vidéosurveillance', 'Détection intrusion', 'Sas de sécurité',
    'Serrures', 'Portes sécurisées', 'Gestion des visiteurs', 'Protection périmétrique',
  ]),
  LotSeed('L08', 'Supervision et GTB/GTC/DCIM', 'Monitoring and BMS/DCIM',
      'Consultation des interfaces de supervision avec l\'exploitant ; remontées et historisation.', [
    'Supervision technique', 'GTB', 'GTC', 'DCIM', 'Capteurs', 'Alarmes', 'Remontées d\'informations',
    'Historisation', 'Interfaces', 'Disponibilité des données', 'Communication des équipements',
  ]),
  LotSeed('L09', 'Éclairage', 'Lighting',
      'Contrôle visuel ; mesure d\'éclairement au luxmètre comparée à la valeur attendue du référentiel retenu.', [
    'Type de luminaires', 'Nombre de luminaires', 'Technologie', 'Puissance', 'État',
    'Niveau d\'éclairement mesuré', 'Uniformité', 'Commandes', 'Éclairage de secours',
    'Accessibilité pour maintenance',
  ]),
  LotSeed('L10', 'Environnement et risques', 'Environment and risks',
      'Identification visuelle des risques ; aucune conclusion sans diagnostic spécialisé lorsque requis.', [
    'Risque d\'inondation', 'Risque de fuite d\'eau', 'Risque thermique', 'Poussières', 'Corrosion',
    'Vibrations', 'Bruit', 'Risques liés aux travaux',
    'Présence éventuelle de matériaux nécessitant un diagnostic spécialisé', 'Contraintes environnementales',
  ]),
  LotSeed('L11', 'Exploitation et maintenance', 'Operation and maintenance',
      'Contrôle documentaire : existence, mise à jour et disponibilité des documents.', [
    'Procédures d\'exploitation', 'Plans de maintenance', 'Contrats de maintenance', 'Registres',
    'Rapports d\'intervention', 'Essais périodiques', 'Disponibilité des pièces de rechange',
    'Documentation technique', 'Gestion des incidents',
  ]),
];

/// Points de contrôle comportant une mesure : unité attendue.
const measuredItems = <String, String>{
  'Niveau d\'éclairement mesuré': 'lux',
  'Uniformité': '',
  'Température': '°C',
  'Humidité': '%HR',
  'Débit d\'air': 'm³/h',
  'Pression différentielle': 'Pa',
  'Mesures électriques': 'V',
  'Mise à la terre': 'Ω',
  'Autonomie': 'min',
  'Charge actuelle': '%',
  'Puissance disponible': 'kW',
  'Puissance nominale': 'kVA',
  'Puissance frigorifique': 'kW',
  'Bruit': 'dB(A)',
};

const _all = ['L01', 'L02', 'L03', 'L04', 'L05', 'L06', 'L07', 'L08', 'L09', 'L10', 'L11'];

const roomTypeSeeds = <String, List<String>>{
  'Salle informatique Data Hall': _all,
  'Local production': ['L01', 'L02', 'L05', 'L06', 'L09', 'L10'],
  'Local télécom': ['L01', 'L02', 'L04', 'L05', 'L06', 'L07', 'L09', 'L10'],
  'Local technique': ['L01', 'L02', 'L05', 'L06', 'L09', 'L10'],
  'Local énergie': ['L01', 'L02', 'L03', 'L05', 'L06', 'L08', 'L09', 'L10', 'L11'],
  'Local batteries': ['L01', 'L02', 'L03', 'L05', 'L06', 'L09', 'L10'],
  'Local onduleurs UPS': ['L01', 'L02', 'L03', 'L05', 'L06', 'L08', 'L09', 'L11'],
  'Local TGBT': ['L01', 'L02', 'L06', 'L08', 'L09', 'L10', 'L11'],
  'Local HTA': ['L01', 'L02', 'L06', 'L07', 'L09', 'L10', 'L11'],
  'Local transformateurs': ['L01', 'L02', 'L05', 'L06', 'L09', 'L10'],
  'Local groupes électrogènes': ['L01', 'L02', 'L03', 'L05', 'L06', 'L09', 'L10', 'L11'],
  'Local distribution électrique': ['L01', 'L02', 'L06', 'L09'],
  'Local climatisation': ['L01', 'L02', 'L05', 'L06', 'L08', 'L09', 'L10', 'L11'],
  'Local production frigorifique': ['L01', 'L02', 'L05', 'L06', 'L08', 'L09', 'L10', 'L11'],
  'Local pompes': ['L01', 'L02', 'L05', 'L09', 'L10'],
  'Local CTA': ['L01', 'L02', 'L05', 'L06', 'L09'],
  'Local gaz d\'extinction': ['L01', 'L02', 'L06', 'L09', 'L10', 'L11'],
  'Local SSI': ['L01', 'L02', 'L06', 'L08', 'L09'],
  'Local supervision': ['L01', 'L02', 'L04', 'L08', 'L09'],
  'Local GTB/GTC': ['L01', 'L02', 'L04', 'L08', 'L09'],
  'Local sécurité': ['L01', 'L02', 'L07', 'L09'],
  'Local opérateurs télécoms': ['L01', 'L02', 'L04', 'L05', 'L06', 'L07', 'L09'],
  'Meet-Me Room': ['L01', 'L02', 'L04', 'L05', 'L06', 'L07', 'L08', 'L09'],
  'Local stockage': ['L01', 'L06', 'L09', 'L10'],
  'Local maintenance': ['L01', 'L02', 'L09', 'L11'],
  'Salle blanche': ['L01', 'L02', 'L05', 'L06', 'L08', 'L09', 'L10', 'L11'],
  'Sas d\'accès': ['L01', 'L07', 'L09'],
  'Circulations techniques': ['L01', 'L02', 'L04', 'L06', 'L09'],
  'Terrasse technique': ['L01', 'L02', 'L05', 'L10'],
  'Toiture': ['L01', 'L05', 'L10'],
  'Espaces extérieurs': ['L01', 'L03', 'L07', 'L10'],
};

class StandardSeed {
  final String code;
  final String title;
  final String scope;
  const StandardSeed(this.code, this.title, this.scope);
}

/// Référentiels : seules les identifications sont saisies (aucune reproduction de texte).
/// L'édition applicable doit être renseignée par l'utilisateur.
const standardSeeds = <StandardSeed>[
  StandardSeed('Uptime Tier', 'Uptime Institute — Tier Standard: Topology', 'Data centers — niveaux de disponibilité'),
  StandardSeed('EN 50600', 'Série EN 50600 — Installations et infrastructures des centres de traitement de données', 'Data centers'),
  StandardSeed('ISO/IEC 22237', 'Série ISO/IEC 22237 — Installations et infrastructures des centres de données', 'Data centers'),
  StandardSeed('ISO/IEC 27001', 'ISO/IEC 27001 — Systèmes de management de la sécurité de l\'information', 'Sécurité de l\'information'),
  StandardSeed('ISO 19011', 'ISO 19011 — Lignes directrices pour l\'audit des systèmes de management', 'Méthodologie d\'audit'),
  StandardSeed('NF C 15-100', 'NF C 15-100 — Installations électriques à basse tension', 'Électricité BT'),
  StandardSeed('NF C 13-100', 'NF C 13-100 — Postes de livraison HTA', 'Électricité HTA'),
  StandardSeed('NF C 13-200', 'NF C 13-200 — Installations électriques à haute tension', 'Électricité HT'),
  StandardSeed('NF EN 12464-1', 'NF EN 12464-1 — Éclairage des lieux de travail intérieurs', 'Éclairage'),
  StandardSeed('NF EN 15004', 'Série NF EN 15004 — Installations fixes de lutte contre l\'incendie à gaz', 'Extinction automatique à gaz'),
  StandardSeed('APSAD', 'Référentiels APSAD applicables (à préciser : R7, R13, D…)', 'Sécurité incendie et sûreté'),
  StandardSeed('ISO 14644', 'Série ISO 14644 — Salles propres et environnements maîtrisés apparentés', 'Salles blanches'),
  StandardSeed('CLIENT', 'Exigences spécifiques du client', 'Selon cahier des charges client'),
];

class PhraseSeed {
  final String fr;
  final String en;
  final String category;
  final String lot;
  const PhraseSeed(this.fr, this.en, this.category, [this.lot = '']);
}

const phraseSeeds = <PhraseSeed>[
  PhraseSeed('Présence d\'une traversée technique non calfeutrée.', 'Unsealed technical penetration observed.', 'observation', 'L01'),
  PhraseSeed('Absence de repérage sur le tableau électrique.', 'No labelling on the electrical panel.', 'observation', 'L02'),
  PhraseSeed('État général satisfaisant lors de la visite.', 'General condition satisfactory at the time of the visit.', 'observation'),
  PhraseSeed('Présence de traces d\'infiltration.', 'Signs of water infiltration observed.', 'observation', 'L01'),
  PhraseSeed('Documentation technique non disponible lors de la visite.', 'Technical documentation not available during the visit.', 'observation', 'L11'),
  PhraseSeed('Vérification complémentaire nécessaire.', 'Further verification required.', 'recommandation'),
  PhraseSeed('Capacité de réserve à confirmer par une étude spécifique.', 'Spare capacity to be confirmed by a specific study.', 'diagnostic'),
  PhraseSeed('Chemins de câbles saturés, sans réserve de capacité apparente.', 'Cable trays saturated, no apparent spare capacity.', 'observation', 'L04'),
  PhraseSeed('Absence de séparation physique entre courants forts et courants faibles.', 'No physical separation between power and data cabling.', 'observation', 'L04'),
  PhraseSeed('Porte coupe-feu maintenue ouverte par un dispositif non asservi.', 'Fire door held open by a non-controlled device.', 'observation', 'L01'),
  PhraseSeed('BAES hors service ou voyant de défaut allumé.', 'Emergency lighting unit faulty or fault indicator on.', 'observation', 'L09'),
  PhraseSeed('Niveau d\'éclairement mesuré inférieur à la valeur attendue.', 'Measured illuminance below the expected value.', 'diagnostic', 'L09'),
  PhraseSeed('Filtres encrassés nécessitant un remplacement.', 'Clogged filters requiring replacement.', 'observation', 'L05'),
  PhraseSeed('Absence de confinement des allées chaudes / froides.', 'No hot/cold aisle containment.', 'observation', 'L05'),
  PhraseSeed('Registre de maintenance non présenté.', 'Maintenance log not presented.', 'observation', 'L11'),
  PhraseSeed('Bouteilles de gaz d\'extinction : date de dernière vérification non visible.', 'Suppression gas cylinders: last inspection date not visible.', 'observation', 'L06'),
  PhraseSeed('Étanchéité du local à vérifier par un essai d\'intégrité (door fan test).', 'Room tightness to be verified by an integrity (door fan) test.', 'recommandation', 'L06'),
  PhraseSeed('Information déclarée par l\'exploitant, non vérifiée sur site.', 'Information declared by the operator, not verified on site.', 'observation'),
  PhraseSeed('Mettre en place un repérage conforme des départs et des câbles.', 'Install compliant labelling of outgoing feeders and cables.', 'recommandation', 'L02'),
  PhraseSeed('Procéder au calfeutrement coupe-feu des traversées avec un procédé justifié.', 'Fire-stop penetrations using a certified system.', 'recommandation', 'L01'),
  PhraseSeed('Faire réaliser une étude de capacité électrique et frigorifique.', 'Commission an electrical and cooling capacity study.', 'recommandation'),
  PhraseSeed('Présence éventuelle de matériaux nécessitant un diagnostic spécialisé ; aucune conclusion ne peut être portée sans repérage par un opérateur certifié.', 'Possible presence of materials requiring specialised diagnosis; no conclusion can be drawn without a survey by a certified operator.', 'observation', 'L10'),
  PhraseSeed('Les constats du présent rapport reposent sur une visite visuelle et ne constituent pas une vérification réglementaire.', 'The findings in this report are based on a visual inspection and do not constitute a regulatory verification.', 'conclusion'),
  PhraseSeed('Au regard des éléments observés, l\'installation appelle les actions prioritaires listées au plan d\'action.', 'In view of the findings, the installation requires the priority actions listed in the action plan.', 'conclusion'),
];

class VisitTemplateSeed {
  final String name;
  final String visitType;
  final List<String> rooms;
  final List<String> lots;
  const VisitTemplateSeed(this.name, this.visitType, this.rooms, this.lots);
}

const visitTemplateSeeds = <VisitTemplateSeed>[
  VisitTemplateSeed('Visite technique Data Center complète', 'technique',
      ['Salle informatique Data Hall', 'Local télécom', 'Local énergie', 'Local onduleurs UPS', 'Local batteries', 'Local TGBT', 'Local climatisation', 'Local gaz d\'extinction', 'Local groupes électrogènes', 'Meet-Me Room'], _all),
  VisitTemplateSeed('Visite local télécom', 'technique', ['Local télécom'], ['L01', 'L02', 'L04', 'L05', 'L06', 'L07', 'L09', 'L10']),
  VisitTemplateSeed('Visite local énergie', 'technique', ['Local énergie'], ['L01', 'L02', 'L03', 'L05', 'L06', 'L08', 'L09', 'L10', 'L11']),
  VisitTemplateSeed('Visite local climatisation', 'technique', ['Local climatisation'], ['L01', 'L02', 'L05', 'L06', 'L08', 'L09', 'L10', 'L11']),
  VisitTemplateSeed('Visite local gaz d\'extinction', 'technique', ['Local gaz d\'extinction'], ['L01', 'L06', 'L09', 'L11']),
  VisitTemplateSeed('Visite salle informatique', 'technique', ['Salle informatique Data Hall'], _all),
  VisitTemplateSeed('Visite salle blanche', 'technique', ['Salle blanche', 'Sas d\'accès', 'Local CTA'], ['L01', 'L02', 'L05', 'L06', 'L08', 'L09', 'L10', 'L11']),
  VisitTemplateSeed('Visite préalable à une étude de faisabilité', 'prealable_etude', ['Local technique', 'Local énergie', 'Espaces extérieurs'], ['L01', 'L02', 'L03', 'L05', 'L10']),
  VisitTemplateSeed('Visite APS', 'prealable_etude', ['Local technique'], ['L01', 'L02', 'L03', 'L04', 'L05', 'L06']),
  VisitTemplateSeed('Visite APD', 'prealable_etude', ['Local technique'], ['L01', 'L02', 'L03', 'L04', 'L05', 'L06', 'L07', 'L08']),
  VisitTemplateSeed('Visite préalable au DCE', 'avant_travaux', ['Local technique'], _all),
  VisitTemplateSeed('Visite de chantier', 'chantier', ['Local technique'], ['L01', 'L02', 'L04', 'L05', 'L06', 'L10']),
  VisitTemplateSeed('Visite OPR', 'opr', ['Local technique'], _all),
  VisitTemplateSeed('Visite de réception', 'reception', ['Local technique'], _all),
  VisitTemplateSeed('Visite de levée des réserves', 'levee_reserves', [], []),
  VisitTemplateSeed('Audit interne d\'infrastructure', 'audit', ['Salle informatique Data Hall', 'Local énergie', 'Local climatisation'], _all),
  VisitTemplateSeed('Relevé technique personnalisé', 'releve', [], []),
];

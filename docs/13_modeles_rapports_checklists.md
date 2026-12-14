# Modèles de rapports, checklists et bibliothèques

## Structure documentaire des rapports
Chaque rapport est généré à partir d'un modèle unique (`ReportModel`) rendu en PDF (texte sélectionnable) et en DOCX
(modifiable dans Word) : mêmes sections, même numérotation.

Pages d'en-tête : page de garde (logos, titre, références projet/visite, indice, date, statut, confidentialité ; bandeau
« DONNÉES FICTIVES » pour la démonstration), fiche documentaire, tableau d'approbation (Rédaction / Vérification /
Approbation avec signatures), historique des indices, sommaire paginé.

Sections (activables une à une dans l'écran du rapport) :

| N° | Section | Contenu |
|---|---|---|
| 1 | Objet de la visite | objectifs |
| 2 | Périmètre et limites | périmètre, contraintes, conditions d'accès, sécurité |
| 3 | Participants | tableau nom / société / fonction / contact |
| 4 | Documents de référence | documents du projet marqués « référence » et références saisies |
| 5 | Présentation du site | adresse, sites, bâtiments, niveaux |
| 6 | Description des locaux | dimensions, surface, usage, état |
| 7 | Synthèse générale | compteurs par résultat et par criticité, synthèse rédigée |
| 8 | Constats par local et par lot | tableaux des points de contrôle (filtrés selon le niveau de détail) |
| 9 | Relevés et mesures | valeur, unité, valeur attendue, instrument, étalonnage, conditions, formule de calcul |
| 10 | Équipements | inventaire (fabricant, modèle, n° de série, puissance, état) |
| 11 | Reportage photographique | selon la mise en page choisie |
| 12 | Anomalies et réserves | tableau trié par criticité + photos avant / après |
| 13 | Recommandations | recommandations des constats |
| 14 | Plan d'actions | responsable, échéance, statut |
| 15 | Conclusion | conclusion, actions, prochaine visite |
| 16 | Annexes | documents marqués « annexe » |
| 17 | Signatures et validations | tableau d'approbation + mention eIDAS |

Mentions systématiques : avertissement indiquant que le rapport ne vaut pas certification de conformité et que les
références normatives sont citées à titre d'identification ; mention sur les signatures manuscrites numérisées
(non qualifiées au sens du règlement eIDAS).

### Niveaux de détail
| Niveau | Sections | Constats |
|---|---|---|
| Synthétique | objet, périmètre, participants, synthèse, anomalies, recommandations, plan d'actions, conclusion, signatures | — |
| Standard | toutes sauf annexes | points contrôlés (hors NA / non contrôlés sans observation) |
| Détaillé | toutes | tous les points, y compris NA, avec observations |
| Photographique | objet, photos, signatures | — |

### Mises en page des photographies
Une par ligne · deux côte à côte · photo à gauche / commentaire à droite · pleine largeur · avant / après.
Les photos sont recompressées pour le rapport (1024, 1600 ou 2400 px) ; les originaux restent intacts et sont fournis dans l'export ZIP.
Les lignes de photos ne sont jamais coupées entre deux pages ; les en-têtes de tableaux sont répétés.

### Types de rapports
Compte rendu de visite · Rapport de visite technique · Rapport de relevés sur site · Rapport photographique · Rapport de
diagnostic préliminaire · Rapport d'inspection · Rapport d'audit interne · Rapport d'état des lieux · Rapport de suivi des
réserves · Rapport de visite de réception.

## Lots techniques et points de contrôle (bibliothèque initiale)

Trames génériques de contrôle, rédigées pour DiVisit : elles ne reproduisent aucun texte normatif et doivent être
adaptées et validées par un ingénieur compétent. Modifiables dans Bibliothèque › Lots.

### L01 — Génie civil et bâtiment

*Critère par défaut :* Contrôle visuel : état, intégrité, absence de désordre apparent ; documents disponibles.

1. Structure
2. Murs
3. Cloisons
4. Sols
5. Plafonds
6. Faux plafonds
7. Faux planchers techniques
8. Portes
9. Portes coupe-feu
10. Étanchéité
11. Infiltrations
12. Fissures
13. Traversées techniques
14. Calfeutrements coupe-feu
15. Cheminements
16. Accessibilité
17. Charges admissibles documentées
18. État des revêtements

### L02 — Courants forts CFO

*Critère par défaut :* Contrôle visuel et documentaire ; repérage présent ; absence d'échauffement ou de dégradation apparente.

1. Alimentation électrique
2. Tableaux électriques
3. TGBT
4. Tableaux divisionnaires
5. Disjoncteurs
6. Transformateurs
7. Distribution électrique
8. Chemins de câbles
9. Protections électriques
10. Mise à la terre — mesure (Ω)
11. Liaisons équipotentielles
12. Repérage
13. Prises de courant
14. Éclairage normal
15. Éclairage de sécurité
16. BAES
17. Mesures électriques — mesure (V)
18. Distribution A et B

### L03 — Énergie secourue

*Critère par défaut :* Contrôle visuel, relevé des indications de l'équipement, consultation des registres de maintenance.

1. Onduleurs UPS
2. Batteries
3. Ateliers d'énergie 48 V
4. Redresseurs
5. Groupes électrogènes
6. Inverseurs de sources
7. ATS
8. STS
9. Réservoirs de carburant
10. Autonomie — mesure (min)
11. Redondance
12. Puissance nominale — mesure (kVA)
13. Puissance disponible — mesure (kW)
14. Charge actuelle — mesure (%)
15. Historique de maintenance
16. Alarmes
17. État des équipements

### L04 — Courants faibles et télécommunications

*Critère par défaut :* Contrôle visuel : organisation, repérage, séparation, capacités disponibles.

1. Baies informatiques
2. Baies télécoms
3. Câblage cuivre
4. Fibres optiques
5. Tiroirs optiques
6. Brassage
7. Répartiteurs
8. Chemins de câbles CFA
9. Équipements actifs
10. Distribution réseau
11. Adduction télécom
12. Diversité des cheminements
13. Repérage
14. Séparation CFO/CFA
15. Réserves de capacité

### L05 — Climatisation, ventilation et CVC

*Critère par défaut :* Contrôle visuel, relevé des consignes et mesures, consultation des registres.

1. Climatiseurs de précision
2. CRAC
3. CRAH
4. Unités InRow
5. Groupes froids
6. Unités extérieures
7. CTA
8. Ventilation mécanique
9. Pompes
10. Réseaux hydrauliques
11. Tuyauteries frigorifiques
12. Condensats
13. Filtres
14. Température — mesure (°C)
15. Humidité — mesure (%HR)
16. Débit d'air — mesure (m³/h)
17. Pression différentielle — mesure (Pa)
18. Puissance frigorifique — mesure (kW)
19. Confinement des allées
20. Redondance
21. Alarmes
22. Maintenance

### L06 — Sécurité incendie et extinction

*Critère par défaut :* Contrôle visuel et documentaire ; présence et état apparent ; registres de vérification.

1. Détection incendie
2. SSI
3. CMSI
4. Détection précoce
5. Détecteurs
6. Déclencheurs manuels
7. Alarmes
8. Extinction automatique
9. Extinction par gaz
10. Bouteilles de gaz
11. Réseaux de diffusion
12. Buses
13. Signalisation
14. Compartimentage
15. Désenfumage
16. Étanchéité des locaux
17. Moyens de première intervention
18. Documents de maintenance

### L07 — Sûreté et sécurité physique

*Critère par défaut :* Contrôle visuel et fonctionnel lorsque autorisé par l'exploitant.

1. Contrôle d'accès
2. Badges
3. Vidéosurveillance
4. Détection intrusion
5. Sas de sécurité
6. Serrures
7. Portes sécurisées
8. Gestion des visiteurs
9. Protection périmétrique

### L08 — Supervision et GTB/GTC/DCIM

*Critère par défaut :* Consultation des interfaces de supervision avec l'exploitant ; remontées et historisation.

1. Supervision technique
2. GTB
3. GTC
4. DCIM
5. Capteurs
6. Alarmes
7. Remontées d'informations
8. Historisation
9. Interfaces
10. Disponibilité des données
11. Communication des équipements

### L09 — Éclairage

*Critère par défaut :* Contrôle visuel ; mesure d'éclairement au luxmètre comparée à la valeur attendue du référentiel retenu.

1. Type de luminaires
2. Nombre de luminaires
3. Technologie
4. Puissance
5. État
6. Niveau d'éclairement mesuré — mesure (lux)
7. Uniformité — mesure ()
8. Commandes
9. Éclairage de secours
10. Accessibilité pour maintenance

### L10 — Environnement et risques

*Critère par défaut :* Identification visuelle des risques ; aucune conclusion sans diagnostic spécialisé lorsque requis.

1. Risque d'inondation
2. Risque de fuite d'eau
3. Risque thermique
4. Poussières
5. Corrosion
6. Vibrations
7. Bruit — mesure (dB(A))
8. Risques liés aux travaux
9. Présence éventuelle de matériaux nécessitant un diagnostic spécialisé
10. Contraintes environnementales

### L11 — Exploitation et maintenance

*Critère par défaut :* Contrôle documentaire : existence, mise à jour et disponibilité des documents.

1. Procédures d'exploitation
2. Plans de maintenance
3. Contrats de maintenance
4. Registres
5. Rapports d'intervention
6. Essais périodiques
7. Disponibilité des pièces de rechange
8. Documentation technique
9. Gestion des incidents

## Types de locaux et lots appliqués par défaut

| Type de local | Lots |
|---|---|
| Salle informatique Data Hall | L01, L02, L03, L04, L05, L06, L07, L08, L09, L10, L11 |
| Local production | L01, L02, L05, L06, L09, L10 |
| Local télécom | L01, L02, L04, L05, L06, L07, L09, L10 |
| Local technique | L01, L02, L05, L06, L09, L10 |
| Local énergie | L01, L02, L03, L05, L06, L08, L09, L10, L11 |
| Local batteries | L01, L02, L03, L05, L06, L09, L10 |
| Local onduleurs UPS | L01, L02, L03, L05, L06, L08, L09, L11 |
| Local TGBT | L01, L02, L06, L08, L09, L10, L11 |
| Local HTA | L01, L02, L06, L07, L09, L10, L11 |
| Local transformateurs | L01, L02, L05, L06, L09, L10 |
| Local groupes électrogènes | L01, L02, L03, L05, L06, L09, L10, L11 |
| Local distribution électrique | L01, L02, L06, L09 |
| Local climatisation | L01, L02, L05, L06, L08, L09, L10, L11 |
| Local production frigorifique | L01, L02, L05, L06, L08, L09, L10, L11 |
| Local pompes | L01, L02, L05, L09, L10 |
| Local CTA | L01, L02, L05, L06, L09 |
| Local gaz d'extinction | L01, L02, L06, L09, L10, L11 |
| Local SSI | L01, L02, L06, L08, L09 |
| Local supervision | L01, L02, L04, L08, L09 |
| Local GTB/GTC | L01, L02, L04, L08, L09 |
| Local sécurité | L01, L02, L07, L09 |
| Local opérateurs télécoms | L01, L02, L04, L05, L06, L07, L09 |
| Meet-Me Room | L01, L02, L04, L05, L06, L07, L08, L09 |
| Local stockage | L01, L06, L09, L10 |
| Local maintenance | L01, L02, L09, L11 |
| Salle blanche | L01, L02, L05, L06, L08, L09, L10, L11 |
| Sas d'accès | L01, L07, L09 |
| Circulations techniques | L01, L02, L04, L06, L09 |
| Terrasse technique | L01, L02, L05, L10 |
| Toiture | L01, L05, L10 |
| Espaces extérieurs | L01, L03, L07, L10 |

## Modèles de visite

| Modèle | Type de visite | Locaux | Lots |
|---|---|---|---|
| Visite technique Data Center complète | Visite technique | Salle informatique Data Hall, Local télécom, Local énergie, Local onduleurs UPS, Local batteries, Local TGBT, Local climatisation, Local gaz d'extinction, Local groupes électrogènes, Meet-Me Room | L01, L02, L03, L04, L05, L06, L07, L08, L09, L10, L11 |
| Visite local télécom | Visite technique | Local télécom | L01, L02, L04, L05, L06, L07, L09, L10 |
| Visite local énergie | Visite technique | Local énergie | L01, L02, L03, L05, L06, L08, L09, L10, L11 |
| Visite local climatisation | Visite technique | Local climatisation | L01, L02, L05, L06, L08, L09, L10, L11 |
| Visite local gaz d'extinction | Visite technique | Local gaz d'extinction | L01, L06, L09, L11 |
| Visite salle informatique | Visite technique | Salle informatique Data Hall | L01, L02, L03, L04, L05, L06, L07, L08, L09, L10, L11 |
| Visite salle blanche | Visite technique | Salle blanche, Sas d'accès, Local CTA | L01, L02, L05, L06, L08, L09, L10, L11 |
| Visite préalable à une étude de faisabilité | Visite préalable aux études | Local technique, Local énergie, Espaces extérieurs | L01, L02, L03, L05, L10 |
| Visite APS | Visite préalable aux études | Local technique | L01, L02, L03, L04, L05, L06 |
| Visite APD | Visite préalable aux études | Local technique | L01, L02, L03, L04, L05, L06, L07, L08 |
| Visite préalable au DCE | Visite avant travaux | Local technique | L01, L02, L03, L04, L05, L06, L07, L08, L09, L10, L11 |
| Visite de chantier | Visite de chantier | Local technique | L01, L02, L04, L05, L06, L10 |
| Visite OPR | Opérations préalables à la réception (OPR) | Local technique | L01, L02, L03, L04, L05, L06, L07, L08, L09, L10, L11 |
| Visite de réception | Visite de réception | Local technique | L01, L02, L03, L04, L05, L06, L07, L08, L09, L10, L11 |
| Visite de levée des réserves | Suivi / levée des réserves |  |  |
| Audit interne d'infrastructure | Audit interne | Salle informatique Data Hall, Local énergie, Local climatisation | L01, L02, L03, L04, L05, L06, L07, L08, L09, L10, L11 |
| Relevé technique personnalisé | Relevé technique sur site |  |  |

## Références normatives (identification seulement)

| Code | Titre | Domaine |
|---|---|---|
| Uptime Tier | Uptime Institute — Tier Standard: Topology | Data centers — niveaux de disponibilité |
| EN 50600 | Série EN 50600 — Installations et infrastructures des centres de traitement de données | Data centers |
| ISO/IEC 22237 | Série ISO/IEC 22237 — Installations et infrastructures des centres de données | Data centers |
| ISO/IEC 27001 | ISO/IEC 27001 — Systèmes de management de la sécurité de l'information | Sécurité de l'information |
| ISO 19011 | ISO 19011 — Lignes directrices pour l'audit des systèmes de management | Méthodologie d'audit |
| NF C 15-100 | NF C 15-100 — Installations électriques à basse tension | Électricité BT |
| NF C 13-100 | NF C 13-100 — Postes de livraison HTA | Électricité HTA |
| NF C 13-200 | NF C 13-200 — Installations électriques à haute tension | Électricité HT |
| NF EN 12464-1 | NF EN 12464-1 — Éclairage des lieux de travail intérieurs | Éclairage |
| NF EN 15004 | Série NF EN 15004 — Installations fixes de lutte contre l'incendie à gaz | Extinction automatique à gaz |
| APSAD | Référentiels APSAD applicables (à préciser : R7, R13, D…) | Sécurité incendie et sûreté |
| ISO 14644 | Série ISO 14644 — Salles propres et environnements maîtrisés apparentés | Salles blanches |
| CLIENT | Exigences spécifiques du client | Selon cahier des charges client |

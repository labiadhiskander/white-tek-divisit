# WHITE-TEK DiVisit — Guide utilisateur

Version du document : 1.0 — application V1.0.0
Public : ingénieurs, techniciens, chefs de projet.

## 1. Premier démarrage

1. Lancez **WHITE-TEK DiVisit**.
2. Au tout premier lancement, créez le compte **administrateur** : nom, code PIN de 6 à 8 chiffres (les suites simples comme 123456 ou 111111 sont refusées).
3. Ensuite, chaque ouverture affiche l'écran de verrouillage : choisissez votre nom, saisissez votre PIN ou utilisez Face ID / Touch ID / Windows Hello si l'administrateur l'a activé pour vous.

L'application se verrouille automatiquement après la durée d'inactivité définie (5 minutes par défaut) et, sur iPad/iPhone, dès qu'elle passe en arrière-plan.

## 2. Se repérer

| Destination | Usage |
|---|---|
| Tableau de bord | Indicateurs, visites à venir, dernières modifications, état de l'appareil |
| Clients & projets | Clients, projets, sites, bâtiments, locaux, documents |
| Visites | Toutes les visites, filtrées par statut |
| Réserves | Registre des anomalies et réserves, tous projets |
| Bibliothèque | Types de locaux, lots, checklists, modèles, phrases types, normes, instruments |
| Synchronisation | Appareils appairés, serveur local, conflits |
| Paramètres | Apparence, sécurité, sauvegardes, IA, démonstration… |

La loupe (barre d'application) ouvre la **recherche globale** (titres, références, textes).

## 3. Clients et projets

1. **Clients & projets → Nouveau client** : raison sociale, adresse, contacts.
2. **Nouveau projet** : choisissez le client, puis référence (ex. `DC-2027-001`), intitulé, type de mission, phase, intervenants.
3. Dans le projet, onglet **Sites & locaux** : créez sites, bâtiments, niveaux et locaux. Chaque local reçoit un **type** (31 types disponibles) qui détermine les lots proposés par défaut.
4. Onglet **Documents** : importez plans, notices, rapports (PDF, images, fichiers Office).

## 4. Préparer une visite

**Visites → Nouvelle visite** (ou depuis l'onglet Visites du projet) puis choisissez :
- **Visite vierge** ;
- **Depuis un modèle** (17 modèles : visite technique, réception, état des lieux, audit…) ;
- **Depuis une visite précédente** (reprend locaux et lots) ;
- **Depuis une checklist**.

Renseignez la date, les horaires, les participants, l'objet, le périmètre et les consignes de sécurité, puis ajoutez les locaux à visiter en cochant les lots à contrôler. Les points de contrôle sont générés automatiquement.

## 5. Sur le terrain

Ouvrez la visite puis **Démarrer**. L'espace visite comporte 8 onglets.

### 5.1 Locaux & contrôles
- Choisissez un local : ses points de contrôle s'affichent, triés par lot.
- Touchez **C** (conforme), **NC** (non conforme), **?** (à vérifier) ou **NA** (sans objet). Toucher à nouveau le même bouton annule le résultat.
- **NC** ouvre la fiche du point : observation, recommandation, criticité, valeur mesurée, nature de l'information (visuel, mesure, déclaratif, documentaire, hypothèse), photos, et **Créer une réserve**.
- Lorsqu'une valeur attendue existe, l'application affiche une **proposition** (« la valeur semble inférieure au seuil… ») ; c'est toujours vous qui choisissez le résultat.
- Filtres par lot et par résultat ; menu ⋮ du local pour ajouter un lot, appliquer une checklist ou ajouter un point.

### 5.2 Photos
- Bouton appareil photo (iPad/iPhone) ou **Importer** (toutes plateformes, sélection multiple).
- Chaque photo est numérotée automatiquement ; ajoutez une légende ; la case « Inclure dans le rapport » décide de sa présence dans le rapport.
- **Annoter** : flèche, rectangle, cercle, texte, numéro, surlignage, floutage (visages, plaques), recadrage. L'original n'est jamais modifié.
- La géolocalisation est désactivée par défaut (Paramètres → Synchronisation & photos).

### 5.3 Observations, mesures, dictée
- **Observations** : texte libre, ou phrases types de la bibliothèque.
- **Dictée** : utilisez la dictée du système (micro du clavier sur iPad/iPhone, **Win + H** sous Windows) dans n'importe quel champ.
- **Mesures** : libellé, type, valeur, unité, valeur attendue, instrument, conditions. Export Excel depuis l'onglet.
- **Calculateurs** (icône calculatrice) : surface/volume, puissances, autonomie batterie, froid, uniformité d'éclairement, taux d'occupation, densité de puissance. Le résultat peut être enregistré comme mesure avec sa formule.

### 5.4 Équipements
Dans un local : **Ajouter → Équipement**. Le bouton **Scanner** lit un QR code ou code-barres (iPad/iPhone). Si l'IA est activée, **Lire la plaque signalétique (IA, validation manuelle)** propose marque, modèle, numéro de série… : validez chaque champ un par un avant enregistrement.

### 5.5 Plans
Projet → Documents → ouvrez un plan PDF. Touchez **Placer un repère** puis l'emplacement sur le plan : un repère numéroté est créé et peut être relié à un local, un point de contrôle ou une réserve.

### 5.6 Réserves
Onglet **Réserves** de la visite, ou registre global : criticité, risque, action corrective, responsable, échéance, statut, photos avant/après. Tri par criticité, filtres, export Excel.

### 5.7 iPhone en caméra compagnon
1. Appairez l'iPhone avec le rôle **Caméra** (voir § 7).
2. Sur l'iPad : menu ⋮ du local (ou du point) → **Définir comme cible de l'iPhone**.
3. Sur l'iPhone : **Caméra compagnon** → déclenchez. Les photos sont envoyées et rangées automatiquement dans le local ou le point ciblé.

### 5.8 Terminer la visite
**Terminer** affiche le nombre de points renseignés et de non-conformités ; les points non renseignés restent « Non contrôlé ».

## 6. Rapports

1. Onglet **Rapports** de la visite → **Nouveau rapport**.
2. Choisissez le **type** (10 types), le **niveau** (synthétique, standard, détaillé, photographique) et la **mise en page des photos**.
3. Cochez/décochez les sections ; complétez synthèse, recommandations et conclusion.
4. **Aperçu** : le PDF est généré en direct.
5. **Circuit de validation** : Rédaction → Vérification → Approbation → Émission, chaque étape réservée au rôle correspondant, avec signature manuscrite facultative. Ces signatures ne sont **pas** des signatures électroniques qualifiées.
6. Un rapport validé est verrouillé ; **Nouvel indice** crée l'indice suivant (B, C…) modifiable.
7. **Exporter** : PDF, Word (DOCX modifiable), ZIP (rapport + photos + annexes). Les relevés et réserves s'exportent en Excel.

## 7. Synchronisation

### Au bureau (réseau local)
1. Sur le PC : **Synchronisation → Démarrer l'hôte** (carte « Cet appareil comme hôte »), puis **Appairer un appareil (complet)**, **Appairer un iPhone appareil photo** ou **Lecture seule** : un QR code et un code à 6 chiffres s'affichent pour quelques minutes.
2. Sur l'iPad/iPhone : **Synchronisation → Appairer → Scanner le QR code** (ou saisir l'adresse et le code).
3. Ensuite, **Synchroniser** échange les modifications et les fichiers manquants dans les deux sens. Les échanges sont chiffrés.

Sur iPad/iPhone, la synchronisation se fait application ouverte (iOS ne permet pas l'échange en arrière-plan).

### Conflits
Si un même objet a été modifié sur deux appareils, il apparaît dans **Conflits** : comparez les deux versions et gardez la locale, la distante, ou fusionnez champ par champ.

## 8. Sauvegarde personnelle

Paramètres → **Sauvegarde et restauration** → Sauvegarder maintenant. Voir la [doc 10](10_sauvegarde_restauration.md).

## 9. Scénario de démonstration (DC-2027-001)

Données **fictives** destinées à la prise en main. Paramètres → **Données de démonstration** → Charger.

| # | Étape | Où |
|---|---|---|
| 1 | Charger le scénario | Paramètres → Données de démonstration |
| 2 | Constater le bandeau « Démonstration » | Tableau de bord |
| 3 | Ouvrir le client « CLIENT FICTIF » et le projet DC-2027-001 | Clients & projets |
| 4 | Parcourir les 5 locaux (salle informatique, local télécom, énergie, climatisation, gaz d'extinction) | Projet → Sites & locaux |
| 5 | Ouvrir la visite « Visite technique Data Center » | Projet → Visites |
| 6 | Démarrer la visite | Espace visite |
| 7 | Choisir le local télécom | Locaux & contrôles |
| 8 | Filtrer le lot L09 Éclairage | Filtres |
| 9 | Ouvrir le point « Niveau d'éclairement » (non conforme) | |
| 10 | Voir la photo fictive liée | Fiche du point |
| 11 | Voir la mesure 320 lux pour ≥ 500 attendus | Onglet Mesures |
| 12 | Voir l'observation « deux luminaires hors service » | Onglet Observations |
| 13 | Voir la réserve créée et sa recommandation | Onglet Réserves |
| 14 | Renseigner quelques points C / NC | Locaux & contrôles |
| 15 | Prendre ou importer une photo, l'annoter | Onglet Photos |
| 16 | Utiliser un calculateur et enregistrer le résultat | Mesures → Calculateurs |
| 17 | Créer un rapport de visite technique, niveau standard | Onglet Rapports |
| 18 | Afficher l'aperçu PDF | Rapport |
| 19 | Passer en vérification puis approbation (selon les rôles) | Circuit de validation |
| 20 | Exporter en PDF, DOCX et ZIP | Rapport → Exporter |
| 21 | Exporter le registre des réserves en Excel | Projet → Réserves |
| 22 | Supprimer les données de démonstration | Paramètres → Données de démonstration |

## 10. Bonnes pratiques

- Synchronisez avant de partir sur site et au retour.
- Ne copiez jamais le dossier de données de l'application dans OneDrive : utilisez les **sauvegardes**.
- Vérifiez toujours les propositions (seuils, IA, plaques) avant de les accepter.
- Une conformité à une norme ne se déclare qu'avec justification et validation humaine.

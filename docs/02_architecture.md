# WHITE-TEK DiVisit — Architecture technique détaillée (Phase 1)

Version du document : 1.0 — V1.0.0 de l'application

## 1. Choix technologiques et justification

| Besoin | Choix | Justification | Alternatives écartées |
|---|---|---|---|
| UI + logique multiplateforme Windows 11 / iPadOS / iOS | **Flutter 3.50 (stable) / Dart 3.14** | Un seul code source, rendu natif compilé AOT (démarrage rapide, faible RAM sur Core Ultra 5 sans GPU dédié : moteur Impeller/Skia logiciel+iGPU), support officiel Windows x64 et iOS. | .NET MAUI (support iPadOS moins mature, écosystème PDF/DOCX plus pauvre), React Native (Windows en second plan), Electron (RAM). |
| Base locale | **SQLite** (mode WAL) via **Drift 2.36** | Transactions ACID, résistance aux arrêts brutaux (journal WAL), requêtes réactives (`watch`) pour une UI toujours à jour, migrations typées. | Isar/Hive (moins de garanties ACID, projets moins maintenus). |
| Modèle de données | **Table générique `entities` + registre de schémas** | Toute la hiérarchie (Client → … → Observation) partage les mêmes métadonnées de synchronisation ; les types de locaux, lots, checklists et modèles sont des **données** configurables sans modifier le code ; la synchronisation et l'historique sont génériques (même code pour 20 types d'objets). Colonnes indexées pour les filtres fréquents, charge utile JSON pour les champs métier. | Une table par type (≈ 25 tables, synchronisation et historique dupliqués pour chacune, ajout de champs = migration). |
| Stockage photos/documents | **Magasin de fichiers adressé par contenu (SHA-256)** dans le dossier de l'application | Dé-duplication native, vérification d'intégrité, synchronisation « ne transférer que ce qui manque ». Originaux jamais modifiés ; versions annotées stockées séparément. | Blobs dans SQLite (base énorme, sauvegardes lentes). |
| Synchronisation LAN / pair-à-pair | **Serveur HTTP embarqué Dart (`shelf`)** dans l'application | Le PC (ou l'iPad) devient serveur local d'un clic, sans installation supplémentaire ; même code sur Windows et iOS (premier plan uniquement sur iOS). | Bonjour/Multipeer (iOS uniquement). |
| Synchronisation distante facultative / NAS | **FastAPI (Python 3.11+) + SQLite/PostgreSQL** | Déployable sur NAS (Docker), VM, serveur privé ; même protocole que le serveur embarqué. Désactivé par défaut. | Firebase/Supabase (abonnement cloud, données hors contrôle). |
| Chiffrement des échanges | **X25519 + HKDF-SHA256 + AES-256-GCM** au niveau applicatif (paquets `cryptography` Dart / `cryptography` Python) | Fonctionne sans certificat TLS sur le LAN, résiste à l'écoute et au rejeu ; appairage authentifié par code temporaire / QR code. TLS (HTTPS) s'ajoute en mode distant. | TLS auto-signé seul (gestion des certificats complexe sur iOS). |
| Secrets (clés d'appairage, clé API IA) | `flutter_secure_storage` (Trousseau iOS, DPAPI Windows) | Les secrets ne sont jamais en clair dans la base ni dans les sauvegardes. | — |
| PDF | `pdf` + `printing` | PDF vectoriel avec texte sélectionnable, police Noto Sans embarquée (accents, °, ², Ω), sommaire, en-têtes de tableaux répétés, aperçu, impression et partage natifs. | Captures d'écran (interdit par le cahier des charges). |
| Word DOCX | **Générateur OOXML interne** (`archive`) | Document 100 % modifiable : styles Titre 1-3 natifs, sommaire Word (champ TOC), tableaux avec ligne d'en-tête répétée et lignes insécables, images intégrées. Aucune dépendance sous licence commerciale. | Bibliothèques payantes (Syncfusion). |
| Excel XLSX / CSV | **Générateur SpreadsheetML interne** | Tableaux de relevés, anomalies, réserves, équipements ; en-têtes figés, filtres automatiques. | — |
| Visionneuse de plans PDF | `pdfrx` (PDFium, BSD/Apache) | Rendu fiable sur Windows et iOS ; zoom, navigation, rotation, repères numérotés positionnés en coordonnées normalisées. | — |
| Caméra / import | `image_picker` (caméra iOS/iPadOS), `file_picker` (import multi-fichiers toutes plateformes) | API officielles ; sur Windows, import depuis fichiers (la caméra d'un PC portable n'est pas l'usage cible). | — |
| Codes-barres / QR | `mobile_scanner` (iOS/iPadOS), saisie manuelle sur Windows | — | — |
| Biométrie | `local_auth` (Face ID / Touch ID / Windows Hello) | — | — |
| Dictée vocale | **Dictée système** (micro du clavier iOS, Win+H sous Windows 11) | Aucune donnée audio envoyée par l'application ; fonctionne hors ligne selon l'appareil. | Plugin de reconnaissance vocale (dépendance supplémentaire). |
| IA facultative | Interface `AiProvider` : API compatible OpenAI (couvre Ollama / LM Studio locaux) ou API Anthropic, configurées par l'utilisateur | Désactivée par défaut ; consentement explicite avant chaque envoi ; validation humaine systématique. | — |

## 2. Vue d'ensemble

```
┌───────────────────────── Application Flutter (Windows / iPadOS / iOS) ─────────────────────────┐
│  UI (écrans responsive, thème WHITE-TEK, FR/EN)                                                 │
│    ├─ Tableau de bord · Clients · Projets · Visites · Registre anomalies · Bibliothèques        │
│    ├─ Espace visite (locaux ▸ lots ▸ points de contrôle ▸ photos/mesures/observations)         │
│    └─ Rapports (aperçu, workflow, signatures) · Synchronisation · Paramètres · Journal          │
│  Services                                                                                       │
│    ├─ EntityRepository (CRUD, versions, audit, corbeille)   ├─ MediaStore (SHA-256, miniatures) │
│    ├─ ReportEngine → PdfRenderer / DocxRenderer / XlsxWriter / CsvWriter / ZipExporter          │
│    ├─ SyncClient + SyncHost (shelf) + SyncCrypto            ├─ BackupService (chiffré, vérifié) │
│    ├─ SecurityService (utilisateurs, PIN, biométrie, rôles, verrouillage)                       │
│    └─ AiService (facultatif)                                                                    │
│  Données : SQLite WAL (Drift) + dossier media/ + secure storage                                │
└────────────────────────────────────────────────────────────────────────────────────────────────┘
          ▲  LAN : HTTP + AES-256-GCM (clé issue de l'appairage)             ▲ HTTPS + AES-GCM
          ▼                                                                   ▼
   Autre appareil (hôte embarqué)                              Serveur FastAPI privé / NAS (facultatif)
```

## 3. Arborescence du dépôt

```
divisit/
├─ app/                      Application Flutter
│  ├─ lib/
│  │  ├─ main.dart           Point d'entrée
│  │  ├─ app.dart            MaterialApp, thème, verrouillage
│  │  ├─ core/               i18n, thème, utilitaires, constantes
│  │  ├─ data/               Base Drift (db.dart), dépôt, magasin de médias, schémas
│  │  ├─ domain/             Registre des types d'entités, champs, statuts, criticités
│  │  ├─ seed/               Bibliothèques : locaux, lots, checklists, modèles, phrases, référentiels, démo
│  │  ├─ services/           sync/, report/, backup/, security/, ai/, calculators
│  │  └─ ui/                 écrans et widgets
│  ├─ assets/fonts/          Noto Sans (OFL)
│  ├─ test/                  Tests unitaires et d'intégration
│  ├─ ios/ windows/ linux/   Projets natifs (linux : CI/tests uniquement)
├─ server/                   Serveur de synchronisation FastAPI + tests pytest + Dockerfile
├─ scripts/                  setup, build Windows (MSIX/Inno Setup), build iOS, tests
├─ docs/                     Cahier des charges, architecture, schéma, API, guides
├─ CHANGELOG.md  DEPENDENCIES.md  README.md
```

## 4. Principes transverses

* **Offline First** : chaque écriture est validée localement en transaction avant toute synchronisation. Aucune fonction essentielle n'appelle le réseau.
* **Enregistrement automatique** : les formulaires écrivent en base 600 ms après la dernière frappe ; le mode WAL garantit la récupération après arrêt brutal.
* **Traçabilité** : chaque écriture incrémente `version`, enregistre l'instantané précédent dans `entity_versions` et une ligne dans `audit_log`.
* **Suppression contrôlée** : suppression logique (« tombstone » synchronisée), purge définitive réservée à l'administrateur.
* **Aucune conformité automatique** : l'application calcule des écarts par rapport aux seuils configurés et les **propose** ; le statut « Conforme » est toujours posé par un humain.
* **Séparation des natures d'information** : chaque observation porte une nature `visuel | mesure | declaratif | conclusion`, reprise dans les rapports.

## 5. Synchronisation — conception

### 5.1 Métadonnées par enregistrement
`id` (UUID v4), `created_at`, `updated_at` (ms UTC), `device_id`, `version` (entier), `synced_version` (dernière version acquittée par le hub), `sync_state` (`pending | synced | conflict`), `seq` (compteur local monotone servant aux pulls), `deleted`.

### 5.2 Algorithme
1. **Push** : le client envoie les lignes `pending` avec `base_version = synced_version`.
   * Hub : si la ligne n'existe pas ou si `hub.version == base_version` → acceptée, `seq` incrémenté.
   * Sinon, si contenus différents → **conflit** : refus, la ligne du hub est renvoyée.
2. **Pull** : le client demande les lignes `seq > dernier_seq_reçu`. Une ligne distante est appliquée sauf si la ligne locale est `pending` avec une base plus ancienne → conflit local.
3. **Fichiers** : le client demande quels SHA-256 manquent, envoie uniquement ceux-là ; au pull, il télécharge les SHA-256 référencés absents.
4. **Conflits** : stockés dans `conflicts` (version locale + version distante). L'écran de résolution propose : conserver local, conserver distant, ou fusion champ par champ. Jamais d'écrasement silencieux. Les deux versions restent dans l'historique.
5. **Reprise** : chaque lot (100 lignes / 1 fichier) est idempotent ; une coupure réseau reprend au dernier `seq` acquitté. Les doublons sont impossibles (clé = UUID ; fichiers = SHA-256).

### 5.3 Topologies
* PC hôte ⇄ iPad, PC hôte ⇄ iPhone (mode 2).
* iPad hôte ⇄ iPhone (pair-à-pair, applications au premier plan, même Wi-Fi).
* Appareil ⇄ serveur FastAPI (mode 3, activé par l'administrateur).
* Un appareil hôte qui reçoit des données d'un client les garde `pending` vis-à-vis de son propre hub amont → relais possible iPhone → iPad → PC.

### 5.4 Sécurité réseau
* Appairage : l'hôte affiche un QR code (adresse, port, clé publique éphémère, code à 6 chiffres) ou le code seul. Échange X25519 ; clés dérivées par HKDF(code). Preuves HMAC réciproques : une attaque active doit deviner le code en un essai (5 essais max, expiration 5 min).
* Chaque requête : corps `nonce(12) ‖ AES-256-GCM(payload) ‖ tag(16)`, données associées = méthode, chemin, identifiant d'appareil, horodatage (fenêtre ±5 min → anti-rejeu).
* Par défaut, le client refuse les adresses publiques (mode LAN) ; le mode distant exige l'activation administrateur et HTTPS.
* Révocation d'un appareil à tout moment côté hôte.

### 5.5 Contraintes iOS
iOS suspend les applications en arrière-plan : la synchronisation et le serveur embarqué fonctionnent **lorsque l'application est active** ; la synchronisation automatique est relancée au retour au premier plan et toutes les 20 s en mode « Caméra complémentaire ». La découverte réseau se fait par QR code (pas de multicast, qui exige un droit Apple spécifique).

## 6. Performances (Dell Pro 14 Plus, 16 Go, iGPU)
* Miniatures 320 px générées à l'import et mises en cache ; les listes n'ouvrent jamais l'original.
* Compression configurable (côté long 1600 px / qualité 75 par défaut) **uniquement pour les rapports** ; l'original reste intact.
* Traitement d'images dans un isolate (pas de blocage de l'UI).
* Requêtes indexées (`type`, `parent_id`, `project_id`, `visit_id`, `room_id`, `seq`).

## 7. Limites techniques assumées (V1.0.0)
* DWG/IFC : stockés et exportés comme pièces jointes, non visualisés (pas de moteur sous licence).
* OCR des plaques : réalisé via le module IA facultatif (fournisseur vision configuré), avec validation manuelle obligatoire ; non disponible quand l'IA est désactivée (saisie manuelle).
* Lecture QR/codes-barres par caméra : iOS/iPadOS ; saisie manuelle sur Windows.
* Synchronisation directe Microsoft 365 : non incluse ; l'export de sauvegardes vers un dossier OneDrive choisi est supporté (jamais la base active).
* Chiffrement de la base SQLite au repos : assuré par le chiffrement du système (BitLocker / Protection des données iOS, à exiger dans le guide administrateur) ; les secrets sont dans le coffre du système ; les sauvegardes sont chiffrées AES-256-GCM.

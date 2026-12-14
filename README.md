# WHITE-TEK DiVisit — V1.0.0

**Technical Site Inspection & Reporting Platform** — WHITE-TEK Engineering & Consulting

Application professionnelle de visites techniques de sites, de collecte de constats sur le terrain et de production de rapports (PDF, Word, Excel), conçue pour fonctionner **hors ligne** sur **Windows 11 x64**, **iPadOS** et **iOS**, avec synchronisation chiffrée sur le réseau local et serveur de synchronisation distant facultatif.

> Les données de démonstration livrées (projet **DC-2027-001 — Visite technique Data Center**) sont **entièrement fictives** et signalées comme telles dans l'application et dans les rapports.

## Contenu du dépôt

```
divisit/
├── app/                      Application Flutter (Windows, iPadOS, iOS ; Linux pour les tests)
│   ├── lib/
│   │   ├── core/             Thème WHITE-TEK, traductions FR/EN
│   │   ├── data/             Base SQLite (Drift), dépôt d'entités, magasin de fichiers SHA-256
│   │   ├── domain/           Registre des 23 types d'objets, listes de valeurs
│   │   ├── seed/             Bibliothèques (31 types de locaux, 11 lots, 17 modèles, checklists) et démo fictive
│   │   ├── services/         Visites, rapports (PDF/DOCX/XLSX/CSV/ZIP), synchronisation, sécurité, sauvegardes, IA
│   │   └── ui/               Écrans et composants
│   ├── test/                 Tests unitaires, d'intégration, d'interface et d'interopérabilité
│   ├── windows/ ios/ linux/  Projets natifs
│   └── pubspec.yaml
├── server/                   Serveur de synchronisation FastAPI (Python) + tests pytest + Dockerfile
├── deploy/                   docker-compose + Caddy (HTTPS) pour un serveur distant
├── installer/windows/        Script Inno Setup (installateur .exe)
├── scripts/                  setup.sh, run_tests.sh, build_windows.ps1, build_ios.sh
├── docs/                     Documentation (voir ci-dessous)
├── CHANGELOG.md
└── DEPENDENCIES.md           Dépendances et licences
```

## Documentation

| # | Document |
|---|---|
| 01 | [Cahier des charges fonctionnel et matrice de conformité](docs/01_cahier_des_charges.md) |
| 02 | [Architecture technique](docs/02_architecture.md) |
| 03 | [Schéma de base de données](docs/03_schema_bdd.md) |
| 04 | [Conception UX/UI](docs/04_ux_ui.md) |
| 05 | [API et protocole de synchronisation](docs/05_api_synchronisation.md) |
| 06 | [Installation Windows](docs/06_installation_windows.md) |
| 07 | [Installation iPad/iPhone et signature Apple](docs/07_installation_ios_signature_apple.md) |
| 08 | [Guide utilisateur](docs/08_guide_utilisateur.md) |
| 09 | [Guide administrateur](docs/09_guide_administrateur.md) |
| 10 | [Sauvegarde et restauration](docs/10_sauvegarde_restauration.md) |
| 11 | [Rapport de tests](docs/11_rapport_de_tests.md) |
| 12 | [Procédure de mise à jour](docs/12_procedure_mise_a_jour.md) |
| 13 | [Modèles de rapports, checklists et bibliothèques](docs/13_modeles_rapports_checklists.md) |

## Démarrage rapide (développeur)

Prérequis : Flutter 3.50 (stable), Python 3.11+.

```bash
./scripts/setup.sh          # dépendances Flutter + environnement Python du serveur
./scripts/run_tests.sh      # analyse statique, tests Flutter, tests serveur, interopérabilité
cd app && flutter run -d windows     # ou -d <iPad>, -d linux
```

- **Windows** (sur un PC Windows 11) : `powershell -ExecutionPolicy Bypass -File scripts\build_windows.ps1` → version portable `.zip` + installateur `.exe` (Inno Setup). Voir [doc 06](docs/06_installation_windows.md).
- **iPad / iPhone** (sur un Mac avec Xcode) : `./scripts/build_ios.sh <TEAM_ID>` → archive `.ipa` signée. Voir [doc 07](docs/07_installation_ios_signature_apple.md).
- **Serveur distant** (facultatif, désactivé par défaut) : `cd deploy && docker compose up -d`. Voir [doc 09](docs/09_guide_administrateur.md).

## État de la version 1.0.0

Fonctionnel et testé dans l'environnement de développement (voir [rapport de tests](docs/11_rapport_de_tests.md)) : modèle de données complet, bibliothèques, visites, checklists, photos et annotations, mesures et calculateurs, équipements, plans PDF avec repères, registre des réserves, moteur de rapports (10 types, 4 niveaux, PDF/DOCX/XLSX/CSV/ZIP), circuit de validation avec indices et signatures, synchronisation LAN chiffrée et serveur FastAPI, gestion des conflits, sécurité (utilisateurs, PIN, rôles, verrouillage, journal), sauvegardes chiffrées, IA facultative désactivée par défaut, interface FR/EN clair/sombre.

**Limites connues** (détail dans le [CHANGELOG](CHANGELOG.md) et la [doc 01](docs/01_cahier_des_charges.md)) :
- Les exécutables Windows et iOS **n'ont pas pu être compilés** dans l'environnement de développement (Linux, sans Windows ni macOS). Les projets, scripts et procédures exactes sont fournis ; la compilation doit être faite sur un PC Windows et sur un Mac.
- Sur iOS, la synchronisation ne fonctionne que lorsque l'application est au premier plan (contrainte du système).
- La reconnaissance de plaques signalétiques (OCR) passe par le module IA facultatif ; sans IA, la saisie est manuelle (QR/codes-barres lus localement).
- Les signatures manuscrites intégrées ne sont **pas** des signatures électroniques qualifiées.
- La bibliothèque de normes identifie les textes (référence, titre, domaine) et ne reproduit pas leur contenu.

## Licence

Logiciel propriétaire — © WHITE-TEK Engineering & Consulting. Les licences des composants tiers sont listées dans [DEPENDENCIES.md](DEPENDENCIES.md).

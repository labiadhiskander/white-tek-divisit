# WHITE-TEK DiVisit — Rapport de tests

Version du document : 1.1 — application V1.1.0 — campagnes du 14/12/2026 (V1.0.0) et du 16/12/2026 (V1.1.0, version web et comptes, § 2 bis)

Ce rapport ne mentionne que des tests **réellement exécutés**. Les journaux bruts sont dans [`docs/test-results/`](test-results/). Ce qui n'a pas pu être exécuté est listé au § 5.

## 1. Environnement

| Élément | Version |
|---|---|
| Système | Linux x64 (conteneur de développement, sans Windows ni macOS) |
| Flutter / Dart | 3.50.3 stable / 3.14.3 |
| Python | 3.13 (FastAPI 0.168, pytest 9.2) |
| Commande | `./scripts/run_tests.sh`, puis `flutter analyze` et `flutter test --concurrency=1` relancés après les dernières corrections |

## 2. Synthèse

| Campagne | Résultat |
|---|---|
| Analyse statique (`flutter analyze`) | **0 erreur, 0 avertissement** ; 54 remarques de style (`info`), dont 36 sur l'avis d'obsolescence de `package:flutter/material.dart` au profit de `material_ui` (sans effet fonctionnel) |
| Tests Flutter (unitaires, intégration, interface) | **13 réussis**, 1 ignoré dans cette passe (test d'interopérabilité, qui nécessite le serveur et qui est exécuté séparément ci-dessous) |
| Tests du serveur FastAPI (pytest) | **5 réussis** |
| Interopérabilité application Dart ↔ serveur FastAPI réel | **1 réussi** |
| Compilation Linux `flutter build linux --release` | Réussie |
| Essai manuel de l'application compilée (Linux, écran virtuel) | Réalisé, voir § 4 |
| Compilation Windows x64 + installateur Inno Setup (GitHub Actions, windows-latest, 15/12/2026) | Réussie (build 4) ; application non exécutée sur Windows |
| Compilation iOS/iPadOS non signée (GitHub Actions, macos-latest, 15/12/2026) | Réussie (build 4) ; application non installée sur un appareil |

## 2 bis. Campagne du 16/12/2026 — V1.1.0 (version web, comptes, module PHP)

| Campagne | Résultat |
|---|---|
| Analyse statique | **0 erreur, 0 avertissement** (63 remarques de style `info`) — `test-results/analyze.txt` |
| Tests Flutter (`flutter test`) | **13 réussis**, 2 ignorés dans cette passe (interopérabilités, exécutées séparément) — `test-results/flutter-test.txt` |
| Serveur FastAPI (pytest) | **10 réussis** (5 nouveaux : création du premier administrateur, connexion par mot de passe, blocage, rôles, révocation) — `test-results/server-test.txt` |
| Module PHP 8.3 (`scripts/test_web_module.sh`, serveur PHP intégré) | **2 réussis** : création de l'administrateur (code d'installation), mauvais mot de passe, synchronisation chiffrée, fichiers, administration des comptes, révocation, changement de mot de passe, blocage après 5 erreurs ; `data/` et `api/config.php` refusés (403) — `test-results/php-module-test.txt` |
| Interopérabilité tablette → **module PHP** → PC (`account_interop_test.dart`) | **1 réussi** : la tablette se connecte par compte, envoie la démo + une photo ; le PC se connecte avec le même compte et reçoit les mêmes fiches et la photo — `test-results/php-account-interop-test.txt` |
| Même test avec le **serveur FastAPI** | **1 réussi** — `test-results/python-account-interop-test.txt` |
| Compilation web (`flutter build web --base-href /divisit/`) et archive du module | Réussies |
| Essai dans Chromium sans interface (module PHP local) | Réalisé : création de l'administrateur depuis l'archive livrée, connexion, synchronisation, réception de la visite de démonstration, ouverture de la visite, changement des couleurs, format PC (1180×820) et iPhone (390×844). Deux défauts trouvés et corrigés (erreur au démarrage de l'écran Synchronisation sur le web ; tableau de bord non rafraîchi après synchronisation). |

Non exécuté : essai sur l'hébergement OVH réel (Apache, `.htaccess`) et dans Safari sur un iPad / iPhone réel — à faire lors de l'installation (liste de contrôle à la fin de `docs/web-module/INSTALLATION-OVH.md`).

## 3. Détail des tests automatisés

### 3.1 Application (`app/test/`)

| Fichier | Test | Ce qui est vérifié | Résultat |
|---|---|---|---|
| repository_test.dart | create, update, history, soft delete | CRUD, versions, historique, corbeille, champs indexés | Réussi |
| repository_test.dart | push/pull between two repositories with conflict detection | Échanges entre deux bases, détection de conflit, fusion | Réussi |
| visit_service_test.dart | seed libraries and create visit from template | Bibliothèques (31 types de locaux, 11 lots, 17 modèles), génération des points de contrôle | Réussi |
| visit_service_test.dart | threshold evaluation never auto-validates but proposes | Les seuils produisent une proposition, jamais un résultat de conformité | Réussi |
| visit_service_test.dart | calculators | Formules des calculateurs | Réussi |
| report_test.dart | demo scenario generates PDF, DOCX, XLSX, ZIP for every layout | Scénario DC-2027-001 → rapports dans tous les niveaux et mises en page ; validité des fichiers (PDF, OOXML) | Réussi |
| sync_test.dart | crypto: seal/open with AAD, tamper detection | AES-256-GCM, rejet des messages altérés | Réussi |
| sync_test.dart | LAN pairing + bidirectional sync with files over HTTP | Hôte embarqué réel sur HTTP local : appairage par code, synchronisation dans les deux sens, transfert de fichiers | Réussi |
| backup_security_test.dart | encrypted backup, verify, wrong password, project restore, tamper detection | Sauvegarde chiffrée, vérification, mauvais mot de passe refusé, restauration d'un projet, altération détectée | Réussi |
| backup_security_test.dart | users, PIN policy, lockout, permissions | Création d'utilisateurs, règles du PIN, blocage après échecs, matrice des droits | Réussi |
| ui_smoke_test.dart | parcours principal — PC / iPad paysage (1600×1000) | Premier lancement, création administrateur, toutes les destinations, espace visite et ses 8 onglets, rapport et circuit de validation, verrouillage ; échec si débordement de mise en page | Réussi |
| ui_smoke_test.dart | parcours principal — iPad portrait (820×1180) | Idem | Réussi |
| ui_smoke_test.dart | parcours principal — iPhone portrait (390×844) | Idem, navigation inférieure + « Plus » | Réussi |
| server_interop_test.dart | Dart client syncs with FastAPI server | Voir 3.3 | Réussi (passe dédiée) |

### 3.2 Serveur (`server/tests/test_server.py`)

| Test | Ce qui est vérifié | Résultat |
|---|---|---|
| test_hello | Identification du serveur, version du protocole | Réussi |
| test_pairing_wrong_code_then_ok | Code erroné refusé, puis appairage correct | Réussi |
| test_push_pull_conflict_blobs_replay_revoke | Envoi/réception, conflit, fichiers, rejet du rejeu, révocation | Réussi |
| test_camera_role_limited | Le rôle caméra ne peut qu'envoyer des photos | Réussi |
| test_pull_paging | Pagination des réceptions | Réussi |

### 3.3 Interopérabilité

Le script démarre le serveur FastAPI réel sur 127.0.0.1:47899, ouvre une fenêtre d'appairage, puis le client Dart de l'application s'appaire avec le code, envoie et reçoit des données et des fichiers. Résultat : **réussi**. Le chiffrement X25519/HKDF/AES-GCM est donc compatible entre les deux implémentations.

## 4. Essai manuel de l'application compilée

Application compilée en mode release pour Linux et pilotée sous écran virtuel (Xvfb), avec captures d'écran :

| Étape | Résultat constaté |
|---|---|
| Premier lancement → création de l'administrateur | Compte créé, tableau de bord affiché |
| Fermeture / relance → déverrouillage par PIN | PIN accepté, données conservées |
| Paramètres → Données de démonstration → Charger | Projet DC-2027-001 créé (≈ 730 objets, en ≈ 3 s) |
| Ouverture de la visite de démonstration | 5 locaux, points de contrôle par lot |
| Locaux & contrôles (vue deux panneaux) | Affichage correct, onglets lisibles |
| Clic sur NC d'un point | Fiche du point ouverte ; progression mise à jour (2/120 · 2 NC) |

Défauts trouvés lors de cet essai puis corrigés avant cette campagne : onglets peu lisibles sur la barre bleue, points de contrôle mélangés entre lots, lenteur du chargement de la démonstration (écritures groupées en transaction), deux menus identiques dans la barre d'application de la visite.

## 5. Non exécuté — à réaliser sur les plateformes cibles

| Élément | Raison | Procédure |
|---|---|---|
| Exécution sous Windows 11 (installation, règle de pare-feu) | Compilé par GitHub Actions, pas exécuté | `scripts\build_windows.ps1` (doc 06) |
| Signature et exécution iPad / iPhone | Compilé non signé par GitHub Actions ; signature avec le compte Apple de WHITE-TEK | `scripts/build_ios.sh` (doc 07) |
| Caméra, lecteur QR, Face ID / Touch ID / Windows Hello, géolocalisation | Matériel absent | Recette § 6 |
| Synchronisation entre appareils physiques sur un vrai Wi-Fi | Un seul poste | Recette § 6 (le protocole est testé en HTTP local réel, § 3) |
| Déploiement Docker + Caddy (HTTPS) | Pas de domaine ni de Docker disponible | `deploy/` (doc 09) |
| Module IA avec un vrai fournisseur | Aucune clé d'API utilisée (et aucune donnée envoyée à un service externe) | Paramètres → IA |
| Rendu DOCX dans Microsoft Word | Word non disponible ; structure OOXML vérifiée par test | Ouvrir un export DOCX dans Word |

## 6. Recette à réaliser par WHITE-TEK sur les appareils cibles

1. Windows : installer, créer l'administrateur, charger la démonstration, générer un rapport PDF/DOCX, ouvrir le DOCX dans Word.
2. iPad : installer, appairer avec le PC (QR code), synchroniser, renseigner 10 points, prendre 3 photos, annoter, synchroniser vers le PC.
3. iPhone : appairer en rôle caméra, cibler un local depuis l'iPad, prendre 2 photos, vérifier leur arrivée.
4. Modifier le même local sur PC et iPad hors réseau, puis synchroniser : vérifier l'écran Conflits.
5. Sauvegarde chiffrée sur clé USB → vérification → restauration d'un projet sur un autre appareil.
6. Face ID / Windows Hello, verrouillage automatique, verrouillage à la mise en arrière-plan.
7. Couper le Wi-Fi pendant une visite : vérifier que tout continue de fonctionner.

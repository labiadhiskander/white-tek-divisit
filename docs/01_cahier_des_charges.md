# WHITE-TEK DiVisit — Cahier des charges fonctionnel et matrice de conformité

Version du document : 1.0 — application V1.0.0

Ce document reprend les exigences du prompt de développement V1.0.0 (sections 1 à 32) sous forme de matrice. Pour chaque exigence : l'état réel dans la version livrée et l'endroit où elle est réalisée. Légende :

- **Réalisé** : implémenté et couvert par un test automatisé ou vérifié dans l'application en exécution.
- **Réalisé (non testé sur la cible)** : implémenté, mais l'environnement de développement (Linux) ne permet pas de l'exécuter sur la plateforme visée (Windows, iPad, iPhone).
- **Partiel** : une partie de l'exigence est couverte ; la limite est indiquée.
- **Hors V1** : non réalisé dans cette version.

## 1. Objectif et utilisateurs

| Exigence | État | Réalisation |
|---|---|---|
| Application réelle, opérationnelle, sans boutons factices | Réalisé | Toutes les actions de l'interface appellent un service réel ; tests d'interface `ui_smoke_test.dart` |
| Usage interne WHITE-TEK : ingénieurs, techniciens, chefs de projet, vérificateurs, approbateurs | Réalisé | Rôles `admin`, `ingenieur`, `technicien`, `verificateur`, `approbateur`, `lecteur` (doc 09) |

## 2. Plateformes

| Exigence | État | Réalisation |
|---|---|---|
| Windows 11 x64 (PC Core Ultra 5, sans GPU dédié) | Réalisé (non testé sur la cible) | Projet `app/windows`, script `build_windows.ps1`, installateur Inno Setup ; mêmes écrans testés sous Linux desktop |
| iPadOS (usage principal terrain) | Réalisé (non testé sur la cible) | Projet `app/ios`, iOS 15.5 minimum, interface tablette testée en 820×1180 |
| iOS iPhone (caméra compagnon, consultation) | Réalisé (non testé sur la cible) | Interface téléphone testée en 390×844, mode « caméra compagnon » |
| Un seul code source | Réalisé | Flutter/Dart |

## 3–4. Hors ligne et données

| Exigence | État | Réalisation |
|---|---|---|
| Fonctionnement complet sans Internet | Réalisé | Aucune fonction essentielle ne dépend du réseau ; SQLite local |
| Base locale robuste (transactions, arrêts brutaux) | Réalisé | SQLite WAL via Drift ; écritures groupées en transactions |
| Ne pas synchroniser une base SQLite active via OneDrive | Réalisé | La base reste dans le dossier de l'application ; seules les sauvegardes `.dvbak` (fichiers fermés) peuvent être placées dans OneDrive |
| Hiérarchie Client → Projet → Site → Bâtiment → Niveau → Local → Lot → Équipement → Point de contrôle → Observation | Réalisé | Table générique `entities` + registre de 23 types (doc 03) |
| Historique des modifications, corbeille | Réalisé | Tables `entity_versions`, suppression logique, écran Corbeille |

## 5–6. Synchronisation PC / iPad / iPhone

| Exigence | État | Réalisation |
|---|---|---|
| Synchronisation LAN sans Internet | Réalisé | Serveur embarqué (shelf) sur PC ou iPad ; `sync_test.dart` |
| Appairage par QR code ou code temporaire | Réalisé | X25519 + code à 6 chiffres, fenêtre limitée dans le temps |
| Échanges chiffrés | Réalisé | AES-256-GCM, anti-rejeu (doc 05) |
| iPhone caméra compagnon | Réalisé | Rôle `camera` (envoi de photos uniquement), cible de capture choisie sur la tablette |
| Synchronisation distante facultative, activée par l'administrateur | Réalisé | Serveur FastAPI, HTTPS obligatoire hors LAN, paramètre administrateur `sync.remoteEnabled` |
| Ne jamais exposer le serveur local à Internet | Réalisé | Le serveur embarqué refuse les adresses publiques ; le serveur FastAPI écoute sur 127.0.0.1 par défaut |
| Conflits : détection, comparaison, fusion champ par champ | Réalisé | Table `conflicts`, écran de résolution ; `sync_test.dart` |
| Synchronisation iOS en arrière-plan | Partiel | iOS suspend les applications en arrière-plan : synchronisation au premier plan uniquement |

## 7–9. Tableau de bord, clients, projets, sites

| Exigence | État | Réalisation |
|---|---|---|
| Tableau de bord (indicateurs, visites à venir, dernières modifications, état de l'appareil) | Réalisé | `dashboard_screen.dart` |
| Fiches clients (contacts) et projets (référence, mission, phase, intervenants) | Réalisé | Formulaires générés par le registre de champs |
| Arborescence sites / bâtiments / niveaux / locaux | Réalisé | Onglet « Sites & locaux » du projet |
| Recherche globale | Réalisé | `search_screen.dart` (titre, référence, texte) |

## 10–12. Visites, types de locaux, lots

| Exigence | État | Réalisation |
|---|---|---|
| Création de visite : vierge, depuis modèle, depuis visite précédente, depuis checklist | Réalisé | `newVisitFlow` |
| 17 modèles de visite | Réalisé | Bibliothèque (doc 13) |
| 31 types de locaux avec lots par défaut | Réalisé | Bibliothèque modifiable |
| 11 lots techniques | Réalisé | L01 à L11 (doc 13) |
| Participants, horaires, objectifs, périmètre, consignes de sécurité | Réalisé | Fiche visite |
| Statuts de visite (planifiée, en cours, terminée…) | Réalisé | Démarrer / terminer depuis l'espace visite |

## 13. Checklists et points de contrôle

| Exigence | État | Réalisation |
|---|---|---|
| Points de contrôle générés par local et par lot | Réalisé | `VisitService.generateCheckpoints` ; `visit_service_test.dart` |
| Résultats Conforme / Non conforme / À vérifier / Sans objet en un geste | Réalisé | Boutons rapides C / NC / ? / NA |
| Seuils et valeurs attendues : proposition uniquement, jamais de conformité automatique | Réalisé | Texte « proposition uniquement » ; l'utilisateur choisit le résultat |
| Éditeur de checklists | Réalisé | Bibliothèque → Checklists |
| Nature de l'information (visuel, mesure, déclaratif, documentaire, hypothèse) | Réalisé | Champ `nature`, repris dans les rapports |

## 14–15. Photos et annotations

| Exigence | État | Réalisation |
|---|---|---|
| Prise de vue (iPad/iPhone), import multiple (tous appareils) | Réalisé (caméra non testée sur la cible) | `image_picker`, `file_picker` |
| Numérotation automatique, légende, inclusion au rapport | Réalisé | |
| Original conservé, annotation non destructive | Réalisé | Version annotée stockée séparément (SHA-256) |
| Outils : flèche, rectangle, cercle, texte, numéro, surlignage, floutage, recadrage | Réalisé | `annotate_screen.dart` |
| Géolocalisation des photos (facultative) | Réalisé | Paramètre `photo.gps`, désactivé par défaut |
| Photos avant / après | Réalisé | Réserves : photos avant / après |

## 16–17. Notes, dictée, mesures, calculateurs

| Exigence | État | Réalisation |
|---|---|---|
| Observations libres, phrases types | Réalisé | Bibliothèque « Phrases types » |
| Dictée vocale | Réalisé | Dictée système (micro du clavier iOS, Win+H Windows) : aucun audio traité par l'application |
| Relevés de mesures (valeur, unité, attendu, instrument, conditions) | Réalisé | Onglet Mesures, export Excel |
| Calculateurs (9) : surface/volume, puissances mono/tri, puissance apparente, autonomie batterie, froid, uniformité d'éclairement, taux d'occupation, densité de puissance | Réalisé | `calculators.dart` ; résultat enregistrable comme mesure avec sa formule |

## 18. Équipements

| Exigence | État | Réalisation |
|---|---|---|
| Fiche équipement (marque, modèle, n° de série, caractéristiques, état) | Réalisé | |
| Lecture QR / code-barres | Réalisé (non testé sur la cible) | `mobile_scanner` sur iPad/iPhone ; saisie manuelle sur Windows |
| OCR plaque signalétique avec validation manuelle | Partiel | Via le module IA facultatif (désactivé par défaut), chaque champ proposé est validé un par un ; pas d'OCR hors ligne embarqué en V1 |

## 19. Documents et plans

| Exigence | État | Réalisation |
|---|---|---|
| Import de documents (PDF, images, Office) | Réalisé | Onglet Documents du projet |
| Visionneuse PDF, navigation, zoom | Réalisé | `pdfrx` |
| Repères numérotés sur plan, liés aux constats | Réalisé | Entités `plan_pin` en coordonnées normalisées |

## 20. Anomalies et réserves

| Exigence | État | Réalisation |
|---|---|---|
| Registre (criticité, risque, action corrective, responsable, échéance, statut) | Réalisé | `anomalies_screen.dart`, filtres et tri par criticité |
| Création depuis un point de contrôle non conforme | Réalisé | Photos du point reprises en « photos avant » |
| Export Excel | Réalisé | `xlsx_writer.dart` |

## 21–22. Rapports et exports

| Exigence | État | Réalisation |
|---|---|---|
| 10 types de rapports | Réalisé | Compte rendu de visite, visite technique, relevés, photographique, diagnostic préliminaire, inspection, audit interne, état des lieux, suivi des réserves, réception |
| 4 niveaux (synthétique, standard, détaillé, photographique) | Réalisé | `report_builder.dart` ; `report_test.dart` |
| PDF texte sélectionnable, sommaire, en-têtes/pieds, mises en page photos (une par ligne, deux côte à côte, photo + commentaire, pleine largeur, avant/après) | Réalisé | `pdf_renderer.dart` (vérifié visuellement) |
| DOCX modifiable (styles Titre, sommaire Word, tableaux) | Réalisé | `docx_renderer.dart` |
| XLSX / CSV / ZIP (rapport + photos + annexes) | Réalisé | `export_service.dart` |
| Distinction constat / mesure / déclaratif / hypothèse dans le rapport | Réalisé | |
| Identité WHITE-TEK (logo, couleurs, mentions) paramétrable | Réalisé | Paramètres → Identité visuelle des rapports |

## 23. Validation, indices, signatures

| Exigence | État | Réalisation |
|---|---|---|
| Circuit brouillon → vérification → approbation → émis, selon les droits | Réalisé | Étapes de `report_screen.dart` |
| Indices de révision (A, B, C…), verrouillage après validation | Réalisé | Nouvel indice = copie modifiable |
| Signatures manuscrites, non présentées comme qualifiées | Réalisé | Mention eIDAS affichée lors de la capture et dans le rapport |

## 24. Bibliothèque de normes

| Exigence | État | Réalisation |
|---|---|---|
| Identification des textes (référence, titre, domaine) | Réalisé | Bibliothèque « Normes et référentiels » |
| Ne pas reproduire les normes protégées | Réalisé | Aucun contenu normatif embarqué |
| Pas de déclaration automatique de conformité | Réalisé | Toute conformité est un choix humain |

## 25. IA facultative

| Exigence | État | Réalisation |
|---|---|---|
| Désactivée par défaut | Réalisé | `ai.enabled = false` |
| Consentement explicite avant chaque envoi, destination affichée | Réalisé | Boîte de consentement, journalisation de chaque requête |
| IA locale possible (Ollama, LM Studio) ; option « IA locale uniquement » | Réalisé | Fournisseur compatible OpenAI ; refus des hôtes publics si `ai.localOnly` |
| Reformulation, orthographe, structuration, synthèse, recommandations, conclusion, traduction, plaque signalétique, classement de photos | Réalisé | `AiTask` ; validation humaine systématique |

## 26. Interface

| Exigence | État | Réalisation |
|---|---|---|
| FR / EN | Réalisé | Français par défaut, anglais dans Paramètres |
| Thème clair / sombre, taille du texte | Réalisé | |
| Responsive PC / tablette / téléphone | Réalisé | Tests à 1600×1000, 820×1180, 390×844 |
| Utilisable avec gants / en extérieur | Partiel | Cibles tactiles ≥ 48 px, fort contraste ; pas de mode « gants » dédié |

## 27. Sécurité

| Exigence | État | Réalisation |
|---|---|---|
| Utilisateurs locaux, PIN (PBKDF2), biométrie | Réalisé (biométrie non testée sur la cible) | `security_service.dart`, `local_auth` |
| Rôles et droits | Réalisé | Matrice dans la doc 09 |
| Verrouillage automatique | Réalisé | Délai paramétrable ; verrouillage à la mise en arrière-plan sur iPad/iPhone |
| Journal d'audit | Réalisé | Paramètres → Journal |
| Secrets dans le trousseau système | Réalisé | `flutter_secure_storage` |

## 28. Sauvegarde / restauration

| Exigence | État | Réalisation |
|---|---|---|
| Sauvegarde complète chiffrée, vérifiable | Réalisé | `.dvbak` AES-256-GCM ; `backup_security_test.dart` |
| Restauration complète ou par projet | Réalisé | Doc 10 |
| Sauvegarde automatique | Réalisé | Quotidienne, conservation des 10 dernières |

## 29. Scénario de démonstration

| Exigence | État | Réalisation |
|---|---|---|
| Projet fictif « DC-2027-001 — Visite technique Data Center » | Réalisé | Paramètres → Données de démonstration ; 5 locaux, visite, constat d'éclairage, mesure, anomalie, photo fictive marquée « PHOTO FICTIVE - DEMO » |
| Données clairement fictives | Réalisé | Mentions « fictif » dans tous les champs, bandeau dans le tableau de bord |
| Suppression des données de démonstration | Réalisé | Bouton dédié |

## 30–31. Tests et livrables

| Livrable | Emplacement |
|---|---|
| 1. Cahier des charges | ce document |
| 2. Architecture | docs/02 |
| 3. Schéma BDD | docs/03 |
| 4. Arborescence | README.md |
| 5. Code source | app/, server/ |
| 6. Scripts de build | scripts/ |
| 7. Serveur de synchronisation | server/, deploy/ |
| 8. Installateur Windows | installer/windows/divisit.iss (à compiler sur Windows) |
| 9. Projet iOS | app/ios/ |
| 10. Instructions de signature Apple | docs/07 |
| 11–12. Guides d'installation | docs/06, docs/07 |
| 13. Guide utilisateur | docs/08 |
| 14. Guide administrateur | docs/09 |
| 15. Modèles de rapports | docs/13 + moteur de rapports |
| 16. Checklists | docs/13 + bibliothèque |
| 17. Données de démonstration | app/lib/seed/demo.dart |
| 18. Documentation API | docs/05 |
| 19. Guide sauvegarde | docs/10 |
| 20. Rapport de tests | docs/11 + docs/test-results/ |
| 21. CHANGELOG | CHANGELOG.md |
| 22. Licences des dépendances | DEPENDENCIES.md |
| 23. Procédure de mise à jour | docs/12 |
| 24. Conception UX/UI | docs/04 |
| 25. Dépôt Git structuré | ce dépôt |

## 32. Limites de la version 1.0.0

1. Compilation Windows et iOS non réalisée dans l'environnement de développement : à faire sur les machines cibles avec les scripts fournis (docs 06 et 07).
2. Synchronisation iOS au premier plan uniquement.
3. Pas d'OCR hors ligne embarqué ; OCR via IA facultative avec validation manuelle.
4. Signatures manuscrites simples, non qualifiées au sens du règlement eIDAS.
5. Pas de mode multi-sociétés ni de gestion centralisée des comptes (utilisateurs locaux à chaque appareil).

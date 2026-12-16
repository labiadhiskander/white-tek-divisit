# Journal des modifications

Format inspiré de « Keep a Changelog ». Versions : [SemVer](https://semver.org/lang/fr/).

## [1.1.0] — 2026-12-16

### Version web et comptes en ligne
- **Version web** de l'application (même interface) : base SQLite dans le navigateur (WebAssembly + IndexedDB),
  photos et documents stockés dans la base locale, fonctionne hors ligne après connexion.
- **Module web PHP** (`web-module/`) pour hébergement mutualisé (OVH) : dossier `divisit/` à déposer dans le site,
  SQLite ou MySQL, même protocole chiffré que le serveur Python ; script `scripts/build_web_module.sh`.
- **Comptes utilisateurs** (serveur Python et module PHP) : identifiant + mot de passe (Argon2id), premier
  administrateur créé avec un code d'installation, rôles, blocage progressif, limitation par IP, révocation
  des appareils, changement / réinitialisation de mot de passe, journal.
- Connexion par compte : échange de clés X25519, mot de passe envoyé chiffré, clé propre à chaque appareil.
- Application PC / iPad / iPhone : *Synchronisation › Compte en ligne* (synchro automatique toutes les 2 min).
- **Couleurs de l'interface** personnalisables (principale, accent, fond) avec retour aux couleurs WHITE-TEK.
- Tableau de bord rafraîchi automatiquement après une synchronisation.
- CI : le module web est joint à chaque version publiée.

## [1.0.0] — 2026-12-14

Première version. Construite en 10 phases ; chaque phase est décrite ci-dessous avec ses limites.

### Phase 1 — Cadrage et architecture
- Choix techniques justifiés (Flutter 3.50 / Dart 3.14, SQLite + Drift, FastAPI) : `docs/02_architecture.md`.
- Dépôt Git structuré (`app/`, `server/`, `docs/`, `scripts/`, `installer/`, `deploy/`).

### Phase 2 — Données et hiérarchie
- Table générique `entities` pilotée par un registre de types (23 types métier) ; identifiant UUID,
  dates, appareil, version, état de synchronisation, historique des versions, journal d'audit, corbeille.
- Hiérarchie Client → Projet → Site → Bâtiment → Niveau → Local → Lot → Équipement → Point de contrôle → Observation.

### Phase 3 — Visites et contrôles
- Visites (tous les champs du cahier des charges), 17 modèles, duplication d'une visite précédente, checklists personnalisées.
- 31 types de locaux avec lots par défaut, 11 lots techniques et leurs points de contrôle.
- Saisie en un geste (C / NC / ? / NA), 6 résultats, 5 criticités, seuils proposés (jamais de conformité automatique).
- Relevés et mesures (instrument, étalonnage, conditions), 9 calculateurs avec formule et hypothèses.
- Réserves / anomalies (statuts, criticité, échéance, avant/après), registre Excel.

### Phase 4 — Photos et documents
- Appareil photo, prises successives, import ; numérotation automatique ; GPS seulement si activé.
- Annotation (flèche, rectangle, cercle, texte, numéro, surlignage, floutage, rotation, recadrage) — original conservé.
- Documents et plans PDF avec repères positionnés ; DWG/IFC en pièce jointe.
- Inventaire d'équipements, QR / code-barres (iPhone/iPad ; douchette sur PC), lecture de plaque assistée par IA avec validation champ par champ.

### Phase 5 — Rapports et exports
- 10 types de rapports, 4 niveaux de détail, 18 sections activables, 5 mises en page photographiques, portrait/paysage.
- PDF à texte sélectionnable (sommaire paginé, en-têtes de tableaux répétés, signets) ; DOCX modifiable (styles, sommaire, tableaux) ;
  XLSX, CSV, ZIP (originaux + annotées + rapport), paquet projet `.divisit`.
- Circuit Brouillon → Rédaction → À vérifier → À approuver → Validé → Diffusé → Archivé, indices V0.1…, signatures manuscrites
  numérisées (mention explicite : pas de signature électronique qualifiée eIDAS).

### Phase 6 — Synchronisation
- Hôte embarqué (PC) et serveur FastAPI facultatif, même protocole v1 : appairage QR / code à 6 chiffres (X25519 + HKDF),
  échanges AES-256-GCM, anti-rejeu, rôles complet / appareil photo / lecture, révocation.
- Reprise après coupure, fichiers par empreinte SHA-256 (jamais de doublon), conflits conservés et résolus champ par champ.
- Mode iPhone « appareil photo compagnon » avec cible définie depuis le PC/iPad.

### Phase 7 — Sécurité
- Comptes locaux, PIN (PBKDF2), biométrie (Face ID / Touch ID / Windows Hello), 6 rôles, verrouillage automatique, journal.

### Phase 8 — Sauvegarde et IA
- Sauvegardes `.dvbak` cohérentes (instantané SQLite), chiffrées AES-256-GCM, vérifiables, restauration totale ou par projet, sauvegarde quotidienne.
- Assistance IA facultative (désactivée par défaut, consentement à chaque envoi, relecture obligatoire, API Anthropic ou serveur local).

### Phase 9 — Interface et plateformes
- Interface FR/EN, thèmes clair/sombre, taille du texte, mise en page PC / iPad / iPhone.
- Configuration iOS (autorisations, réseau local, Face ID), Windows (fenêtre, métadonnées), installeur Inno Setup, scripts de build.

### Phase 10 — Qualité et documentation
- Tests automatisés : voir `docs/11_rapport_de_tests.md` (résultats réellement exécutés).
- Guides utilisateur, administrateur, installation Windows/iOS, signature Apple, API, sauvegarde, mise à jour.

### Limites connues (V1.0.0)
- Builds Windows et iOS non exécutés dans l'environnement de développement (Linux) : scripts et procédures fournis ; à valider sur poste Windows 11 et Mac.
- OCR de plaque signalétique uniquement via l'IA facultative ; pas d'OCR hors ligne.
- Lecture QR par caméra sur iPhone/iPad ; sur PC, saisie clavier ou douchette USB.
- DWG / IFC : pièces jointes sans visualisation.
- Pas de connexion directe Microsoft 365 / SharePoint (exports déposables manuellement dans OneDrive).
- Dictée : clavier du système (micro iOS, Win + H) ; pas de moteur de reconnaissance intégré.

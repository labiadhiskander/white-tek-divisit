# Schéma de la base de données

Base SQLite locale (mode WAL) gérée par Drift (`app/lib/data/db.dart`). Fichier :
- Windows : `%APPDATA%\WHITE-TEK Engineering & Consulting\WHITE-TEK DiVisit\WHITE-TEK DiVisit\divisit.db`
- iPad / iPhone : conteneur de l'application (`Library/Application Support/WHITE-TEK DiVisit/divisit.db`)

Les photos et documents sont stockés hors base dans `media/files/<2 premiers caractères>/<sha256>.<ext>` (+ miniatures).

## Choix : table générique pilotée par un schéma
Les 23 types métier partagent une table `entities` ; leurs champs sont décrits dans un registre (`app/lib/domain/schema.dart`)
qui pilote aussi les formulaires, la synchronisation et les exports. Avantages : un seul mécanisme de version, d'historique,
de corbeille et de synchronisation pour tous les objets ; ajout d'un champ sans migration SQL. Les colonnes les plus
interrogées sont indexées (type, parent, projet, visite, local, lot, statut, criticité).

## Tables

### entities
| Colonne | Type | Rôle |
|---|---|---|
| id | TEXT PK | UUID v4 |
| type | TEXT | client, project, site, building, level, room, equipment, visit, checkpoint, observation, anomaly, measurement, photo, document, plan_pin, report, room_type, lot_def, checklist, visit_template, phrase, standard, instrument (+ capture_target technique) |
| parent_id, project_id, visit_id, room_id, lot_code | TEXT | rattachements (indexés) |
| ref, title, status, criticality | TEXT | colonnes dérivées des données pour le tri / filtrage |
| sort_order | INT | ordre d'affichage |
| data | TEXT (JSON) | champs métier |
| created_at, updated_at | INT (ms UTC) | dates |
| created_by | TEXT | utilisateur |
| device_id | TEXT | appareil de la dernière modification |
| version | INT | incrémentée à chaque modification |
| synced_version | INT | dernière version acquittée par l'hôte |
| sync_state | TEXT | pending / synced / conflict |
| seq | INT | compteur local de modifications (pagination de synchronisation) |
| deleted | BOOL | corbeille (suppression logique, synchronisée) |

### entity_versions — historique
id, entity_id, version, snapshot (JSON complet), saved_at, device_id, origin (local / remote / conflict / resolution).

### conflicts
id (`<entity_id>:<version distante>`), entity_id, entity_type, local_snapshot, remote_snapshot, peer, detected_at, resolved, resolution.

### audit_log
id, ts, user_name, action, entity_type, entity_id, details. Actions : create, update, delete, restore, purge, conflict,
resolve_conflict, export, report_status, report_revision, pair_peer, ai_config, ai_accepted, backup…

### users (jamais synchronisée)
id, name, initials, role, pin_hash (PBKDF2-HMAC-SHA256 120 000 itérations), pin_salt, biometric, active, created_at, failed_attempts.

### blobs
sha256 PK, file_name, mime, size, created_at, present.

### paired_devices (côté hôte)
device_id, name, role, paired_at, last_seen, revoked. La clé de session est dans le coffre du système (Trousseau / DPAPI).

### sync_peers (côté client)
id (host_id), name, url, kind (lan / remote), last_seq, last_sync_at, last_result, enabled.

### settings
key, value (préférences, identité visuelle, paramètres de sauvegarde, IA, synchronisation…).

## Principaux champs métier (JSON `data`)
- **visit** : number, subject, visitType, status, date, startTime, endTime, address, access, participants[], companies[],
  siteManager, objectives, scope, referenceDocs[], constraints, safety, summary, conclusion, actions, nextVisit,
  roomLots {roomId: [lots]}, previousVisitId, templateId.
- **checkpoint** : code, description, criterion, standardRef, result, measuredValue, unit, expected, nature, observation,
  diagnosis, recommendation, criticality, responsible, dueDate.
- **anomaly** : number (A-001), date, description, criticality, risk, recommendation, correctiveAction, responsible, dueDate,
  status, closedDate, proof, beforePhotos[], afterPhotos[], checkpointId, equipmentId.
- **measurement** : number (M-001), label, kind, value, unit, expected, measuredAt, instrument, instrumentRef, calibration,
  conditions, comment, calcFormula.
- **photo** : number (P001), sha, annotatedSha, annotations {turns, crop, shapes}, caption, observation, includeInReport,
  takenAt, device, gps (si activé), fileName.
- **report** : title, docRef, kind, level, status, revision, date, orientation, photoLayout, photoMaxSide, photoQuality,
  onlySelectedPhotos, disabledSections[], revisions[], approvals {author, checker, approver: {name, date, comment, signatureSha}}.

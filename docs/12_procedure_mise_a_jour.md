# WHITE-TEK DiVisit — Procédure de mise à jour

Version du document : 1.0 — application V1.0.0

## 1. Numérotation

`MAJEUR.MINEUR.CORRECTIF+BUILD` (ex. `1.0.0+1`), défini dans `app/pubspec.yaml` (`version:`). Le numéro de build doit augmenter à chaque version distribuée (exigence Apple).

| Changement | Exemple |
|---|---|
| Correctif sans changement de données | 1.0.1 |
| Nouvelle fonction, migration de base compatible | 1.1.0 |
| Changement de protocole de synchronisation ou de format incompatible | 2.0.0 |

Tous les appareils d'une équipe doivent utiliser la même version **majeure** pour se synchroniser (le protocole est versionné : `v1`).

## 2. Côté développement

1. Mettre à jour le code, les tests et le `CHANGELOG.md`.
2. Si le schéma de base change :
   - incrémenter `schemaVersion` dans `app/lib/data/db.dart` ;
   - ajouter le paramètre `onUpgrade` à la `MigrationStrategy` existante (`app/lib/data/db.dart`) avec les étapes de migration (jamais de suppression de colonne contenant des données sans copie préalable) ;
   - régénérer le code Drift : `cd app && dart run build_runner build --delete-conflicting-outputs` ;
   - les champs métier étant en JSON dans `entities.data`, ajouter un champ à un type d'objet **ne nécessite pas** de migration : il suffit de le déclarer dans `app/lib/domain/schema.dart`.
3. Mettre à jour la version dans `app/pubspec.yaml` et dans `installer/windows/divisit.iss` (`#define AppVersion`).
4. Exécuter `./scripts/run_tests.sh` ; joindre les journaux `docs/test-results/` au rapport de tests.
5. Mettre à jour `DEPENDENCIES.md` si des dépendances ont changé (`flutter pub deps`, `pip freeze`).
6. Committer, étiqueter : `git tag v1.0.1`.

## 3. Distribution

### Windows
1. Sur le PC de build : `scripts\build_windows.ps1` → nouvel installateur `.exe` et `.zip` portable.
2. Sur chaque PC : **faire une sauvegarde** (Paramètres → Sauvegarde et restauration), fermer DiVisit, lancer le nouvel installateur. L'installation se fait par-dessus l'ancienne version ; les données (`%APPDATA%\WHITE-TEK Engineering & Consulting\WHITE-TEK DiVisit`) sont conservées.
3. Version portable : remplacer le dossier de l'application ; les données ne sont pas dans ce dossier.

### iPad / iPhone
1. Sur le Mac : `./scripts/build_ios.sh <TEAM_ID>` avec un numéro de build supérieur.
2. Distribuer comme la première fois (TestFlight, Apple Business Manager / MDM, ou ad hoc) ; voir la [doc 07](07_installation_ios_signature_apple.md). La mise à jour conserve les données de l'application.
3. Synchroniser chaque iPad **avant** la mise à jour pour ne laisser aucune modification uniquement locale.

### Serveur de synchronisation
```bash
cd deploy
git pull
docker compose build divisit && docker compose up -d
```
Sans Docker : arrêter le service, sauvegarder le dossier de données, `pip install -r requirements.txt`, redémarrer.

## 4. Ordre recommandé

1. Sauvegarde de tous les appareils et du serveur.
2. Synchronisation complète de tous les appareils.
3. Mise à jour du serveur (s'il y en a un), puis du PC hôte, puis des iPad/iPhone.
4. Synchronisation de contrôle et vérification d'un rapport existant.

## 5. Retour arrière

- Windows : réinstaller la version précédente ; si la base a été migrée vers un schéma plus récent, restaurer la sauvegarde faite avant la mise à jour (Restauration complète).
- iPad/iPhone : réinstaller la version précédente (TestFlight / MDM) puis, si nécessaire, restaurer la sauvegarde.
- Serveur : revenir à l'image précédente et restaurer le dossier de données.

La base précédente est également conservée automatiquement lors d'une restauration complète (sous-dossier `safety/`).

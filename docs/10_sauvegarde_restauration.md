# WHITE-TEK DiVisit — Sauvegarde et restauration

Version du document : 1.0 — application V1.0.0

## 1. Principe

Les données de l'application (base SQLite + photos et documents) restent dans le dossier privé de l'application. **Ne copiez jamais ce dossier ni la base active dans OneDrive, un NAS ou une clé USB** : une base SQLite ouverte copiée à chaud peut être corrompue.

La sauvegarde produit un **fichier unique et fermé** `divisit_sauvegarde_AAAAMMJJ_hhmmss.dvbak`, qui peut, lui, être placé sans risque sur un disque externe, une clé USB, un NAS ou un dossier OneDrive.

## 2. Contenu et sécurité d'une sauvegarde

| Élément | Détail |
|---|---|
| Base | Instantané cohérent (`VACUUM INTO`) pris sans arrêter l'application |
| Fichiers | Toutes les photos (originaux et annotées), documents, signatures, logo |
| Chiffrement | Facultatif mais recommandé : AES-256-GCM, fichier par fichier ; clé dérivée du mot de passe par PBKDF2-HMAC-SHA256 (200 000 itérations, sel aléatoire) |
| Mot de passe | 12 caractères minimum ; mémorisé dans le trousseau de l'appareil pour les sauvegardes automatiques. **Conservez-le à part** : sans lui, la sauvegarde est irrécupérable |
| Intégrité | Empreinte SHA-256 de chaque élément dans un manifeste chiffré ; toute altération est détectée |
| Non sauvegardés | Clés d'appairage et clé d'API IA (restent dans le trousseau de l'appareil) |

## 3. Créer une sauvegarde

Paramètres → **Sauvegarde et restauration** :
1. Choisissez le **dossier des sauvegardes** (disque externe, NAS, OneDrive…).
2. Saisissez le **mot de passe** de sauvegarde (première fois).
3. **Sauvegarder maintenant**. La taille et l'état du chiffrement s'affichent ; l'historique liste les sauvegardes réalisées.

Sur iPad/iPhone, la sauvegarde est ensuite proposée au partage (Fichiers, AirDrop, OneDrive…).

### Sauvegarde automatique
Activez **Sauvegarde automatique quotidienne (10 dernières conservées)** : une sauvegarde est créée au plus une fois par 24 h pendant l'utilisation de l'application, dans le dossier choisi ; les **10 plus récentes** sont conservées.

Stratégie conseillée (règle 3-2-1) : sauvegarde automatique quotidienne sur le PC du bureau vers un disque/NAS + copie hebdomadaire hors site (OneDrive ou disque externe stocké ailleurs).

## 4. Vérifier une sauvegarde

Paramètres → Sauvegarde et restauration → **Vérifier une sauvegarde** : l'application ouvre le fichier, déchiffre le manifeste, recalcule l'empreinte de chaque élément et affiche le nombre d'objets et de fichiers, ou les erreurs détectées (mot de passe incorrect, fichier altéré ou incomplet). Faites ce contrôle au moins une fois par mois.

## 5. Restaurer

### 5.1 Restaurer un projet
Paramètres → Sauvegarde et restauration → **Restaurer un projet** : choisissez la sauvegarde puis le projet. Le projet, ses visites, constats, rapports et fichiers sont réimportés **sans toucher aux autres projets**. Le même mécanisme que la synchronisation est utilisé : les objets plus récents sur l'appareil ne sont pas écrasés, et les modifications divergentes apparaissent dans **Conflits**.

### 5.2 Restauration complète
Paramètres → Sauvegarde et restauration → **Restauration complète** :
1. La sauvegarde est vérifiée puis **préparée** (jamais appliquée sur la base en cours d'utilisation).
2. Fermez et relancez l'application : la restauration est appliquée au démarrage.
3. La base précédente est conservée dans le sous-dossier `safety/` du dossier de données (`avant_restauration_<horodatage>.db`).

Après une restauration complète, resynchronisez les autres appareils ; en cas de modifications divergentes, l'écran **Conflits** permet de choisir.

## 6. Changement d'appareil

1. Ancien appareil : créer et vérifier une sauvegarde chiffrée.
2. Nouvel appareil : installer DiVisit, créer l'administrateur, puis **Restauration complète**.
3. Ré-appairer l'appareil avec l'hôte (les clés d'appairage ne sont pas dans la sauvegarde, par sécurité) et ressaisir la clé d'API IA si utilisée.

## 7. Export de projet `.divisit`

Pour transmettre un projet à un autre poste sans synchronisation : Projet → menu → **Exporter le projet complet (.divisit)**, puis sur l'autre poste Clients & projets → **Importer un projet (.divisit)**. Ce n'est pas une sauvegarde complète.

## 8. Serveur de synchronisation

Voir la [doc 09 § 4.3](09_guide_administrateur.md) : sauvegarder le dossier de données du serveur (ou le volume Docker).

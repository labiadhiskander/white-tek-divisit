# API de synchronisation — protocole DiVisit v1

Le même protocole est implémenté par :
- l'**hôte embarqué** de l'application (PC du bureau d'études, `app/lib/services/sync/sync_host.dart`, port 47820) ;
- le **serveur FastAPI** facultatif (`server/divisit_server/app.py`), pour un serveur permanent (NAS, VM, cloud privé).

Le client est `app/lib/services/sync/sync_client.dart`. L'interopérabilité client Dart ↔ serveur Python est testée
(`app/test/server_interop_test.dart`, lancé par `scripts/run_tests.sh`).

## 1. Principes

| Sujet | Choix |
|---|---|
| Transport | HTTP sur le réseau local ; HTTPS obligatoire en mode distant (refus côté client sinon) |
| Confidentialité | Chiffrement applicatif de bout en bout AES-256-GCM, même sur HTTP local |
| Authentification | Clé de session par appareil établie à l'appairage (X25519 + HKDF-SHA256), jamais transmise |
| Anti-rejeu | Horodatage ±5 min + cache des nonces |
| Identité des données | UUID v4 par enregistrement, version entière, appareil, date de modification |
| Fichiers | Adressés par empreinte SHA-256 : un fichier n'est jamais transféré ni stocké deux fois |
| Conflits | Détectés par version de base ; les deux versions sont conservées et résolues par l'utilisateur |
| Mode LAN | Les adresses publiques sont refusées (10/8, 172.16/12, 192.168/16, 169.254/16, 127/8, fc00::/7, fe80::/10 autorisées) |

## 2. Appairage

1. L'hôte ouvre une fenêtre d'appairage (5 min, 5 essais, usage unique) : paire X25519 éphémère + code à 6 chiffres.
   Le QR code contient `{"dv":1,"u":"http://192.168.1.10:47820","h":"<host_id>","k":"<clé publique hôte base64>","c":"<code>"}`.
2. `POST /api/v1/pair/start` (JSON en clair) : `{"device_id","device_name","client_pub"}`
   → `{"host_id","host_name","host_pub","proof"}`.
3. Les deux parties calculent `transcript = SHA256(client_pub ‖ host_pub ‖ device_id ‖ 0x00 ‖ host_id)` puis
   `HKDF-SHA256(ikm = X25519(priv, pub), salt = "divisit-code:" + code, info = "divisit-pair-v1" ‖ transcript, 64 octets)`
   → `kc` (32 octets, preuves) et `ks` (32 octets, clé de session).
4. Le client vérifie `proof == HMAC-SHA256(kc, "host" ‖ transcript)` (le code est faux ou l'hôte usurpé sinon) ; si le QR code a été
   scanné, la clé publique de l'hôte doit être identique à celle du QR (protection contre l'interception).
5. `POST /api/v1/pair/finish` : `{"device_id","proof": HMAC-SHA256(kc, "client" ‖ transcript)}` → `{"ok":true,"role":…}`.

Le code n'est jamais transmis. Un mauvais code consomme un essai ; la fenêtre se ferme après succès.

## 3. Requêtes authentifiées

En-têtes : `x-dv-device: <device_id>`, `x-dv-time: <ms epoch>`.
Corps : `nonce (12 octets) ‖ AES-256-GCM(ks, JSON) ‖ tag (16 octets)`, données associées `"req <chemin> <device_id> <time>"`.
Réponse : même format, données associées `"resp <chemin> <device_id> <time>"`.

Erreurs (JSON en clair) : `401 unauthenticated | clock_skew | unknown_device | replay | bad_signature`, `403 read_only_device | pairing_closed`,
`404 not_found`, `422 integrity`.

| Point d'accès | Corps (déchiffré) | Réponse (déchiffrée) |
|---|---|---|
| `GET /api/v1/hello` (clair) | — | `{"app":"divisit","protocol":1,"host_id","host_name","pairing_open"}` |
| `POST /api/v1/ping` | `{}` | `{"host_time","max_seq"}` |
| `POST /api/v1/sync/push` | `{"changes":[{"row":<ligne>,"base_version":n}]}` (lots de 100) | `{"results":[{"id","accepted_version"} \| {"id","conflict":<ligne hôte>} \| {"id","error"}],"max_seq"}` |
| `POST /api/v1/sync/pull` | `{"since":seq,"limit":≤500}` | `{"changes":[<ligne>+seq],"next":seq,"more":bool}` |
| `POST /api/v1/blobs/missing` | `{"hashes":[sha256…]}` | `{"missing":[…]}` |
| `POST /api/v1/blobs/put/<sha>?name=<fichier>` | octets du fichier | `{"ok":true}` — 422 si l'empreinte ne correspond pas |
| `POST /api/v1/blobs/get/<sha>` | — | octets du fichier (en-tête `x-dv-name`) |

Ligne synchronisée : `id, type, parent_id, project_id, visit_id, room_id, lot_code, ref, title, status, criticality, sort_order,
data (objet JSON), created_at, updated_at, created_by, device_id, version, deleted`.

## 4. Algorithme du client

1. `ping` ; 2. envoi des fichiers référencés absents de l'hôte ; 3. `push` des modifications locales par lots
(acquittement → `version = synced_version = accepted_version`) ; 4. `pull` paginé depuis le dernier `seq` reçu, application
avec détection de conflit, téléchargement des fichiers manquants ; 5. enregistrement de l'horodatage et du résultat.
Chaque étape est idempotente : une coupure Wi-Fi reprend au dernier lot acquitté.

### Règle de conflit
Une modification est acceptée si sa `base_version` égale la version courante de l'hôte (ou si le contenu est identique).
Sinon l'hôte renvoie sa version ; le client enregistre un conflit (`conflicts`), passe l'élément en état `conflict`
et propose : garder la version locale, la version distante, ou fusionner champ par champ. Rien n'est écrasé silencieusement.

## 5. Rôles des appareils

| Rôle | Lecture | Écriture |
|---|---|---|
| `full` | tout | tout |
| `camera` (iPhone compagnon) | tout | `photo`, `observation`, `capture_target` uniquement + fichiers |
| `read` | tout | rien |

## 6. Serveur FastAPI — administration

```
python -m divisit_server --data ./data serve --host 127.0.0.1 --port 47820
python -m divisit_server --data ./data pair --role full --minutes 5 --url https://divisit.exemple.fr
python -m divisit_server --data ./data devices
python -m divisit_server --data ./data revoke <device_id>
python -m divisit_server --data ./data rename "Serveur bureau d'études"
```
Le serveur écoute sur 127.0.0.1 par défaut. Pour un accès distant : reverse-proxy HTTPS (`deploy/`) ou VPN, et
activation du mode distant par l'administrateur dans l'application. Ne jamais l'exposer directement sur Internet.

# WHITE-TEK DiVisit — Guide administrateur

Version du document : 1.0 — application V1.0.0

## 1. Rôles et droits

Les utilisateurs sont **locaux à chaque appareil** (Paramètres → Sécurité → Utilisateurs). Le premier compte créé est administrateur.

| Droit | admin | ingenieur | technicien | verificateur | approbateur | lecteur |
|---|:-:|:-:|:-:|:-:|:-:|:-:|
| Consulter | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| Créer / modifier | ✓ | ✓ | ✓ | | | |
| Supprimer (corbeille) | ✓ | ✓ | | | | |
| Gérer les bibliothèques | ✓ | ✓ | | | | |
| Rédiger un rapport | ✓ | ✓ | | | | |
| Vérifier un rapport | ✓ | | | ✓ | | |
| Approuver un rapport | ✓ | | | | ✓ | |
| Émettre un rapport | ✓ | ✓ | | | ✓ | |
| Synchroniser | ✓ | ✓ | ✓ | ✓ | ✓ | |
| Sauvegarder / restaurer | ✓ | ✓ | | | | |
| Utiliser l'IA (si activée) | ✓ | ✓ | ✓ | | | |
| Administration (utilisateurs, paramètres de sécurité, synchronisation distante, IA, journal) | ✓ | | | | | |

La matrice est définie dans `app/lib/services/security/security_service.dart` (`rolePerms`).

## 2. Sécurité de l'appareil

| Paramètre | Défaut | Recommandation |
|---|---|---|
| Code PIN | 6 à 8 chiffres, suites simples refusées | Un PIN différent par utilisateur |
| Stockage du PIN | PBKDF2-HMAC-SHA256, 120 000 itérations, sel aléatoire | — |
| Biométrie (Face ID, Touch ID, Windows Hello) | Désactivée | Activable par utilisateur ; le PIN reste toujours possible |
| Verrouillage automatique | 5 min | 1 à 30 min ; « Jamais » est déconseillé |
| Verrouillage en arrière-plan (iPad/iPhone) | Actif | — |
| Secrets (clés d'appairage, clé d'API IA, mot de passe de sauvegarde) | Trousseau iOS / DPAPI Windows | Ne jamais les écrire ailleurs |

Recommandations système : chiffrement du disque (BitLocker sous Windows ; activé d'office sur iPad/iPhone avec code), session Windows protégée, appareils iOS gérés par MDM si disponible.

**Journal d'audit** (Paramètres → Journal) : connexions, échecs de PIN, créations/suppressions, synchronisations, appairages, sauvegardes, restaurations, requêtes IA (destination et volume, jamais le contenu), changements de configuration.

## 3. Synchronisation sur le réseau local

- Le PC du bureau joue le rôle d'**hôte** (Paramètres → Synchronisation & photos → « Démarrer l'hôte automatiquement » pour qu'il démarre avec l'application).
- Port par défaut : **47820/TCP**. L'installateur Windows crée une règle de pare-feu limitée au profil **Privé**. Vérifiez que le réseau Wi-Fi du bureau est classé « Privé » dans Windows.
- L'hôte refuse toute connexion provenant d'une adresse IP publique.
- Appairage : fenêtre limitée dans le temps, code à 6 chiffres, échange de clés X25519. Rôles : **complet**, **caméra** (envoi de photos uniquement), **lecture seule**.
- **Révoquer** un appareil perdu : Synchronisation → Appareils appairés → Révoquer. Ses requêtes sont immédiatement refusées.

## 4. Serveur de synchronisation (bureau, NAS ou serveur distant)

Le serveur FastAPI (`server/`) implémente le même protocole que l'hôte embarqué. Il est utile pour un poste toujours allumé, un NAS ou un accès distant.

### 4.1 Installation locale (Python 3.11+)

```bash
cd server
python3 -m venv .venv && . .venv/bin/activate
pip install -r requirements.txt
python -m divisit_server --data /srv/divisit serve --host 0.0.0.0 --port 47820   # LAN uniquement
python -m divisit_server --data /srv/divisit pair --role full --minutes 5         # affiche code + QR
python -m divisit_server --data /srv/divisit devices                              # lister
python -m divisit_server --data /srv/divisit revoke <device_id>                   # révoquer
python -m divisit_server --data /srv/divisit rename "Serveur WHITE-TEK"
```

Par défaut le serveur écoute sur **127.0.0.1** : il n'est jamais exposé sans configuration explicite.

### 4.2 Synchronisation distante (facultative)

Désactivée par défaut. Pour l'autoriser :
1. Sur chaque appareil : Paramètres → Synchronisation & photos → **Autoriser la synchronisation distante (administrateur)**.
2. Déployer le serveur derrière HTTPS. Exemple fourni (`deploy/`) :
   ```bash
   cd deploy
   # remplacer divisit.example.invalid par votre domaine dans Caddyfile
   docker compose up -d
   docker compose exec divisit python -m divisit_server pair --url https://VOTRE_DOMAINE
   ```
   Caddy obtient automatiquement le certificat TLS.
3. Restreindre l'accès (filtrage IP du bureau, VPN) chaque fois que possible. Ne jamais publier le port 47820 directement sur Internet.

L'application refuse un serveur distant en HTTP simple. Les données restent chiffrées de bout en bout au niveau applicatif (AES-256-GCM) en plus de TLS.

### 4.3 Sauvegarde du serveur

Sauvegardez le dossier `--data` (base `divisit_server.db` et dossier `blobs/`) serveur arrêté, ou le volume Docker `divisit-data`.

### 4.4 Comptes en ligne (version web et connexion par mot de passe)

Depuis la 1.1.0, le serveur (Python ou module PHP du site) gère des **comptes** : identifiant + mot de passe.
- Module PHP sur l'hébergement du site : voir [docs/web-module/INSTALLATION-OVH.md](web-module/INSTALLATION-OVH.md).
- Serveur Python : définir `DIVISIT_SETUP_CODE` (12 caractères minimum) pour créer le premier administrateur
  depuis le navigateur, ou en ligne de commande : `python -m divisit_server --data /srv/divisit create-user --role admin chef`.
  Autres commandes : `users`, `reset-password <identifiant>`. Pour servir aussi la version web : `DIVISIT_WEB_DIR=<build/web>`.
- Gestion depuis l'application : *Paramètres › Comptes et appareils* (créer, changer le rôle, réinitialiser le mot de passe,
  désactiver — ce qui révoque ses appareils —, révoquer un appareil, journal). Le dernier administrateur actif ne peut pas être désactivé.
- Règles : mot de passe ≥ 12 caractères, différent de l'identifiant, non trivial ; blocage progressif après 5 erreurs ;
  un changement de mot de passe déconnecte les autres appareils du compte.
- PC / iPad : *Synchronisation › Compte en ligne › Se connecter* (adresse, identifiant, mot de passe).

## 5. Module IA (facultatif)

Désactivé par défaut. Paramètres → **IA** (administrateur) :

| Paramètre | Description |
|---|---|
| Activer | Interrupteur général |
| Fournisseur | **API Anthropic** (modèle par défaut `claude-opus-5-5`) ou **compatible OpenAI** (Ollama, LM Studio, vLLM, serveur privé) |
| URL de base | ex. `https://api.anthropic.com` ou `http://192.168.1.20:11434` |
| Modèle | identifiant du modèle |
| Clé d'API | stockée dans le trousseau, jamais dans la base ni les sauvegardes |
| IA locale uniquement | refuse toute URL dont l'hôte n'est pas une adresse privée |

Garanties : avant **chaque** envoi, l'utilisateur voit la destination et le contenu envoyé et doit confirmer ; chaque requête est journalisée ; toute réponse est une proposition à valider. Pour des données confidentielles, privilégier une IA locale avec « IA locale uniquement ».

## 6. Bibliothèques et identité

- Bibliothèque : types de locaux, lots, checklists, modèles de visite, phrases types, normes (identification seulement), instruments. Export/import JSON pour diffuser une bibliothèque commune à tous les appareils (ou synchronisation).
- Paramètres → **Identité visuelle des rapports** : nom de la société, adresse, logo, couleur principale, mention de confidentialité des rapports.

## 7. Déploiement d'un parc

1. Installer l'application sur le PC du bureau (doc 06) et les iPad/iPhone (doc 07).
2. Sur le PC : créer l'administrateur, configurer identité, bibliothèques, sauvegarde automatique.
3. Démarrer l'hôte, appairer chaque iPad (complet) et iPhone (caméra).
4. Sur chaque appareil : créer les utilisateurs locaux.
5. Tester une synchronisation et une restauration de sauvegarde (doc 10).

## 8. Dépannage

| Symptôme | Vérification |
|---|---|
| L'iPad ne trouve pas le PC | Même réseau Wi-Fi ; profil réseau Windows « Privé » ; règle de pare-feu « WHITE-TEK DiVisit » ; hôte démarré ; isolation des clients Wi-Fi désactivée sur la borne |
| « Appairage refusé » | Fenêtre expirée ou code erroné : rouvrir une fenêtre |
| « Appareil révoqué » | Ré-appairer l'appareil |
| Conflits nombreux | Synchroniser plus souvent ; éviter de modifier le même local sur deux appareils |
| PIN oublié | Un administrateur réinitialise le PIN de l'utilisateur ; si plus aucun administrateur : restaurer une sauvegarde |
| Données de l'application (Windows) | `%APPDATA%\WHITE-TEK Engineering & Consulting\WHITE-TEK DiVisit` |

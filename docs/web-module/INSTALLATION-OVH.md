# Module web DiVisit — installation sur l'hébergement OVH (whitetek.fr)

Le module ajoute DiVisit à l'adresse **https://whitetek.fr/divisit/** sans toucher au reste du site.
Il fonctionne sur un hébergement mutualisé OVH (PHP), sans serveur supplémentaire ni abonnement.

- Navigateur (Safari sur iPad / iPhone, Chrome, Edge) : même interface que l'application,
  connexion par **identifiant + mot de passe**.
- Application PC (Windows) et application iPad/iPhone : *Synchronisation › Compte en ligne › Se connecter*
  avec la même adresse et le même compte : les fiches de visite créées sur le web arrivent sur le PC, et inversement.
- Couleurs de l'interface modifiables par chaque utilisateur : *Paramètres › Apparence et langue*.

## 1. Prérequis

| Élément | Valeur |
|---|---|
| Hébergement | OVH mutualisé (Perso, Pro, Performance) ou tout hébergeur Apache + PHP |
| PHP | 8.1 ou plus récent (8.3 conseillé), extensions `sodium`, `openssl`, `pdo_sqlite` (ou `pdo_mysql`) — présentes par défaut chez OVH |
| HTTPS | certificat SSL actif sur whitetek.fr (gratuit chez OVH, Let's Encrypt) |
| Espace disque | ~50 Mo pour le module + vos photos et documents |

Vérifier la version de PHP : espace client OVH › *Hébergements* › votre hébergement › *Informations générales* ›
« Version PHP globale ». Si elle est inférieure à 8.1, voir la remarque au § 6 (ce réglage concerne tout le site :
le faire valider par la personne qui gère le site).

## 2. Déposer le module

1. Décompresser `DiVisit_module_web.zip` : on obtient un dossier `divisit/`.
2. Avec un client FTP/SFTP (FileZilla) ou le gestionnaire de fichiers OVH, envoyer le dossier `divisit/`
   **dans le dossier `www/`** de l'hébergement (à côté des fichiers du site). Résultat : `www/divisit/index.html`,
   `www/divisit/api/index.php`, `www/divisit/.htaccess`…
3. Vérifier que les fichiers cachés `.htaccess` ont bien été envoyés (dans FileZilla : *Serveur › Forcer l'affichage des fichiers cachés*).
   Il y en a 4 : `divisit/.htaccess`, `divisit/api/.htaccess`, `divisit/api/lib/.htaccess`, `divisit/data/.htaccess`.

## 3. Configurer

1. Dans `www/divisit/api/`, copier `config.sample.php` en **`config.php`**.
2. Ouvrir `config.php` et remplacer `CHANGEZ-MOI-avec-un-code-long-et-aleatoire` par un **code d'installation**
   long et aléatoire (au moins 12 caractères, par exemple 24 caractères générés par votre gestionnaire de mots de passe).
   Ce code ne sert qu'une fois, pour créer le premier administrateur.
3. Conseillé : placer les données **hors du dossier `www`**. Créer un dossier `divisit-data` à la racine de
   l'hébergement (au même niveau que `www`, pas dedans) puis, dans `config.php`, activer la ligne
   `'data_dir' => '/home/VOTRE_LOGIN_OVH/divisit-data',` (le chemin exact est affiché dans le gestionnaire de fichiers / FTP).
   Sinon, les données vont dans `www/divisit/data/`, qui est protégé par `.htaccess`.
4. Optionnel : base MySQL OVH au lieu de SQLite (utile au-delà de quelques utilisateurs simultanés) :
   créer la base dans l'espace client (*Bases de données*), puis remplir la ligne `'db' => ['driver' => 'mysql', …]`.

## 4. Premier démarrage

1. Ouvrir **https://whitetek.fr/divisit/** : l'écran « Créer le compte administrateur » s'affiche.
2. Saisir le code d'installation, votre identifiant, votre nom et un mot de passe (12 caractères minimum).
3. Se connecter. Dans *Paramètres › Comptes et appareils*, créer les comptes des autres personnes
   (rôles : administrateur, ingénieur, technicien, vérificateur, approbateur, lecteur).
4. Une fois le premier compte créé, le code d'installation n'est plus accepté. Vous pouvez le remplacer dans
   `config.php` par une autre valeur aléatoire.

## 5. Utilisation

- **iPad / iPhone** : ouvrir https://whitetek.fr/divisit/ dans Safari, se connecter. Pour une icône sur l'écran
  d'accueil : bouton *Partager › Sur l'écran d'accueil*. Les fiches sont enregistrées dans le navigateur et envoyées
  au serveur automatiquement (toutes les 45 s en ligne) ; la saisie continue sans réseau.
- **PC (application Windows)** : *Synchronisation › Compte en ligne › Se connecter* → adresse `https://whitetek.fr/divisit`,
  identifiant, mot de passe. Synchronisation automatique toutes les 2 minutes, ou bouton *Synchroniser*.
- **Appareil partagé** : *Paramètres › Mon compte › Se déconnecter et effacer les données de ce navigateur*.
- Mot de passe oublié : un administrateur le réinitialise dans *Comptes et appareils*.
- Appareil perdu : *Comptes et appareils › Appareils › Révoquer* (et changer le mot de passe du compte).

## 6. Sécurité (ce qui est en place)

- HTTPS obligatoire (redirection automatique, HSTS) ; l'API refuse les requêtes non chiffrées.
- Mots de passe jamais stockés en clair : hachage **Argon2id** (repli bcrypt si le PHP d'OVH n'a pas Argon2).
  Mot de passe envoyé chiffré même à l'intérieur de HTTPS (échange de clés X25519 + AES-256-GCM).
- Chaque échange avec le serveur est chiffré et authentifié (AES-256-GCM, clé propre à chaque appareil),
  horodaté et protégé contre le rejeu.
- Blocage progressif après 5 mots de passe erronés, limitation par adresse IP, message d'erreur identique
  que l'identifiant existe ou non.
- Sur la tablette / le téléphone, les clés de l'appareil sont chiffrées avec votre mot de passe (PBKDF2 310 000 itérations).
- Le dossier des données, la configuration et le code PHP ne sont jamais servis par le web (vérifié par les tests).
- En-têtes de sécurité stricts (CSP, X-Frame-Options, COOP/COEP) — limités au dossier `/divisit/`.
- Le code de l'application web est compilé et minifié ; aucun secret n'y figure. La sécurité repose sur le
  chiffrement et les mots de passe, pas sur le fait de cacher le code.

**Version de PHP** : si l'hébergement est en PHP < 8.1, la version se change dans l'espace client
(*Modifier la configuration*) ou dans le fichier `.ovhconfig` à la racine de `www/` (`app.engine.version=8.3`).
Cela s'applique à tout le site : vérifier d'abord que le site existant est compatible.

## 7. Sauvegardes

- OVH sauvegarde l'hébergement automatiquement (restauration possible depuis l'espace client).
- Sauvegarde manuelle conseillée chaque semaine : télécharger par FTP le dossier des données
  (`divisit-data/` ou `www/divisit/data/`) **et**, si MySQL est utilisé, un export de la base (espace client › *Bases de données* › *Sauvegardes*).
- L'application PC garde aussi une copie complète de toutes les fiches et peut produire ses propres sauvegardes chiffrées (.dvbak).

## 8. Mise à jour du module

Remplacer tous les fichiers de `www/divisit/` par ceux de la nouvelle archive **sauf** `api/config.php` et `data/`
(ou le dossier `divisit-data`). Recharger la page (les navigateurs reprennent la nouvelle version automatiquement).

## 9. Dépannage

| Symptôme | Cause probable / solution |
|---|---|
| Page blanche ou « 404 » sur /divisit/ | dossier mal placé (doit être `www/divisit/`) ou `.htaccess` manquant |
| « Erreur 500 » sur /divisit/api/v1/hello | PHP < 8.1 ou extension manquante (voir les journaux d'erreurs dans l'espace client OVH) |
| « Module non configuré » (503) | `api/config.php` absent : copier `config.sample.php` en `config.php` |
| « Code d'installation incorrect » | code saisi différent de celui de `config.php`, ou `config.php` contient encore `CHANGEZ-MOI…` |
| `https_required` | certificat SSL non activé, ou accès en `http://` |
| Le PC n'arrive pas à se connecter | adresse saisie : `https://whitetek.fr/divisit` (sans `/api`) ; vérifier l'heure du PC (écart max. 5 min) |
| Données visibles à l'adresse /divisit/data/ | `data/.htaccess` non envoyé : le renvoyer immédiatement |

Tests à faire après installation (2 minutes) : ouvrir https://whitetek.fr/divisit/api/v1/hello (doit afficher
`"app":"divisit"`), puis https://whitetek.fr/divisit/data/ et https://whitetek.fr/divisit/api/config.php (doivent être **refusés**, erreur 403).

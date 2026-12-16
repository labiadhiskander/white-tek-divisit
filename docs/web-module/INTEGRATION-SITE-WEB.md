# Intégration du module DiVisit dans le site whitetek.fr — consignes pour le projet « site web »

À l'attention de la personne (ou de l'assistant) qui maintient le site whitetek.fr.

## Ce qu'est le module

Un dossier autonome `divisit/` (application web compilée + petite API PHP) qui doit être servi à
**https://whitetek.fr/divisit/**. Il ne dépend d'aucun fichier du site et ne modifie rien en dehors de son dossier.

```
divisit/
  .htaccess            HTTPS, réécriture de l'API, en-têtes de sécurité (limités à /divisit/)
  index.html, main.dart.js, flutter*.js, canvaskit/, assets/, icons/, manifest.json
  sqlite3.wasm, drift_worker.js    base locale du navigateur
  api/index.php        API (seul fichier PHP accessible)
  api/lib/*.php        classes (accès interdit par .htaccess)
  api/config.sample.php  -> à copier en config.php sur le serveur (jamais versionné)
  data/                données (accès interdit par .htaccess)
```

## À faire

1. Copier le dossier `divisit/` **tel quel** à la racine publique du site (sur OVH : `www/divisit/`), y compris les
   fichiers `.htaccess`. Ne pas renommer le dossier : l'application est compilée pour le chemin `/divisit/`
   (pour un autre chemin, recompiler avec `BASE_HREF=/autre/ scripts/build_web_module.sh` dans le dépôt DiVisit).
2. Créer `divisit/api/config.php` à partir de `config.sample.php` (code d'installation choisi par le propriétaire du
   site, jamais commis dans un dépôt Git). Voir `INSTALLATION-OVH.md`.
3. Si le site est versionné dans Git : ajouter au `.gitignore` du site
   `divisit/api/config.php` et `divisit/data/` (les données ne doivent jamais partir dans un dépôt).
4. Optionnel : ajouter un lien « DiVisit » / « Espace visites » dans le menu ou le pied de page du site vers `/divisit/`.
   C'est la seule modification du site nécessaire, et elle est facultative.

## À ne pas faire

- Ne pas intégrer le module dans le gabarit du site (pas d'iframe, pas d'en-tête/pied de page injecté) :
  son `.htaccess` interdit l'affichage en iframe (`frame-ancestors 'none'`) et impose ses propres en-têtes.
- Ne pas modifier les fichiers compilés (`main.dart.js`, etc.).
- Ne pas supprimer ou alléger les `.htaccess` (ils protègent la configuration et les données).
- Ne pas mettre en cache `divisit/api/` (CDN, plugin de cache) : réponses chiffrées propres à chaque requête.
  Exclure `/divisit/` de tout cache ou CDN si le site en utilise un.

## Compatibilité avec le site existant

- **Site statique (HTML) ou généré** : rien à faire de plus.
- **WordPress / CMS avec réécriture vers index.php à la racine** : les règles standard
  (`RewriteCond %{REQUEST_FILENAME} !-f` / `!-d`) laissent passer un dossier réel ; le `.htaccess` de `divisit/`
  (avec `RewriteEngine On`) prend la main pour ce dossier. Vérifier simplement que `/divisit/api/v1/hello` répond en JSON.
- **Règles de sécurité globales** (en-têtes CSP du site dans le `.htaccess` racine) : celles de `divisit/.htaccess`
  utilisent `Header always set` et remplacent celles du site pour ce dossier. Si le site ajoute une CSP plus stricte
  avec `Header append`, l'exclure pour `/divisit/` (l'application a besoin de `'wasm-unsafe-eval'` et des workers `blob:`).
- **Site hébergé ailleurs qu'OVH mutualisé** (Vercel, Netlify, GitHub Pages…) : PHP n'y est pas disponible ;
  le module doit alors être placé sur un sous-domaine hébergé chez OVH (ex. `divisit.whitetek.fr`, dossier racine du
  sous-domaine = `divisit/`, et recompiler avec `BASE_HREF=/`). Prévenir le propriétaire avant tout changement DNS.

## Vérifications après déploiement

```bash
curl -s https://whitetek.fr/divisit/api/v1/hello          # {"app":"divisit",...}
curl -s -o /dev/null -w "%{http_code}\n" https://whitetek.fr/divisit/api/config.php   # 403
curl -s -o /dev/null -w "%{http_code}\n" https://whitetek.fr/divisit/data/            # 403
curl -sI http://whitetek.fr/divisit/ | grep -i location   # redirection vers https
```
Puis ouvrir https://whitetek.fr/divisit/ : écran de création du compte administrateur (première fois) ou de connexion.

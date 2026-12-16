<?php
// Configuration du module DiVisit. Copier ce fichier en « config.php » (même dossier) puis l'adapter.
// Ce fichier est exécuté par PHP : son contenu n'est jamais affiché aux visiteurs.
return [
    // Code d'installation : nécessaire UNE fois pour créer le premier compte administrateur
    // depuis https://whitetek.fr/divisit/. 12 caractères minimum, à garder secret.
    'setup_code' => 'CHANGEZ-MOI-avec-un-code-long-et-aleatoire',

    // Nom affiché du serveur.
    'host_name' => 'DiVisit — whitetek.fr',

    // Base de données. Par défaut : SQLite (fichier dans le dossier data/, aucune configuration).
    // Pour MySQL (base créée dans l'espace client OVH) :
    // 'db' => ['driver' => 'mysql', 'host' => 'xxxxx.mysql.db', 'port' => 3306, 'name' => 'xxxxx', 'user' => 'xxxxx', 'password' => '********'],
    'db' => ['driver' => 'sqlite'],

    // Dossier des données (base SQLite, photos, documents). Par défaut : ../data (protégé par .htaccess).
    // Idéalement, un dossier HORS du dossier www : ex. '/home/LOGIN_OVH/divisit-data'.
    // 'data_dir' => '/home/LOGIN_OVH/divisit-data',

    // Réservé aux tests sur un poste local : autoriser HTTP. Ne jamais activer en production.
    'allow_http' => false,

    // Adresse IP réelle derrière un proxy (CDN OVH) : true seulement si le site est derrière un proxy de confiance.
    'trust_proxy' => false,
];

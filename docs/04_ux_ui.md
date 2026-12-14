# WHITE-TEK DiVisit — Conception UX/UI

Version du document : 1.0 — application V1.0.0

## 1. Principes

1. **Le terrain d'abord** : sur iPad, un point de contrôle se renseigne en un geste (C / NC / ? / NA). Les formulaires complets restent accessibles mais ne sont jamais obligatoires pour avancer.
2. **Rien ne se perd** : chaque modification est enregistrée immédiatement dans la base locale (pas de bouton « Enregistrer » à oublier pour les résultats de contrôle) ; historique et corbeille permettent de revenir en arrière.
3. **Hors ligne sans le savoir** : l'interface ne dépend jamais du réseau ; l'état de synchronisation est visible mais non bloquant.
4. **L'humain décide** : seuils, suggestions de l'IA et calculs sont présentés comme des **propositions**. La conformité est toujours choisie par l'utilisateur.
5. **Pas de bouton factice** : une action indisponible (droits, plateforme) est masquée ou désactivée avec une explication.

## 2. Identité visuelle

| Élément | Valeur |
|---|---|
| Couleur principale | Bleu marine WHITE-TEK (barre d'application, en-têtes de rapport) ; modifiable dans Paramètres → Identité visuelle des rapports |
| Couleurs d'état | Conforme : vert · Non conforme : rouge · À vérifier : orange · Sans objet : gris |
| Criticité | Mineure, modérée, majeure, critique : du jaune au rouge foncé, toujours accompagné du libellé (jamais la couleur seule) |
| Typographie | Police système à l'écran ; Noto Sans embarquée dans les PDF (accents, °, ², Ω) |
| Thèmes | Clair, sombre, système ; taille de texte réglable (85 % à 140 %) |
| Langues | Français (défaut), anglais |

## 3. Navigation

Sept destinations principales :

1. **Tableau de bord** — indicateurs, visites à venir, dernières modifications, état de l'appareil, accès rapides.
2. **Clients & projets** — clients, projets, fiche projet (Fiche · Sites & locaux · Visites · Documents · Réserves).
3. **Visites** — liste filtrée par statut, création de visite.
4. **Réserves** — registre transversal des anomalies et réserves.
5. **Bibliothèque** — types de locaux, lots, checklists, modèles de visite, phrases types, normes, instruments.
6. **Synchronisation** — appareils appairés, serveur local, conflits (selon les droits).
7. **Paramètres** — apparence, identité, sécurité, synchronisation et photos, sauvegardes, IA, démonstration, journal, corbeille.

Disposition adaptative :

| Largeur | Disposition |
|---|---|
| ≥ 900 px (PC, iPad paysage) | Rail de navigation latéral ; espace visite en deux panneaux (liste des locaux à gauche, contrôles à droite) |
| 600–900 px (iPad portrait) | Rail compact ; panneaux empilés |
| < 600 px (iPhone) | Barre de navigation inférieure à 4 entrées + « Plus » ; écrans successifs ; actions de la barre d'application réduites à des icônes |

Chaque destination conserve sa propre pile de navigation : revenir à un onglet retrouve l'écran laissé.

## 4. Espace visite

Huit onglets : **Fiche**, **Locaux & contrôles**, **Observations**, **Mesures**, **Photos**, **Réserves**, **Documents**, **Rapports**.

« Locaux & contrôles » :
- Liste des locaux avec progression (contrôlés / total, nombre de non-conformités).
- Pour le local choisi : filtres par lot et par résultat ; points de contrôle triés par lot puis par ordre.
- Boutons rapides C / NC / ? / NA ; NC ouvre directement la fiche du point (observation, recommandation, criticité, photos, création de réserve).
- Menu du local : ajouter un lot, appliquer une checklist, ajouter un point, **définir comme cible de l'iPhone caméra**, retirer le local.

## 5. Parcours clés

| Parcours | Étapes |
|---|---|
| Préparer une visite (PC) | Projet → Visites → Nouvelle visite → depuis modèle → choisir les locaux et lots → synchroniser vers l'iPad |
| Visite terrain (iPad) | Visite → Démarrer → local → contrôles rapides → NC → photo + observation → réserve |
| Photos à l'iPhone | iPad : menu du local → cible caméra ; iPhone : Caméra compagnon → déclencher ; les photos arrivent dans le local / point ciblé |
| Rapport (PC) | Visite → Rapports → Nouveau → type, niveau, mise en page → aperçu → vérification → approbation → émission → PDF/DOCX/ZIP |

## 6. Accessibilité et conditions terrain

- Cibles tactiles d'au moins 48 px ; contraste conforme WCAG AA sur les couleurs d'état.
- États jamais signalés par la couleur seule (icône + texte).
- Saisie au clavier complète sur PC ; dictée système dans tous les champs texte.
- Les listes déroulantes occupent toute la largeur disponible pour rester lisibles sur iPhone.

## 7. Validation de l'interface

Les tests `app/test/ui_smoke_test.dart` parcourent toutes les destinations et l'espace visite à trois tailles (1600×1000, 820×1180, 390×844) et échouent en cas de débordement de mise en page. L'application a en outre été lancée et parcourue réellement (build Linux) : création de l'administrateur, déverrouillage, chargement de la démonstration, espace visite, saisie d'une non-conformité.

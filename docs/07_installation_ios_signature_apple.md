# Installation iPadOS / iOS et signature Apple

L'application iPad / iPhone est le même code Flutter (dossier `app/ios`). Un Mac est indispensable pour la compiler et la signer.

## 1. Prérequis
- Mac (Apple Silicon recommandé), macOS récent, **Xcode 26** ou supérieur, CocoaPods (`sudo gem install cocoapods` ou Homebrew) ;
- Flutter 3.50 stable ;
- **Compte Apple Developer Program** (99 $/an) au nom de WHITE-TEK, ou compte Enterprise si distribution interne hors App Store ;
- iPadOS / iOS **15.5 minimum** (cible configurée dans le projet).

## 2. Identifiants Apple (une fois)
1. developer.apple.com › Certificates, Identifiers & Profiles › Identifiers › « + » › App ID :
   Bundle ID explicite `com.whitetek.divisit`. Capacités : aucune obligatoire (Face ID et réseau local ne nécessitent pas de capability).
2. Ouvrir `app/ios/Runner.xcworkspace` dans Xcode › cible Runner › Signing & Capabilities :
   cocher « Automatically manage signing », choisir l'équipe (Team). Xcode crée certificats et profils.
3. Noter le **Team ID** (10 caractères, Membership).

## 3. Construire
```bash
cd divisit
./scripts/build_ios.sh <TEAM_ID>          # IPA pour App Store Connect / TestFlight
./scripts/build_ios.sh <TEAM_ID> adhoc    # IPA « ad hoc » (appareils enregistrés)
```
L'IPA est dans `app/build/ios/ipa/`.

## 4. Distribuer
| Mode | Usage | Étapes |
|---|---|---|
| **TestFlight** (recommandé) | équipe interne, jusqu'à 10 000 testeurs | Transporter (Mac App Store) › déposer l'IPA › App Store Connect › TestFlight › ajouter les testeurs internes |
| **App Store privée / Apple Business Manager** | déploiement entreprise via MDM | App Store Connect › Tarifs et disponibilité › distribution privée à l'organisation |
| **Ad hoc** | jusqu'à 100 appareils par type | enregistrer les UDID (Devices), régénérer le profil, installer via Apple Configurator ou Xcode |
| **Développement** | test immédiat | iPad branché › Xcode › Product › Run |

Lors du dépôt, App Store Connect pose la question de **conformité à l'export (chiffrement)** : l'application utilise du
chiffrement standard (AES-256-GCM, X25519) pour protéger les données de l'utilisateur et ses échanges. Répondre selon
la situation de WHITE-TEK (en général : algorithmes standard, exemption possible) ; l'application ne déclare pas
la clé `ITSAppUsesNonExemptEncryption`, la question sera donc posée à chaque dépôt.

## 5. Autorisations demandées à l'utilisateur
| Autorisation | Quand | Texte affiché |
|---|---|---|
| Appareil photo | première photo ou scan | photographier les installations, lire les QR codes |
| Photos | import de photos | importer des photographies existantes |
| Localisation | seulement si l'option GPS est activée | position GPS des photographies |
| Réseau local | première synchronisation | synchronisation avec le PC sur le Wi-Fi |
| Face ID | activation de la biométrie | déverrouillage sans PIN |

Si une autorisation a été refusée : Réglages iOS › DiVisit.

## 6. Synchronisation iPad / iPhone ↔ PC
Le PC et l'appareil doivent être sur le même réseau Wi-Fi (sans isolation des clients). Sur le PC : Synchronisation ›
Démarrer l'hôte › Appairer un appareil ; sur l'iPad : Synchronisation › Appairer › scanner le QR code.
Pour l'iPhone appareil photo : choisir « Appairer un iPhone appareil photo » sur le PC.

## 7. Limites
- La compilation iOS n'a pas pu être exécutée dans l'environnement de développement (Linux) : la procédure ci-dessus doit être
  validée sur Mac lors de la première construction. Les dépendances utilisées sont toutes compatibles iOS (versions récentes).
- L'application ne fonctionne pas en arrière-plan : la synchronisation a lieu application ouverte.

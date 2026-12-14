# Installation et build — Windows 11 x64

## A. Installer une version déjà construite
1. Exécuter `WHITE-TEK-DiVisit-1.0.0-setup-x64.exe` (produit par `scripts\build_windows.ps1`).
   - Installation par utilisateur ou pour tous les utilisateurs (choix proposé).
   - Option « Autoriser la synchronisation sur le réseau local » : crée une règle de pare-feu entrante TCP 47820 limitée
     au profil **Privé** et au programme DiVisit. Le réseau Wi-Fi du bureau doit être déclaré « Privé » dans Windows.
2. Au premier lancement : créer le compte administrateur (nom + PIN de 6 à 8 chiffres).
3. Alternative sans installeur : décompresser `WHITE-TEK-DiVisit-1.0.0-windows-x64-portable.zip` et lancer `divisit.exe`.

Données : `%APPDATA%\WHITE-TEK Engineering & Consulting\WHITE-TEK DiVisit\WHITE-TEK DiVisit\`
(base `divisit.db`, dossier `media`, sauvegardes `backups`). La désinstallation ne les supprime pas.
**Ne placez pas ce dossier dans OneDrive** : utilisez les sauvegardes `.dvbak` (voir `10_sauvegarde_restauration.md`).

## B. Construire l'application (poste de développement Windows)
Prérequis :
- Windows 11 x64, PowerShell 5.1+ ;
- Flutter 3.50 stable (`flutter doctor` sans erreur sur la ligne Windows) ;
- Visual Studio 2022 avec la charge « Développement Desktop en C++ » (MSVC v143, SDK Windows 10/11) ;
- Inno Setup 6 (facultatif, pour l'installeur) ;
- Git.

```powershell
git clone <dépôt> divisit
cd divisit
powershell -ExecutionPolicy Bypass -File scripts\build_windows.ps1
```
Le script : récupère les paquets, génère le code Drift, **exécute les tests**, construit en Release, produit la version
portable (ZIP) puis l'installeur si Inno Setup est présent (`dist\`).

## C. Signature de code (recommandée)
Sans signature, SmartScreen affiche un avertissement. Avec un certificat de signature de code (OV/EV) :
```powershell
signtool sign /fd SHA256 /tr http://timestamp.digicert.com /td SHA256 /a app\build\windows\x64\runner\Release\divisit.exe
signtool sign /fd SHA256 /tr http://timestamp.digicert.com /td SHA256 /a dist\WHITE-TEK-DiVisit-1.0.0-setup-x64.exe
```

## D. Vérifications après installation
- Ouvrir Paramètres › À propos : version 1.0.0.
- Synchronisation › Démarrer l'hôte : l'adresse IP locale et le port 47820 s'affichent.
- Windows Hello : Paramètres › Sécurité › Déverrouillage biométrique (si le PC dispose de Windows Hello).

## E. Limites connues sur Windows
- Lecture de QR code par caméra non disponible : utiliser une douchette USB (saisie clavier) dans le champ prévu.
- La dictée utilise la dictée Windows (Win + H).

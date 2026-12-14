#!/usr/bin/env bash
# Construction iPadOS / iOS (Mac avec Xcode 26+ requis).
# Usage : scripts/build_ios.sh <TEAM_ID>          → archive + IPA (App Store Connect / TestFlight)
#         scripts/build_ios.sh <TEAM_ID> adhoc    → IPA « ad hoc » pour appareils enregistrés
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TEAM="${1:?Indiquez votre Team ID Apple Developer (10 caractères)}"
METHOD="${2:-app-store-connect}"
[ "$METHOD" = "adhoc" ] && METHOD="release-testing"
cd "$ROOT/app"
flutter pub get
dart run build_runner build --delete-conflicting-outputs
(cd ios && pod install --repo-update)
sed -e "s/__TEAM_ID__/$TEAM/" -e "s/__METHOD__/$METHOD/" ios/ExportOptions.template.plist > ios/ExportOptions.plist
flutter build ipa --release --export-options-plist=ios/ExportOptions.plist
echo "IPA : $ROOT/app/build/ios/ipa/"

#!/usr/bin/env bash
# Préparation de l'environnement de développement (macOS / Linux).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
command -v flutter >/dev/null || { echo "Flutter introuvable : installez Flutter 3.50 (stable) — https://docs.flutter.dev/get-started/install"; exit 1; }
flutter --version
cd "$ROOT/app"
flutter pub get
dart run build_runner build --delete-conflicting-outputs
cd "$ROOT/server"
python3 -m venv .venv
. .venv/bin/activate
pip install -r requirements-dev.txt
echo "Environnement prêt."

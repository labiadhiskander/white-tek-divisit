#!/usr/bin/env bash
# Exécute l'ensemble des contrôles : analyse statique, tests Flutter, tests serveur,
# puis le test d'interopérabilité application ↔ serveur FastAPI.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LOG="$ROOT/docs/test-results"
mkdir -p "$LOG"

echo "== Analyse statique"
(cd "$ROOT/app" && flutter analyze --no-fatal-infos | tee "$LOG/analyze.txt")

echo "== Tests Flutter"
(cd "$ROOT/app" && flutter test --reporter expanded | tee "$LOG/flutter-test.txt")

echo "== Tests serveur"
(cd "$ROOT/server" && . .venv/bin/activate && python -m pytest -q | tee "$LOG/server-test.txt")

echo "== Interopérabilité application ↔ serveur"
DATA="$(mktemp -d)"
cd "$ROOT/server" && . .venv/bin/activate
python -m divisit_server --data "$DATA" serve --host 127.0.0.1 --port 47899 >/dev/null 2>&1 &
SRV=$!
trap 'kill $SRV 2>/dev/null || true; rm -rf "$DATA"' EXIT
sleep 3
CODE=$(python -m divisit_server --data "$DATA" pair --minutes 5 | sed -n 's/^Code d.appairage : \([0-9]*\).*/\1/p')
(cd "$ROOT/app" && DIVISIT_SERVER_URL=http://127.0.0.1:47899 DIVISIT_PAIR_CODE="$CODE" flutter test test/server_interop_test.dart | tee "$LOG/interop-test.txt")
kill $SRV 2>/dev/null || true

echo "== Module web PHP (protocole + interopérabilité tablette -> PHP -> PC)"
if command -v php >/dev/null; then "$ROOT/scripts/test_web_module.sh"; else echo "php absent : tests du module web NON exécutés"; fi
echo "Tous les contrôles ont été exécutés. Journaux : $LOG"

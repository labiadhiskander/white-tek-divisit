#!/usr/bin/env bash
# Teste le module PHP en local (serveur intégré de PHP) :
#  1. tests du protocole (comptes, blocage, synchro, fichiers, fichiers protégés) ;
#  2. interopérabilité : client DiVisit « tablette web » -> module PHP -> client « PC ».
# Prérequis : php >= 8.1 (pdo_sqlite, sodium ou openssl), Flutter, venv du serveur Python (pour pytest).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LOG="$ROOT/docs/test-results"
PORT="${PORT:-8091}"
SETUP="code-installation-de-test-1234"
mkdir -p "$LOG"
php -v | head -1

make_root() { # $1 = dossier racine du serveur de test
  mkdir -p "$1/divisit/data"
  cp -r "$ROOT/web-module/api" "$1/divisit/api"
  cp "$ROOT/web-module/data/.htaccess" "$1/divisit/data/"
  sed -e "s/'setup_code' => '[^']*'/'setup_code' => '$SETUP'/" \
    "$ROOT/web-module/api/config.sample.php" > "$1/divisit/api/config.php"
}
start() { php -S 127.0.0.1:$PORT -t "$1" "$ROOT/web-module/dev/router.php" >"$1/php.log" 2>&1 & echo $!; }

T1="$(mktemp -d)"; T2="$(mktemp -d)"; PIDS=()
trap 'kill ${PIDS[@]} 2>/dev/null || true; rm -rf "$T1" "$T2"' EXIT

echo "== Module PHP : tests du protocole"
make_root "$T1"; PIDS+=("$(start "$T1")"); sleep 1
(cd "$ROOT/server" && . .venv/bin/activate && DIVISIT_PHP_URL="http://127.0.0.1:$PORT/divisit" DIVISIT_SETUP_CODE="$SETUP" \
  python -m pytest -q "$ROOT/web-module/dev/test_php_module.py" -p no:cacheprovider | tee "$LOG/php-module-test.txt")
kill "${PIDS[@]}"; PIDS=(); sleep 1

echo "== Interopérabilité tablette (web) -> module PHP -> PC"
make_root "$T2"; PIDS+=("$(start "$T2")"); sleep 1
curl -sf -X POST "http://127.0.0.1:$PORT/divisit/api/v1/account/setup" -H 'content-type: application/json' \
  -d "{\"setup_code\":\"$SETUP\",\"username\":\"chef\",\"display_name\":\"Chef\",\"password\":\"Un-mot-de-passe-solide-1\"}" >/dev/null
(cd "$ROOT/app" && DIVISIT_ACCOUNT_URL="http://127.0.0.1:$PORT/divisit" DIVISIT_ACCOUNT_USER=chef DIVISIT_ACCOUNT_PASSWORD=Un-mot-de-passe-solide-1 \
  flutter test test/account_interop_test.dart | tee "$LOG/php-account-interop-test.txt")
if grep -qiE "fatal|warning|error" "$T2/php.log" "$T1/php.log"; then echo "Erreurs PHP :"; grep -iE "fatal|warning|error" "$T1/php.log" "$T2/php.log"; exit 1; fi
echo "Module PHP : tous les tests ont été exécutés."

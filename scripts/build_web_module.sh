#!/usr/bin/env bash
# Construit le module web DiVisit pour un hébergement mutualisé PHP (OVH) :
#   dist/web-module/divisit/      dossier à déposer dans www/ (=> https://whitetek.fr/divisit/)
#   dist/web-module/DiVisit_module_web.zip
# Le fichier api/config.php n'est JAMAIS inclus : il est créé sur le serveur à partir de config.sample.php.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BASE_HREF="${BASE_HREF:-/divisit/}"
OUT="$ROOT/dist/web-module"
MOD="$OUT/divisit"

echo "== Compilation de la version web (base $BASE_HREF)"
(cd "$ROOT/app" && flutter build web --release --base-href "$BASE_HREF" --no-web-resources-cdn)

echo "== Assemblage du module"
rm -rf "$OUT" && mkdir -p "$MOD"
cp -r "$ROOT/app/build/web/." "$MOD/"
rm -f "$MOD"/*.map "$MOD/canvaskit"/*.symbols 2>/dev/null || true
mkdir -p "$MOD/api" "$MOD/data"
cp -r "$ROOT/web-module/api/." "$MOD/api/"
rm -f "$MOD/api/config.php"
cp "$ROOT/web-module/data/.htaccess" "$MOD/data/.htaccess"
cp "$ROOT/web-module/.htaccess.module" "$MOD/.htaccess"
cp "$ROOT/docs/web-module/INSTALLATION-OVH.md" "$OUT/" 2>/dev/null || true
cp "$ROOT/docs/web-module/INTEGRATION-SITE-WEB.md" "$OUT/" 2>/dev/null || true

echo "== Archive"
(cd "$OUT" && rm -f DiVisit_module_web.zip && zip -qr DiVisit_module_web.zip divisit $(ls *.md 2>/dev/null))
(cd "$OUT" && sha256sum DiVisit_module_web.zip > DiVisit_module_web.zip.sha256)
echo "Module prêt : $OUT/DiVisit_module_web.zip"

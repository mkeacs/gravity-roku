#!/usr/bin/env sh
# Empacota e instala o app na Roku (modo desenvolvedor) - Linux/macOS.
# Uso:  ROKU_IP=192.168.0.50 ROKU_PASS=senha sh scripts/deploy.sh
set -e
: "${ROKU_IP:?defina ROKU_IP}"
: "${ROKU_PASS:?defina ROKU_PASS}"
ROKU_USER="${ROKU_USER:-rokudev}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ZIP="$ROOT/out/gravity-roku.zip"
sh "$ROOT/scripts/package.sh" "$ZIP"
curl -s --user "$ROKU_USER:$ROKU_PASS" --digest \
  -F "mysubmit=Install" -F "archive=@$ZIP" \
  "http://$ROKU_IP/plugin_install" | grep -o -E "Install Success|Identical to previous version|Failure[^<]*" || echo "Enviado. Verifique a TV."

#!/usr/bin/env sh
# Gera out/gravity-roku.zip pronto para o sideload (Linux/macOS).
# Uso:  sh scripts/package.sh
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:-$ROOT/out/gravity-roku.zip}"
mkdir -p "$(dirname "$OUT")"
rm -f "$OUT"
cd "$ROOT"
zip -r -9 -q "$OUT" manifest source components images -x "*.DS_Store" "*Thumbs.db"
echo "OK: $OUT ($(du -k "$OUT" | cut -f1) KB)"

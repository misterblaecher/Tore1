#!/usr/bin/env bash
# Build de la version web de l'app Flutter pour le site statique Render.
# Render n'a pas Flutter : on installe le SDK stable, puis on compile.
#
# Variables (optionnelles, à définir dans Render) :
#   TORE_API_BASE_URL  URL du backend (défaut : https://tore-api.onrender.com)
#   FLUTTER_CHANNEL    branche/tag du SDK Flutter (défaut : stable)
#
# Dossier publié : tore/app/build/web
set -euo pipefail

FLUTTER_DIR="${FLUTTER_DIR:-$HOME/flutter-sdk}"
FLUTTER_CHANNEL="${FLUTTER_CHANNEL:-stable}"
API_BASE="${TORE_API_BASE_URL:-https://tore-api.onrender.com}"

if [ ! -x "$FLUTTER_DIR/bin/flutter" ]; then
  echo "==> Installation de Flutter ($FLUTTER_CHANNEL)"
  git clone --depth 1 -b "$FLUTTER_CHANNEL" https://github.com/flutter/flutter.git "$FLUTTER_DIR"
fi
export PATH="$FLUTTER_DIR/bin:$PATH"

flutter config --no-analytics >/dev/null 2>&1 || true
flutter --version

cd "$(dirname "$0")/../tore/app"
flutter pub get
flutter build web --release \
  --dart-define=TORE_ENV=prod \
  --dart-define=TORE_API_BASE_URL="$API_BASE"

echo "==> Build web prêt : tore/app/build/web"

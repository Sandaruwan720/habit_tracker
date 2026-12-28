#!/usr/bin/env bash
set -euo pipefail

echo "Installing Flutter SDK..."

FLUTTER_DIR="$(mktemp -d)/flutter"

git clone --depth 1 \
  --branch "${FLUTTER_VERSION:-stable}" \
  https://github.com/flutter/flutter.git \
  "$FLUTTER_DIR"

export PATH="$FLUTTER_DIR/bin:$PATH"

flutter --version
flutter config --enable-web

echo "Installing dependencies..."

flutter pub get

echo "Building Flutter Web..."

flutter build web --release \
  --dart-define=SUPABASE_URL="$SUPABASE_URL" \
  --dart-define=SUPABASE_PUBLISHABLE_KEY="$SUPABASE_PUBLISHABLE_KEY"

echo "Build completed successfully!"

#!/usr/bin/env bash
set -euo pipefail

echo "Installing Flutter SDK..."

# Install from the official release archive rather than a git clone, because
# Netlify's agent preview builds do not allow `git clone`.
# FLUTTER_VERSION can be a channel ("stable", the default) or an exact version.
RELEASES_URL="https://storage.googleapis.com/flutter_infra_release/releases"
WORK_DIR="$(mktemp -d)"
FLUTTER_DIR="$WORK_DIR/flutter"
trap 'rm -rf "$WORK_DIR"' EXIT

curl -fsSL --retry 3 "$RELEASES_URL/releases_linux.json" -o "$WORK_DIR/releases.json"

RELEASE="$(node -e '
  const [file, wanted] = process.argv.slice(1);
  const data = JSON.parse(require("fs").readFileSync(file, "utf8"));
  const hash = data.current_release[wanted];
  const release = data.releases.find((r) =>
    r.dart_sdk_arch !== "arm64" &&
    (hash ? r.hash === hash && r.channel === wanted : r.version === wanted));
  if (!release) {
    console.error(`No Flutter release found for "${wanted}"`);
    process.exit(1);
  }
  console.log(release.archive, release.sha256);
' "$WORK_DIR/releases.json" "${FLUTTER_VERSION:-stable}")"
read -r ARCHIVE SHA256 <<< "$RELEASE"

echo "Downloading $ARCHIVE..."
curl -fsSL --retry 3 "$RELEASES_URL/$ARCHIVE" -o "$WORK_DIR/flutter.tar.xz"
echo "$SHA256  $WORK_DIR/flutter.tar.xz" | sha256sum --check --quiet
tar -xJf "$WORK_DIR/flutter.tar.xz" -C "$WORK_DIR"
rm "$WORK_DIR/flutter.tar.xz"

export PATH="$FLUTTER_DIR/bin:$PATH"

# Flutter reads its own version from this file, which ships in the archive. The
# first launch can discard it and fall back to git commands that agent preview
# builds block, leaving the version unknown and `pub get` unsolvable. Restore it
# after that launch. `flutter --version` also discards it, so don't call it here.
VERSION_FILE="$FLUTTER_DIR/bin/cache/flutter.version.json"
cp "$VERSION_FILE" "$WORK_DIR/flutter.version.json"
flutter config --enable-web
cp "$WORK_DIR/flutter.version.json" "$VERSION_FILE"
cat "$VERSION_FILE"
echo

echo "Installing dependencies..."

flutter pub get

echo "Building Flutter Web..."

flutter build web --release \
  --dart-define=SUPABASE_URL="$SUPABASE_URL" \
  --dart-define=SUPABASE_PUBLISHABLE_KEY="$SUPABASE_PUBLISHABLE_KEY"

echo "Build completed successfully!"

#!/usr/bin/env bash
set -euo pipefail

FLUTTER_DIR="${FLUTTER_CACHE_DIR:-$HOME/.flutter-sdk}"
export PATH="$FLUTTER_DIR/bin:$PATH"

if [ ! -x "$FLUTTER_DIR/bin/flutter" ]; then
  echo "Installing latest stable Flutter SDK..."
  FLUTTER_URL=$(curl -fsSL https://storage.googleapis.com/flutter_infra_release/releases/releases_linux.json | node -e '
    const fs = require("fs");
    const d = JSON.parse(fs.readFileSync(0, "utf8"));
    const rel = d.releases.find(r => r.hash === d.current_release.stable);
    if (!rel) process.exit(1);
    process.stdout.write(d.base_url + "/" + rel.archive);
  ')
  echo "Downloading $FLUTTER_URL"
  TMP_ARCHIVE="/tmp/flutter.tar.xz"
  curl -fsSL "$FLUTTER_URL" -o "$TMP_ARCHIVE"
  rm -rf "$FLUTTER_DIR"
  mkdir -p "$(dirname "$FLUTTER_DIR")"
  rm -rf /tmp/flutter
  tar --no-same-owner -xf "$TMP_ARCHIVE" -C /tmp
  mv /tmp/flutter "$FLUTTER_DIR"
  rm -f "$TMP_ARCHIVE"
fi

git config --global --add safe.directory "$FLUTTER_DIR" || true
flutter --version --suppress-analytics

cd yut_flutter
flutter config --enable-web --no-analytics
flutter pub get
flutter build web --release

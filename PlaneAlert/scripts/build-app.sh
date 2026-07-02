#!/bin/bash
# Assemble PlaneAlert.app : binaire release + Info.plist + signature ad hoc.
# La signature ad hoc suffit pour un usage local ; macOS peut redemander
# l'autorisation calendrier après un rebuild (l'identité du code change).
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release

APP="build/PlaneAlert.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp .build/release/PlaneAlert "$APP/Contents/MacOS/PlaneAlert"
cp Resources/Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"

echo "✅ App construite : $APP"
echo "   Lancer avec : open $APP"

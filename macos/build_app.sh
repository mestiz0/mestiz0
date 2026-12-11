#!/usr/bin/env bash
# Builds "Trading Journal.app" and a zip of it, ready to download onto a Mac.
#
#   bash macos/build_app.sh        ->  dist/Trading Journal.app  and  dist/Trading-Journal-mac.zip
#
# Runs on Mac or Linux. Needs Node.js (to build the screens once); the Mac that runs the app
# needs only Python 3.11 or newer. See macos/README.md.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$(pwd)"

VERSION="$(tr -d '[:space:]' < VERSION)"
DIST="$ROOT/dist"
APP="$DIST/Trading Journal.app"
RES="$APP/Contents/Resources/app"

echo "Building Trading Journal $VERSION for Mac"

echo "[1/3] Building the screens"
(
  cd frontend
  if [ ! -d node_modules ]; then
    # An older npm can reject a lock file written by a newer one; npm install reconciles it.
    npm ci --no-audit --no-fund --loglevel=error || npm install --no-audit --no-fund --loglevel=error
  fi
  # Empty API address: the screens call the backend that serves them, on the same port.
  REACT_APP_API_URL="" GENERATE_SOURCEMAP=false npm run build
)

echo "[2/3] Assembling the app"
rm -rf "$APP" "$DIST/Trading-Journal-mac.zip"
mkdir -p "$APP/Contents/MacOS" "$RES"
sed "s/__VERSION__/$VERSION/g" macos/Info.plist > "$APP/Contents/Info.plist"
cp macos/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp macos/launcher.sh "$APP/Contents/MacOS/TradingJournal"
chmod 755 "$APP/Contents/MacOS/TradingJournal"

# The backend without tests, caches, local databases or keys.
mkdir -p "$RES/backend"
tar -C backend \
  --exclude='./tests' --exclude='__pycache__' --exclude='*.pyc' --exclude='.env' \
  --exclude='*.db' --exclude='*.db-*' --exclude='uploads' --exclude='update_check.json' \
  --exclude='requirements-dev.txt' \
  -cf - . | tar -C "$RES/backend" -xf -
cp -R frontend/build "$RES/frontend"
cp VERSION LICENSE THIRD_PARTY_NOTICES.md .env.example "$RES/"

echo "[3/3] Zipping"
( cd "$DIST" && rm -f Trading-Journal-mac.zip && zip -qry Trading-Journal-mac.zip "Trading Journal.app" )

echo
echo "Done:"
echo "  $APP"
echo "  $DIST/Trading-Journal-mac.zip  ($(du -h "$DIST/Trading-Journal-mac.zip" | cut -f1))"

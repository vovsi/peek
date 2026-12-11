#!/bin/bash
# Builds build/Peek.app from source. With --install also copies it to Applications and launches it.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

APP_NAME="Peek"
BUNDLE_ID="io.github.vovsi.peek"
SIGN_NAME="Peek Local Signing"
BUILD_DIR="$ROOT/build"
APP="$BUILD_DIR/$APP_NAME.app"
VERSION="$(tr -d '[:space:]' < VERSION)"

COMMIT="$(git rev-parse HEAD 2>/dev/null || true)"
BRANCH="$(git rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
REMOTE="$(git remote get-url origin 2>/dev/null || true)"
BUILD_NUMBER="$(git rev-list --count HEAD 2>/dev/null || echo 1)"

echo "==> Compiling"
swift build -c release --product "$APP_NAME"
BIN="$(swift build -c release --show-bin-path)/$APP_NAME"

echo "==> Assembling $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/$APP_NAME"
cp -R Resources/*.lproj "$APP/Contents/Resources/"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>$APP_NAME</string>
    <key>CFBundleDisplayName</key><string>$APP_NAME</string>
    <key>CFBundleExecutable</key><string>$APP_NAME</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleLocalizations</key><array><string>en</string><string>ru</string></array>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
    <key>PeekGitCommit</key><string>$COMMIT</string>
    <key>PeekGitBranch</key><string>$BRANCH</string>
    <key>PeekGitRemote</key><string>$REMOTE</string>
</dict>
</plist>
PLIST

# A stable identity keeps the Accessibility permission across rebuilds and updates.
IDENTITY="${PEEK_SIGN_IDENTITY:-}"
if [ -z "$IDENTITY" ]; then
    IDENTITIES="$(security find-identity -v -p codesigning 2>/dev/null || true)"
    if grep -q "\"$SIGN_NAME\"" <<<"$IDENTITIES"; then
        IDENTITY="$SIGN_NAME"
    else
        IDENTITY="$(sed -nE 's/.*"((Apple Development|Developer ID Application)[^"]*)".*/\1/p' <<<"$IDENTITIES" | head -1)"
    fi
fi
if [ -z "$IDENTITY" ]; then
    IDENTITY="-"
    echo "warning: ad-hoc signing; Accessibility access must be re-granted after every rebuild." >&2
    echo "         Run scripts/setup-signing.sh once to avoid that." >&2
fi
echo "==> Signing with: $IDENTITY"
codesign --force --sign "$IDENTITY" --identifier "$BUNDLE_ID" "$APP"

echo "==> Built $APP ($VERSION, ${COMMIT:0:7})"

if [ "${1:-}" = "--install" ]; then
    DEST_DIR="/Applications"
    [ -w "$DEST_DIR" ] || DEST_DIR="$HOME/Applications"
    mkdir -p "$DEST_DIR"
    DEST="$DEST_DIR/$APP_NAME.app"
    pkill -x "$APP_NAME" 2>/dev/null && sleep 0.5 || true
    rm -rf "$DEST"
    ditto "$APP" "$DEST"
    echo "==> Installed $DEST"
    open "$DEST"
fi

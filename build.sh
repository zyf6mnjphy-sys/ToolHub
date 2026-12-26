#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/ToolHub.app"
INSTALL_PATH="/Applications/ToolHub.app"
CONTENTS="$APP_BUNDLE/Contents"

if [[ -z "${DEVELOPER_DIR:-}" && -d "/Applications/Xcode.app/Contents/Developer" ]]; then
    export DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer"
fi

mkdir -p "$CONTENTS/MacOS" "$CONTENTS/Resources"
cp "$ROOT_DIR/Resources/Info.plist" "$CONTENTS/Info.plist"
ICONSET="$BUILD_DIR/AppIcon.iconset"
swift "$ROOT_DIR/Resources/generate_icon.swift" "$ICONSET"
iconutil -c icns "$ICONSET" -o "$CONTENTS/Resources/AppIcon.icns"
rm -rf "$ICONSET"

echo "==> Building ToolHub..."
swiftc -swift-version 5 -O -target arm64-apple-macosx14.0 \
    -framework AppKit -framework SwiftUI \
    "$ROOT_DIR"/Sources/*.swift -o "$CONTENTS/MacOS/ToolHub"

bash "$ROOT_DIR/sign-mac-app.sh" "$APP_BUNDLE" "$INSTALL_PATH"

echo "==> Installing $INSTALL_PATH..."
stage="$(mktemp -d "/Applications/.ToolHub.XXXXXXXX")"
cleanup() {
    local result=$?
    if [[ "$result" != 0 && -d "$stage/Previous.app" ]]; then
        if [[ -e "$INSTALL_PATH" ]]; then
            mv "$INSTALL_PATH" "$stage/Failed.app" || return
        fi
        mv "$stage/Previous.app" "$INSTALL_PATH" || return
    fi
    rm -rf "$stage"
}
trap cleanup EXIT
ditto "$APP_BUNDLE" "$stage/ToolHub.app"
codesign --verify --deep --strict "$stage/ToolHub.app"
pkill -x ToolHub 2>/dev/null || true
sleep 0.3
if [[ -d "$INSTALL_PATH" ]]; then mv "$INSTALL_PATH" "$stage/Previous.app"; fi
mv "$stage/ToolHub.app" "$INSTALL_PATH"
codesign --verify --deep --strict "$INSTALL_PATH"
open -g "$INSTALL_PATH"

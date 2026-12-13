#!/bin/bash
set -euo pipefail

APP_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$APP_ROOT/.." && pwd)"
BUILD_DIR="$APP_ROOT/build"
APP_BUNDLE="$BUILD_DIR/HG2 Mac Builder.app"
CONTENTS="$APP_BUNDLE/Contents"
MACOS="$CONTENTS/MacOS"
RESOURCES="$CONTENTS/Resources"

rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS" "$RESOURCES"

echo "Compiling HG2MacBuilder (arm64)..."
swiftc -O -swift-version 5 -parse-as-library \
    -target arm64-apple-macosx13.0 \
    -framework Cocoa \
    -framework SwiftUI \
    -framework UniformTypeIdentifiers \
    "$APP_ROOT/Sources/HG2MacBuilderApp.swift" \
    -o "$MACOS/HG2MacBuilder"

cp "$APP_ROOT/Info.plist" "$CONTENTS/Info.plist"

if [ -d "$REPO_ROOT/patches" ]; then
    cp -R "$REPO_ROOT/patches" "$RESOURCES/patches"
fi
if [ -d "$REPO_ROOT/stubs" ]; then
    cp -R "$REPO_ROOT/stubs" "$RESOURCES/stubs"
fi

codesign -s - -f --deep "$APP_BUNDLE"
codesign --verify --deep --strict "$APP_BUNDLE"

echo "Built and signed: $APP_BUNDLE"

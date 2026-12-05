#!/bin/bash
# Builds build/DiskDoctor.app from Sources/ using swiftc (no Xcode project needed).
#
# Usage:
#   scripts/build.sh                 # native architecture, version from VERSION file
#   UNIVERSAL=1 scripts/build.sh     # arm64 + x86_64 universal binary (used for releases)
#   VERSION=1.2.0 scripts/build.sh   # override version number

set -euo pipefail

# In CI, report the failing command as an annotation (logs require sign-in, annotations don't)
if [ -n "${GITHUB_ACTIONS:-}" ]; then
    trap 'echo "::error title=build.sh::line $LINENO failed: $BASH_COMMAND"' ERR
fi

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="DiskDoctor"
BUILD_DIR="$ROOT/build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
MIN_MACOS="14.0"
VERSION="${VERSION:-$(cat "$ROOT/VERSION" 2>/dev/null || echo 0.0.0)}"
VERSION="${VERSION#v}"

# Prefer the full Xcode toolchain (Command Line Tools may lack SwiftUI macro plugins)
if [ -z "${DEVELOPER_DIR:-}" ] && [ -d "/Applications/Xcode.app" ] \
   && xcode-select -p 2>/dev/null | grep -q CommandLineTools; then
    export DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer"
fi

if ! xcrun --find swiftc >/dev/null 2>&1; then
    echo "✗ Swift compiler not found. Install Xcode or run: xcode-select --install" >&2
    exit 1
fi

SWIFTC="$(xcrun --find swiftc)"
SDK="$(xcrun --sdk macosx --show-sdk-path)"
PLUGIN_DIR="$(dirname "$(dirname "$SWIFTC")")/lib/swift/host/plugins"
PLUGIN_FLAGS=()
[ -d "$PLUGIN_DIR" ] && PLUGIN_FLAGS=(-plugin-path "$PLUGIN_DIR")

if [ "${UNIVERSAL:-0}" = "1" ]; then
    ARCHS=(arm64 x86_64)
else
    ARCHS=("$(uname -m)")
fi

rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR/obj" "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"

BINARIES=()
for ARCH in "${ARCHS[@]}"; do
    echo "▸ Compiling $APP_NAME $VERSION for ${ARCH}..."
    OUT="$BUILD_DIR/obj/$APP_NAME-$ARCH"
    LOG="$BUILD_DIR/swiftc-$ARCH.log"
    if ! "$SWIFTC" \
        -parse-as-library \
        -O \
        -target "$ARCH-apple-macosx$MIN_MACOS" \
        -sdk "$SDK" \
        ${PLUGIN_FLAGS[@]+"${PLUGIN_FLAGS[@]}"} \
        -framework SwiftUI -framework AppKit -framework ServiceManagement \
        "$ROOT"/Sources/*.swift \
        -o "$OUT" 2>&1 | tee "$LOG"; then
        echo "✗ Compilation failed for $ARCH (full output above)" >&2
        if [ -n "${GITHUB_ACTIONS:-}" ]; then
            # Surface compiler errors as annotations (visible without signing in)
            grep -E "error:" "$LOG" | head -10 | while IFS= read -r line; do
                echo "::error title=swiftc ($ARCH)::${line#"$ROOT"/}"
            done
        fi
        exit 1
    fi
    BINARIES+=("$OUT")
done

if [ "${#BINARIES[@]}" -gt 1 ]; then
    lipo -create "${BINARIES[@]}" -output "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
else
    cp "${BINARIES[0]}" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
fi
chmod +x "$APP_BUNDLE/Contents/MacOS/$APP_NAME"

cat > "$APP_BUNDLE/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>DiskDoctor</string>
    <key>CFBundleDisplayName</key>
    <string>Disk Doctor</string>
    <key>CFBundleIdentifier</key>
    <string>io.github.swaraadam.diskdoctor</string>
    <key>CFBundleVersion</key>
    <string>$VERSION</string>
    <key>CFBundleShortVersionString</key>
    <string>$VERSION</string>
    <key>CFBundleExecutable</key>
    <string>DiskDoctor</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>LSMinimumSystemVersion</key>
    <string>$MIN_MACOS</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSHumanReadableCopyright</key>
    <string>MIT License · github.com/swaraadam/DiskDoctor</string>
</dict>
</plist>
PLIST

# Ad-hoc signature (required to run on Apple Silicon). Not notarized.
codesign --force --deep --sign - "$APP_BUNDLE"
rm -rf "$BUILD_DIR/obj"

echo "✓ Built $APP_BUNDLE"

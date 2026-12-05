#!/bin/bash
# Builds Disk Doctor from source and installs it to /Applications (or ~/Applications).
#   bash install.sh

set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="DiskDoctor"

echo ""
echo "  Disk Doctor — build & install"
echo "  ─────────────────────────────"
echo ""

"$ROOT/scripts/build.sh"

if [ -w "/Applications" ]; then
    INSTALL_DIR="/Applications"
else
    INSTALL_DIR="$HOME/Applications"
fi
TARGET="$INSTALL_DIR/$APP_NAME.app"

echo "▸ Installing to ${TARGET}..."
pkill -x "$APP_NAME" 2>/dev/null || true
sleep 0.5
mkdir -p "$INSTALL_DIR"
rm -rf "$TARGET"
# Remove an older copy in ~/Applications so only one exists
if [ "$INSTALL_DIR" = "/Applications" ] && [ -d "$HOME/Applications/$APP_NAME.app" ]; then
    rm -rf "$HOME/Applications/$APP_NAME.app"
fi
cp -R "$ROOT/build/$APP_NAME.app" "$TARGET"

echo "✓ Installed"
echo ""
echo "  Disk Doctor lives in your menu bar (drive icon, top-right)."
echo "  ⚙︎ → Launch at login         start automatically"
echo "  ⚙︎ → Grant Full Disk Access  for complete numbers"
echo ""

open "$TARGET"

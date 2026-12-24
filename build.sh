#!/bin/bash
# Build a tiny native macOS menu bar app without Xcode.
#
#   ./build.sh                  build/build.app
#   ./build.sh --install        also install to /Applications
#   ./build.sh --install --run  install and launch
#   ARCH=x86_64 ./build.sh      cross-build for Intel
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="额度条"
EXECUTABLE="QuotaBar"
MIN_MACOS="26.0"
ARCH="${ARCH:-$(uname -m)}"
BUILD_DIR="build"
APP="$BUILD_DIR/$APP_NAME.app"
INSTALL=0
RUN=0

for arg in "$@"; do
    case "$arg" in
        --install) INSTALL=1 ;;
        --run) RUN=1 ;;
        *)
            echo "Unknown option: $arg" >&2
            echo "Usage: ./build.sh [--install] [--run]" >&2
            exit 2
            ;;
    esac
done

echo "==> Build ${ARCH} / macOS ${MIN_MACOS}+"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"

swiftc \
    -O \
    -whole-module-optimization \
    -swift-version 5 \
    -target "${ARCH}-apple-macosx${MIN_MACOS}" \
    -module-name "$EXECUTABLE" \
    Sources/*.swift \
    -o "$APP/Contents/MacOS/$EXECUTABLE"

strip -x "$APP/Contents/MacOS/$EXECUTABLE" 2>/dev/null || true
cp Info.plist "$APP/Contents/Info.plist"
mkdir -p "$APP/Contents/Resources"
cp Resources/*.svg Resources/AppIcon.icns "$APP/Contents/Resources/"
chmod 755 "$APP/Contents/MacOS/$EXECUTABLE"

echo "==> Ad-hoc sign"
codesign --force --sign - --timestamp=none "$APP" >/dev/null
codesign --verify --strict "$APP"

echo "==> Built $APP"
ls -lh "$APP/Contents/MacOS/$EXECUTABLE" | awk '{print "    binary: " $5 "  (" $9 ")"}'
du -sh "$APP" | awk '{print "    bundle: " $1}'

TARGET="$APP"
if [ "$INSTALL" = "1" ]; then
    INSTALLED="/Applications/$APP_NAME.app"
    echo "==> Install to $INSTALLED"
    rm -rf "$INSTALLED"
    ditto "$APP" "$INSTALLED"
    codesign --verify --strict "$INSTALLED"
    TARGET="$INSTALLED"
fi

if [ "$RUN" = "1" ]; then
    echo "==> Launch $TARGET"
    open "$TARGET"
fi

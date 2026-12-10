#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

INSTALL_TO_APPS=false
ARM64_ONLY=false

for arg in "$@"; do
    case "$arg" in
        --install)
            INSTALL_TO_APPS=true
            ;;
        --arm64-only)
            ARM64_ONLY=true
            ;;
        *)
            echo "Unknown option: $arg" >&2
            exit 1
            ;;
    esac
done

APP_BUNDLE="$ROOT_DIR/dist/NataClean.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

if [[ "$ARM64_ONLY" == "true" ]]; then
    echo "==> Building NataClean (release, arm64)..."
    swift build -c release --triple arm64-apple-macosx14.0
    ARM64_BIN_DIR="$(swift build -c release --triple arm64-apple-macosx14.0 --show-bin-path)"
    ARM64_BIN="$ARM64_BIN_DIR/NataClean"
    if [[ ! -x "$ARM64_BIN" ]]; then
        echo "Error: Binary not found at $ARM64_BIN" >&2
        exit 1
    fi
    cp "$ARM64_BIN" "$MACOS_DIR/NataClean"
else
    TMP_ARCH_DIR="$(mktemp -d)"
    trap 'rm -rf "$TMP_ARCH_DIR"' EXIT

    echo "==> Building NataClean (release, arm64)..."
    swift build -c release --triple arm64-apple-macosx14.0
    ARM64_BIN_DIR="$(swift build -c release --triple arm64-apple-macosx14.0 --show-bin-path)"
    ARM64_BIN="$ARM64_BIN_DIR/NataClean"
    if [[ ! -x "$ARM64_BIN" ]]; then
        echo "Error: arm64 binary not found at $ARM64_BIN" >&2
        exit 1
    fi
    cp "$ARM64_BIN" "$TMP_ARCH_DIR/NataClean-arm64"

    echo "==> Building NataClean (release, x86_64)..."
    swift build -c release --triple x86_64-apple-macosx14.0
    X64_BIN_DIR="$(swift build -c release --triple x86_64-apple-macosx14.0 --show-bin-path)"
    X64_BIN="$X64_BIN_DIR/NataClean"

    if [[ ! -x "$X64_BIN" ]]; then
        echo "Error: x86_64 binary not found at $X64_BIN" >&2
        exit 1
    fi
    cp "$X64_BIN" "$TMP_ARCH_DIR/NataClean-x86_64"

    echo "==> Creating Universal Binary (arm64 + x86_64)..."
    lipo -create "$TMP_ARCH_DIR/NataClean-arm64" "$TMP_ARCH_DIR/NataClean-x86_64" -output "$MACOS_DIR/NataClean"
fi

chmod +x "$MACOS_DIR/NataClean"
lipo -info "$MACOS_DIR/NataClean"

echo "==> Generating AppIcon.icns..."
swift "$ROOT_DIR/scripts/generate-icon.swift" "$RESOURCES_DIR/AppIcon.icns"

cat > "$CONTENTS_DIR/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>id</string>
    <key>CFBundleDisplayName</key>
    <string>NataClean</string>
    <key>CFBundleExecutable</key>
    <string>NataClean</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.nataclean.app</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>NataClean</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>3.3.0</string>
    <key>CFBundleVersion</key>
    <string>9</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.utilities</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
</dict>
</plist>
EOF

SIGN_IDENTITY="${NATACLEAN_SIGN_IDENTITY:--}"
if [[ "$SIGN_IDENTITY" == "-" ]]; then
    echo "==> Ad-hoc code signing..."
else
    echo "==> Code signing with identity: $SIGN_IDENTITY..."
fi
codesign --force --deep --sign "$SIGN_IDENTITY" "$APP_BUNDLE"

echo "==> Verifying Info.plist and signature..."
plutil -lint "$CONTENTS_DIR/Info.plist"
codesign --verify --deep --strict "$APP_BUNDLE"

echo "Build selesai: $APP_BUNDLE"

if [[ "$INSTALL_TO_APPS" == "true" ]]; then
    echo "==> Menutup instance NataClean yang sedang berjalan..."
    osascript -e 'tell application id "com.nataclean.app" to quit' 2>/dev/null || true
    sleep 0.5
    pkill -x NataClean 2>/dev/null || true
    sleep 0.3

    echo "==> Memasang ke /Applications/NataClean.app..."
    rm -rf "/Applications/NataClean.app"
    cp -R "$APP_BUNDLE" "/Applications/NataClean.app"
    echo "Terpasang di /Applications/NataClean.app"
fi

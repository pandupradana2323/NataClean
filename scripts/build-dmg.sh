#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

REBUILD=false
if [[ "${1:-}" == "--rebuild" ]]; then
    REBUILD=true
fi

APP_BUNDLE="$ROOT_DIR/dist/NataClean.app"
if [[ "$REBUILD" == "true" || ! -d "$APP_BUNDLE" ]]; then
    "$ROOT_DIR/scripts/build-app.sh"
fi

VERSION="$(plutil -extract CFBundleShortVersionString raw "$APP_BUNDLE/Contents/Info.plist" 2>/dev/null || echo "3.1.0")"
ARCHS="$(lipo -archs "$APP_BUNDLE/Contents/MacOS/NataClean" 2>/dev/null || echo "arm64")"
if [[ "$ARCHS" == *"arm64"* && "$ARCHS" == *"x86_64"* ]]; then
    ARCH_LABEL="universal"
else
    ARCH_LABEL="arm64"
fi

DMG_PATH="$ROOT_DIR/dist/NataClean-${VERSION}-${ARCH_LABEL}.dmg"

STAGE_DIR="$(mktemp -d)"
cleanup() {
    rm -rf "$STAGE_DIR"
}
trap cleanup EXIT

cp -R "$APP_BUNDLE" "$STAGE_DIR/NataClean.app"
ln -s /Applications "$STAGE_DIR/Applications"

cat > "$STAGE_DIR/Cara Pasang.txt" << 'EOF'
Cara Pasang NataClean di Mac / iMac (Apple Silicon & Intel, macOS 14+):

1. Tarik (drag & drop) NataClean.app ke folder Applications (jangan jalankan langsung dari DMG).
2. Jika muncul peringatan Gatekeeper saat pertama kali dibuka di Mac lain:
   - Buka System Settings -> Privacy & Security -> klik "Open Anyway", atau
   - Jalankan sekali di Terminal:
     xattr -cr /Applications/NataClean.app
3. Menutup jendela utama (tombol X) membuat NataClean tetap aktif di Menu Bar (ikon sparkles).
   Klik ikon NataClean di Dock, Applications, atau Menu Bar untuk membuka jendela utama kembali
   (atau ubah perilaku tombol X di menu Pengaturan).
4. (Opsional) Aktifkan Full Disk Access untuk membaca ~/.Trash & cache Safari,
   serta aktifkan "Jalankan saat Login" di menu Pengaturan / ikon roda gigi Menu Bar.
EOF

rm -f "$DMG_PATH"
echo "==> Creating DMG: $DMG_PATH"
hdiutil create \
    -volname "NataClean" \
    -srcfolder "$STAGE_DIR" \
    -ov \
    -format UDZO \
    "$DMG_PATH"

echo "==> Verifying DMG..."
hdiutil verify "$DMG_PATH"

echo "DMG siap dibagikan: $DMG_PATH"

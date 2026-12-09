#!/usr/bin/env bash
set -euo pipefail

if [[ "$(uname -s)" != "Darwin" ]]; then
    echo "Error: NataClean hanya tersedia untuk macOS." >&2
    exit 1
fi

REPO="pandupradana2323/NataClean"
API_URL="https://api.github.com/repos/${REPO}/releases/latest"

echo "==> Mengambil info rilis NataClean terbaru..."
RELEASE_JSON="$(curl -fsSL -H "Accept: application/vnd.github+json" "$API_URL")"

DMG_URL="$(printf '%s' "$RELEASE_JSON" | /usr/bin/python3 -c '
import json, sys
data = json.load(sys.stdin)
assets = data.get("assets", [])
dmg = next((a for a in assets if a.get("name", "").endswith(".dmg") and "universal" in a.get("name", "").lower()), None)
if not dmg:
    dmg = next((a for a in assets if a.get("name", "").endswith(".dmg")), None)
print(dmg["browser_download_url"] if dmg else "")
')"

VERSION="$(printf '%s' "$RELEASE_JSON" | /usr/bin/python3 -c '
import json, sys
print(json.load(sys.stdin).get("tag_name", "").lstrip("v"))
')"

if [[ -z "$DMG_URL" ]]; then
    echo "Error: Aset .dmg tidak ditemukan pada rilis GitHub terbaru." >&2
    exit 1
fi

TMP_DIR="$(mktemp -d)"
MOUNT_DIR="$TMP_DIR/mnt"
DMG_PATH="$TMP_DIR/NataClean.dmg"
MOUNTED=false

cleanup() {
    if [[ "$MOUNTED" == "true" ]]; then
        hdiutil detach "$MOUNT_DIR" -quiet 2>/dev/null || true
    fi
    rm -rf "$TMP_DIR"
}
trap cleanup EXIT

mkdir -p "$MOUNT_DIR"
echo "==> Mengunduh NataClean v${VERSION}..."
curl -fL --progress-bar "$DMG_URL" -o "$DMG_PATH"

echo "==> Membuka DMG..."
hdiutil attach "$DMG_PATH" -nobrowse -readonly -mountpoint "$MOUNT_DIR" >/dev/null
MOUNTED=true

if [[ ! -d "$MOUNT_DIR/NataClean.app" ]]; then
    echo "Error: NataClean.app tidak ditemukan di dalam DMG." >&2
    exit 1
fi

DEST_DIR="/Applications"
if [[ ! -w "$DEST_DIR" ]]; then
    DEST_DIR="$HOME/Applications"
    mkdir -p "$DEST_DIR"
fi
DEST_APP="$DEST_DIR/NataClean.app"

echo "==> Menutup instance NataClean yang sedang berjalan..."
osascript -e 'tell application id "com.nataclean.app" to quit' 2>/dev/null || true
sleep 0.5
pkill -x NataClean 2>/dev/null || true
sleep 0.3

echo "==> Memasang ke $DEST_APP..."
rm -rf "$DEST_APP"
ditto "$MOUNT_DIR/NataClean.app" "$DEST_APP"

echo "==> Membersihkan atribut quarantine..."
xattr -cr "$DEST_APP" 2>/dev/null || true

echo "Berhasil! NataClean v${VERSION} terpasang di $DEST_APP."
open "$DEST_APP"

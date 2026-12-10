#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
INSTALL_SH="$ROOT_DIR/scripts/install.sh"

TEST_ROOT="$(mktemp -d)"
trap 'rm -rf "$TEST_ROOT"' EXIT

make_mock_app() {
    local app_dir="$1"
    local marker_text="$2"
    mkdir -p "$app_dir/Contents/MacOS" "$app_dir/Contents/Resources"
    cat > "$app_dir/Contents/Info.plist" << 'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>NataClean</string>
    <key>CFBundleIdentifier</key>
    <string>com.nataclean.app</string>
    <key>CFBundleName</key>
    <string>NataClean</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>3.2.0</string>
    <key>CFBundleVersion</key>
    <string>8</string>
</dict>
</plist>
PLIST
    cat > "$app_dir/Contents/MacOS/NataClean" << 'BIN'
#!/usr/bin/env bash
exit 0
BIN
    chmod +x "$app_dir/Contents/MacOS/NataClean"
    printf '%s' "$marker_text" > "$app_dir/Contents/Resources/marker.txt"
    codesign --force --deep --sign - "$app_dir" >/dev/null 2>&1
}

SRC_STAGE="$TEST_ROOT/dmg_src"
mkdir -p "$SRC_STAGE"
make_mock_app "$SRC_STAGE/NataClean.app" "new-v3.2.0"

MOCK_DMG="$TEST_ROOT/NataClean-3.2.0-universal.dmg"
hdiutil create -volname "NataCleanTest" -srcfolder "$SRC_STAGE" -ov -format UDZO "$MOCK_DMG" >/dev/null

echo "==> Test 1: Success path detaches DMG and cleans tmp dir via trap EXIT"
DEST_1="$TEST_ROOT/apps_success"
META_1="$TEST_ROOT/meta_success.txt"
mkdir -p "$DEST_1"

NATACLEAN_INSTALL_LIB_ONLY=1 MOCK_DMG="$MOCK_DMG" DEST_DIR="$DEST_1" META_FILE="$META_1" INSTALL_SH="$INSTALL_SH" \
bash -euo pipefail -c '
source "$INSTALL_SH"
fetch_release_json() {
    printf "{\"tag_name\":\"v3.2.0\",\"assets\":[{\"name\":\"NataClean-3.2.0-universal.dmg\",\"browser_download_url\":\"https://example.invalid/NataClean-3.2.0-universal.dmg\"}]}"
}
download_dmg() {
    cp "$MOCK_DMG" "$2"
}
resolve_dest_dir() {
    printf "%s" "$DEST_DIR"
}
quit_running_nataclean() { :; }
open_installed_app() {
    printf "%s\n%s\n" "$CLEANUP_TMP_DIR" "$CLEANUP_MOUNT_DIR" > "$META_FILE"
}
main
'

TMP_1="$(sed -n '1p' "$META_1")"
MNT_1="$(sed -n '2p' "$META_1")"

if [[ ! -f "$DEST_1/NataClean.app/Contents/Resources/marker.txt" ]] || [[ "$(cat "$DEST_1/NataClean.app/Contents/Resources/marker.txt")" != "new-v3.2.0" ]]; then
    echo "FAIL Test 1: NataClean.app was not installed properly" >&2
    exit 1
fi
if [[ -d "$TMP_1" ]]; then
    echo "FAIL Test 1: Temp dir $TMP_1 still exists after exit" >&2
    exit 1
fi
if hdiutil info | grep -Fq "$MNT_1"; then
    echo "FAIL Test 1: DMG mount $MNT_1 is still attached after exit" >&2
    exit 1
fi
echo "PASS Test 1"

echo "==> Test 2: Failure after DMG mount detaches DMG, cleans tmp dir, and preserves existing app"
DEST_2="$TEST_ROOT/apps_fail"
META_2="$TEST_ROOT/meta_fail.txt"
mkdir -p "$DEST_2"
make_mock_app "$DEST_2/NataClean.app" "old-v3.1.2"

set +e
NATACLEAN_INSTALL_LIB_ONLY=1 MOCK_DMG="$MOCK_DMG" DEST_DIR="$DEST_2" META_FILE="$META_2" INSTALL_SH="$INSTALL_SH" \
bash -euo pipefail -c '
source "$INSTALL_SH"
fetch_release_json() {
    printf "{\"tag_name\":\"v3.2.0\",\"assets\":[{\"name\":\"NataClean-3.2.0-universal.dmg\",\"browser_download_url\":\"https://example.invalid/NataClean-3.2.0-universal.dmg\"}]}"
}
download_dmg() {
    cp "$MOCK_DMG" "$2"
}
resolve_dest_dir() {
    printf "%s" "$DEST_DIR"
}
quit_running_nataclean() { :; }
open_installed_app() { :; }
copy_app_bundle() {
    printf "%s\n%s\n" "$CLEANUP_TMP_DIR" "$CLEANUP_MOUNT_DIR" > "$META_FILE"
    return 1
}
main
'
EXIT_2=$?
set -e

if [[ "$EXIT_2" -eq 0 ]]; then
    echo "FAIL Test 2: Expected non-zero exit code on copy failure" >&2
    exit 1
fi

TMP_2="$(sed -n '1p' "$META_2")"
MNT_2="$(sed -n '2p' "$META_2")"

if [[ "$(cat "$DEST_2/NataClean.app/Contents/Resources/marker.txt")" != "old-v3.1.2" ]]; then
    echo "FAIL Test 2: Existing app was not preserved" >&2
    exit 1
fi
if [[ -d "$TMP_2" ]]; then
    echo "FAIL Test 2: Temp dir $TMP_2 still exists after failure" >&2
    exit 1
fi
if hdiutil info | grep -Fq "$MNT_2"; then
    echo "FAIL Test 2: DMG mount $MNT_2 is still attached after failure" >&2
    exit 1
fi
echo "PASS Test 2"
echo "All shell installer tests passed!"

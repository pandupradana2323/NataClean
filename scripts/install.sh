#!/usr/bin/env bash
set -euo pipefail

REPO="pandupradana2323/NataClean"
API_URL="https://api.github.com/repos/${REPO}/releases/latest"

# Global cleanup state so EXIT/INT/TERM traps can always read it under `set -u`
CLEANUP_TMP_DIR=""
CLEANUP_MOUNT_DIR=""
CLEANUP_MOUNTED="false"

copy_app_bundle() {
    ditto "$1" "$2"
}

swap_app_path() {
    mv "$1" "$2"
}

validate_app_bundle() {
    local app_path="$1"
    if [[ ! -d "$app_path" ]]; then
        echo "Error: Bundle tidak ditemukan di $app_path" >&2
        return 1
    fi

    local info_plist="$app_path/Contents/Info.plist"
    if [[ ! -f "$info_plist" ]]; then
        echo "Error: Info.plist tidak ditemukan di $app_path" >&2
        return 1
    fi
    plutil -lint "$info_plist" >/dev/null

    local executable="$app_path/Contents/MacOS/NataClean"
    if [[ ! -x "$executable" ]]; then
        echo "Error: Binary utama NataClean tidak dapat dieksekusi di $app_path" >&2
        return 1
    fi

    xattr -cr "$app_path" 2>/dev/null || true
    codesign --verify --deep --strict "$app_path" >/dev/null
}

quit_running_nataclean() {
    osascript -e 'tell application id "com.nataclean.app" to quit' 2>/dev/null || true
    sleep 0.5
    pkill -x NataClean 2>/dev/null || true
    sleep 0.3
}

fetch_release_json() {
    curl -fsSL -H "Accept: application/vnd.github+json" "$API_URL"
}

download_dmg() {
    local dmg_url="$1"
    local dmg_path="$2"
    curl -fL --progress-bar "$dmg_url" -o "$dmg_path"
}

attach_dmg() {
    local dmg_path="$1"
    local mount_dir="$2"
    hdiutil attach "$dmg_path" -nobrowse -readonly -mountpoint "$mount_dir" >/dev/null
}

detach_dmg() {
    local mount_dir="${1:-}"
    if [[ -n "$mount_dir" ]]; then
        hdiutil detach "$mount_dir" -quiet 2>/dev/null || hdiutil detach "$mount_dir" -force -quiet 2>/dev/null || true
    fi
}

cleanup_installer_temp() {
    if [[ "${CLEANUP_MOUNTED:-false}" == "true" && -n "${CLEANUP_MOUNT_DIR:-}" ]]; then
        detach_dmg "$CLEANUP_MOUNT_DIR"
        CLEANUP_MOUNTED="false"
    fi
    if [[ -n "${CLEANUP_TMP_DIR:-}" && -d "${CLEANUP_TMP_DIR:-}" ]]; then
        rm -rf "$CLEANUP_TMP_DIR"
        CLEANUP_TMP_DIR=""
    fi
}

resolve_dest_dir() {
    local dest_dir="/Applications"
    if [[ ! -w "$dest_dir" ]]; then
        dest_dir="$HOME/Applications"
        mkdir -p "$dest_dir"
    fi
    printf '%s' "$dest_dir"
}

open_installed_app() {
    open "$1"
}

install_app_atomically() {
    local source_app="$1"
    local dest_app="$2"
    local dest_dir
    dest_dir="$(dirname "$dest_app")"
    mkdir -p "$dest_dir"

    local suffix="$$.$(date +%s)"
    local staged_app="${dest_dir}/.NataClean.app.staging.${suffix}"
    local backup_app="${dest_dir}/.NataClean.app.backup.${suffix}"

    echo "==> Menyalin versi baru ke lokasi sementara pada volume tujuan..."
    if ! copy_app_bundle "$source_app" "$staged_app"; then
        rm -rf "$staged_app"
        echo "Error: Gagal menyalin versi baru. Instalasi lama dipertahankan." >&2
        return 1
    fi

    echo "==> Memvalidasi bundle aplikasi baru..."
    if ! validate_app_bundle "$staged_app"; then
        rm -rf "$staged_app"
        echo "Error: Validasi bundle versi baru gagal. Instalasi lama dipertahankan." >&2
        return 1
    fi

    echo "==> Menutup instance NataClean yang sedang berjalan..."
    quit_running_nataclean

    local has_backup=false
    if [[ -e "$dest_app" ]]; then
        if ! swap_app_path "$dest_app" "$backup_app"; then
            rm -rf "$staged_app"
            echo "Error: Gagal memindahkan instalasi lama ke cadangan." >&2
            return 1
        fi
        has_backup=true
    fi

    echo "==> Mengganti aplikasi aktif di $dest_app..."
    if ! swap_app_path "$staged_app" "$dest_app"; then
        if [[ "$has_backup" == "true" && ! -e "$dest_app" && -e "$backup_app" ]]; then
            mv "$backup_app" "$dest_app" 2>/dev/null || true
        fi
        rm -rf "$staged_app"
        echo "Error: Gagal mengganti aplikasi. Versi sebelumnya dipulihkan." >&2
        return 1
    fi

    if [[ "$has_backup" == "true" ]]; then
        rm -rf "$backup_app"
    fi
}

main() {
    if [[ "$(uname -s)" != "Darwin" ]]; then
        echo "Error: NataClean hanya tersedia untuk macOS." >&2
        exit 1
    fi

    echo "==> Mengambil info rilis NataClean terbaru..."
    local release_json
    release_json="$(fetch_release_json)"

    local dmg_url version
    dmg_url="$(printf '%s' "$release_json" | /usr/bin/python3 -c '
import json, sys
data = json.load(sys.stdin)
assets = data.get("assets", [])
dmg = next((a for a in assets if a.get("name", "").endswith(".dmg") and "universal" in a.get("name", "").lower()), None)
if not dmg:
    dmg = next((a for a in assets if a.get("name", "").endswith(".dmg")), None)
print(dmg["browser_download_url"] if dmg else "")
')"

    version="$(printf '%s' "$release_json" | /usr/bin/python3 -c '
import json, sys
print(json.load(sys.stdin).get("tag_name", "").lstrip("v"))
')"

    if [[ -z "$dmg_url" ]]; then
        echo "Error: Aset .dmg tidak ditemukan pada rilis GitHub terbaru." >&2
        exit 1
    fi

    CLEANUP_TMP_DIR="$(mktemp -d)"
    CLEANUP_MOUNT_DIR="$CLEANUP_TMP_DIR/mnt"
    local dmg_path="$CLEANUP_TMP_DIR/NataClean.dmg"
    CLEANUP_MOUNTED="false"
    trap cleanup_installer_temp EXIT INT TERM

    mkdir -p "$CLEANUP_MOUNT_DIR"
    echo "==> Mengunduh NataClean v${version}..."
    download_dmg "$dmg_url" "$dmg_path"

    echo "==> Membuka DMG..."
    attach_dmg "$dmg_path" "$CLEANUP_MOUNT_DIR"
    CLEANUP_MOUNTED="true"

    if [[ ! -d "$CLEANUP_MOUNT_DIR/NataClean.app" ]]; then
        echo "Error: NataClean.app tidak ditemukan di dalam DMG." >&2
        exit 1
    fi

    local dest_dir
    dest_dir="$(resolve_dest_dir)"
    local dest_app="$dest_dir/NataClean.app"

    install_app_atomically "$CLEANUP_MOUNT_DIR/NataClean.app" "$dest_app"

    echo "Berhasil! NataClean v${version} terpasang di $dest_app."
    open_installed_app "$dest_app"
}

if [[ "${NATACLEAN_INSTALL_LIB_ONLY:-0}" != "1" ]]; then
    main "$@"
fi

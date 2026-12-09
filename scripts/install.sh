#!/usr/bin/env bash
set -euo pipefail

REPO="pandupradana2323/NataClean"
API_URL="https://api.github.com/repos/${REPO}/releases/latest"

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
    release_json="$(curl -fsSL -H "Accept: application/vnd.github+json" "$API_URL")"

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

    local tmp_dir mount_dir dmg_path mounted
    tmp_dir="$(mktemp -d)"
    mount_dir="$tmp_dir/mnt"
    dmg_path="$tmp_dir/NataClean.dmg"
    mounted=false

    cleanup() {
        if [[ "$mounted" == "true" ]]; then
            hdiutil detach "$mount_dir" -quiet 2>/dev/null || true
        fi
        rm -rf "$tmp_dir"
    }
    trap cleanup EXIT

    mkdir -p "$mount_dir"
    echo "==> Mengunduh NataClean v${version}..."
    curl -fL --progress-bar "$dmg_url" -o "$dmg_path"

    echo "==> Membuka DMG..."
    hdiutil attach "$dmg_path" -nobrowse -readonly -mountpoint "$mount_dir" >/dev/null
    mounted=true

    if [[ ! -d "$mount_dir/NataClean.app" ]]; then
        echo "Error: NataClean.app tidak ditemukan di dalam DMG." >&2
        exit 1
    fi

    local dest_dir="/Applications"
    if [[ ! -w "$dest_dir" ]]; then
        dest_dir="$HOME/Applications"
        mkdir -p "$dest_dir"
    fi
    local dest_app="$dest_dir/NataClean.app"

    install_app_atomically "$mount_dir/NataClean.app" "$dest_app"

    echo "Berhasil! NataClean v${version} terpasang di $dest_app."
    open "$dest_app"
}

if [[ "${NATACLEAN_INSTALL_LIB_ONLY:-0}" != "1" ]]; then
    main "$@"
fi

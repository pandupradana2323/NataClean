# NataClean

Aplikasi native macOS (SwiftUI, Universal Binary Apple Silicon & Intel) untuk membersihkan sampah harian, melakukan **Deep Clean**, **Instan Boost Performa**, **Uninstall Aplikasi** secara tuntas, serta memantau kesehatan Mac secara *real-time* dari **Menu Bar** — ringan, gratis, dan aman.

## Download Gratis (macOS 14+)

1. Unduh installer **`NataClean-3.1.0-universal.dmg`** dari halaman [GitHub Releases](https://github.com/pandupradana2323/NataClean/releases/latest) (mendukung Apple Silicon & Intel).
2. Buka file `.dmg`, lalu tarik **`NataClean.app`** ke folder **`Applications`**.
3. Karena aplikasi belum di-notarize dengan sertifikat Apple Developer berbayar, saat pertama kali dibuka pilih **Open Anyway** di **System Settings → Privacy & Security**, atau jalankan sekali di Terminal:
   ```bash
   xattr -cr /Applications/NataClean.app
   ```

## Fitur Utama

### 1. Widget Monitoring & Instan Boost di Menu Bar
- **Instan Boost Performa**: Tombol 1-klik untuk menyegarkan RAM (`purge`), DNS cache (`dscacheutil` & `mDNSResponder`), QuickLook cache (`qlmanage -r cache`), serta opsi menipiskan Time Machine snapshots dan menyegarkan Finder.
- **Top Aplikasi & Proses**: Pantau aplikasi paling boros CPU / RAM secara *real-time* lengkap dengan tombol Tutup / Force Quit aman.
- **Mac Health** (`Baik`, `Perlu Perhatian`, `Kritis`) beserta model Mac, **Macintosh HD**, **Memory**, **Battery**, **CPU**, **Wi-Fi** (`↑ / ↓` + **Tes Kecepatan**), dan **Perangkat Terhubung**.
- **Pengingat Kesehatan Mac**: Peringatan otomatis (termasuk notifikasi macOS opsional) jika sisa storage < 15 GB, tekanan RAM tinggi, Trash menumpuk, atau > 7 hari belum scan.
- **Kosongkan Trash 1-Klik** & **Pengaturan** (`Cmd+,`) termasuk pilihan perilaku tombol tutup (`X`) dan **Jalankan saat Login** (`SMAppService`).

### 2. Uninstall Aplikasi & Item Startup
- Memindai aplikasi pihak ketiga di `/Applications` dan `~/Applications` beserta seluruh file terkait di `~/Library` (`Application Support`, `Caches`, `Preferences`, `Containers`, `Saved Application State`, `HTTPStorages`, `Logs`, `WebKit`, dan `LaunchAgents`).
- Mendukung **Uninstall Aplikasi** maupun **Reset Aplikasi** (membersihkan cache/pengaturan saja tanpa menghapus `.app`).
- **Item Startup (LaunchAgents)**: Kelola layanan background pihak ketiga di `~/Library/LaunchAgents` dan `/Library/LaunchAgents` (Aktif / Nonaktifkan).

### 3. Space Lens & Pencari File Duplikat
- **Space Lens**: Peta visual ukuran folder dan file terbesar di direktori pengguna (`~`) lengkap dengan navigasi breadcrumb dan opsi *Reveal in Finder* / pindah ke Trash secara aman.
- **File Duplikat**: Memindai file kembar di `Downloads`, `Desktop`, `Documents`, dan `Movies` menggunakan ukuran + hash `SHA-256` penuh, dengan perlindungan minimal 1 salinan asli selalu dipertahankan.

### 4. Sampah Harian & Deep Clean
- **Sampah Harian**: Cache Aplikasi, Log Pengguna & CrashReporter, Tempat Sampah (`~/.Trash`), serta Installer lama di Downloads (`.dmg`, `.pkg`, `.mpkg`, `.iso`, `.ipsw`, `.xip`).
- **Deep Clean**: Cache Browser (Chrome, Safari, Arc, Brave, Edge, Firefox — cookie/login/bookmark aman), Cache Chat & Media (WhatsApp, Telegram, Discord, Slack, Spotify, VS Code, Cursor, Mail Downloads), Sampah Developer (`DerivedData`, `DeviceSupport`, Simulator, Homebrew, `npm`/`pnpm`/`Yarn`/`Bun`, `pip`/`uv`, CocoaPods, SwiftPM, Gradle, Go), Sisa Aplikasi, File Besar, dan Sistem & Time Machine Local Snapshots.

## Cara Build & Pasang

```bash
# Build NataClean.app (Universal Binary arm64 + x86_64) ke folder dist/
./scripts/build-app.sh

# Jalankan langsung
open dist/NataClean.app

# Atau pasang ke /Applications (disarankan agar fitur "Jalankan saat Login" bekerja optimal)
./scripts/build-app.sh --install

# Buat installer .dmg (Universal) untuk dibagikan ke Mac/iMac lain
./scripts/build-dmg.sh --rebuild
```

## Berbagi ke Mac / iMac Lain (`.dmg`)

1. Jalankan `./scripts/build-dmg.sh --rebuild` untuk menghasilkan `dist/NataClean-3.1.0-universal.dmg`.
2. Kirim file `.dmg` ke Mac/iMac tujuan (Apple Silicon atau Intel, macOS 14+), lalu tarik `NataClean.app` ke folder `Applications`.
3. Karena aplikasi belum di-notarize dengan sertifikat Apple Developer berbayar, saat pertama dibuka di Mac baru pilih **Open Anyway** di **System Settings → Privacy & Security**, atau jalankan sekali di Terminal:
   ```bash
   xattr -cr /Applications/NataClean.app
   ```

## Izin Full Disk Access (Opsional)

Untuk membaca **Tempat Sampah (`~/.Trash`)** dan **cache Safari**, buka **System Settings → Privacy & Security → Full Disk Access** (atau klik tombol **Buka Pengaturan** di dalam aplikasi), lalu tambahkan dan aktifkan `NataClean.app`.

## Menjalankan Unit Test

```bash
./scripts/run-tests.sh
```

## Lisensi

Dirilis di bawah [MIT License](LICENSE) — gratis untuk digunakan dan dibagikan.

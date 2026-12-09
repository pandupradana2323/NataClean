<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://github.com/pandupradana2323/NataClean/raw/main/assets/nataclean-banner-dark.png">
    <source media="(prefers-color-scheme: light)" srcset="https://github.com/pandupradana2323/NataClean/raw/main/assets/nataclean-banner-light.png">
    <img src="https://github.com/pandupradana2323/NataClean/raw/main/assets/nataclean-banner-light.png" alt="NataClean" width="100%" />
  </picture>
</p>

<div align="center">

# Native macOS Cleaner & Performance Monitor

<code>npx nataclean</code> · <code>v3.2.0</code>

[npm](https://www.npmjs.com/package/nataclean) · [Download](https://github.com/pandupradana2323/NataClean/releases/latest) · [v3.2.0](#yang-baru-di-v320) · [Fitur](#fitur) · [Install](#install) · [Update](#update) · [Build](#build-dari-source) · [Keamanan](#keamanan) · [FAQ](#faq)

[![npm](https://img.shields.io/npm/v/nataclean?style=flat-square&color=cb3837&label=npm)](https://www.npmjs.com/package/nataclean)
[![Release](https://img.shields.io/github/v/release/pandupradana2323/NataClean?style=flat-square&color=0ea5a4&label=release)](https://github.com/pandupradana2323/NataClean/releases/latest)
[![macOS](https://img.shields.io/badge/macOS-14%2B%20Universal-0891b2?style=flat-square&logo=apple&logoColor=white)](https://github.com/pandupradana2323/NataClean/releases/latest)
[![Swift](https://img.shields.io/badge/Swift-6%20%C2%B7%20SwiftUI-F05138?style=flat-square&logo=swift&logoColor=white)](Package.swift)
[![License](https://img.shields.io/badge/license-MIT-f4c430?style=flat-square)](LICENSE)
[![Downloads](https://img.shields.io/github/downloads/pandupradana2323/NataClean/total?style=flat-square&color=3b82f6)](https://github.com/pandupradana2323/NataClean/releases)

</div>

---

**NataClean** adalah aplikasi utilitas native macOS yang dibangun dengan Swift 6 dan SwiftUI untuk membersihkan sampah sistem, membebaskan RAM dan cache jaringan dalam satu klik, memantau kesehatan Mac dari Menu Bar, serta menghapus aplikasi pihak ketiga hingga ke sisa berkasnya di `~/Library`. Ringan, gratis, tanpa Electron, dan berjalan 100% lokal tanpa telemetri.

## Yang Baru di v3.2.0

- **Space Lens — Peta Visual Treemap Interaktif**: Visualisasi kotak proporsional untuk langsung melihat pemakan storage terbesar. Klik kotak atau folder untuk *drill-down*, klik kanan untuk **Tampilkan di Finder** atau **Pindahkan ke Trash**, gunakan tombol lompat cepat (`Home`, `Downloads`, `Documents`, `Library`), atau pilih lokasi khusus lewat **Pilih Folder...**.
- **File Duplikat — Folder Pilihan & Ambang `> 100 KB`**: Kini mendukung pemindaian folder kerja tertentu via **Folder...**, filter ukuran minimum baru **`> 100 KB`** (hingga `> 50 MB`), serta pilihan pintar **Simpan Terlama** dan **Simpan Terbaru**.
- **Smart Trash Watcher (ala AppCleaner)**: Memantau `~/.Trash` di latar belakang saat kamu membuang aplikasi `.app` lewat Finder, lalu mengirim notifikasi macOS, banner di jendela utama, serta kartu rekomendasi di Menu Bar lengkap dengan dialog **Tinjau & Bersihkan** untuk file sisanya di `~/Library`.

## Fitur

Setiap modul dirancang agar cepat dijalankan dan tetap menjaga file penting tetap aman.

| Modul | Fungsi Utama | Kapan Dipakai |
|:--|:--|:--|
| Menu Bar Monitor | Pantau kesehatan Mac, Macintosh HD, tekanan RAM, baterai, suhu/beban CPU, kecepatan Wi-Fi, dan baterai Bluetooth | Pemantauan harian di latar belakang |
| Instan Boost Performa | Segarkan RAM (`purge`), DNS cache, dan QuickLook cache dalam satu kali otorisasi, plus opsi snapshot lokal & Finder | Saat Mac terasa lambat atau RAM penuh |
| Top Aplikasi & Proses | Daftar proses teratas berdasarkan penggunaan CPU dan RAM dengan tombol Tutup / Force Quit yang aman | Mencari aplikasi yang membebani Mac |
| Sampah Harian & Deep Clean | Pindai dan bersihkan 10 kategori cache, log, installer lama, sampah developer, hingga Time Machine snapshots | Pembersihan rutin dan deep clean |
| Uninstall & Reset Aplikasi | Hapus `.app` beserta seluruh sisa di `~/Library`, atau reset pengaturan/cache saja tanpa menghapus aplikasi | Menghapus atau mereset aplikasi bersih |
| Smart Trash Watcher | Pantau `~/.Trash` secara otomatis saat aplikasi `.app` dibuang lewat Finder dan tawarkan pembersihan file sisanya | Pembersihan sisa otomatis ala AppCleaner |
| Space Lens | Peta visual *Treemap* interaktif & daftar ukuran folder/file terbesar dengan *drill-down* dan pindah ke Trash | Menemukan pemakan storage tersembunyi |
| File Duplikat | Deteksi file kembar (`> 100 KB` hingga `> 50 MB`) di folder pengguna atau folder pilihan via `SHA-256`; minimal 1 salinan selalu aman | Membersihkan file ganda di folder kerja |
| Item Startup | Kelola `LaunchAgents` pihak ketiga di `~/Library` dan `/Library` dengan toggle aktif/nonaktif | Mengurangi aplikasi yang jalan saat login |

<details>
<summary>Lihat daftar lengkap 10 kategori pembersihan</summary>

#### Sampah Harian
- **Cache Aplikasi** (`~/Library/Caches`, otomatis melewati cache penting sistem & iCloud)
- **Log Pengguna** (`~/Library/Logs` dan `CrashReporter`)
- **Tempat Sampah** (`~/.Trash`)
- **Installer Downloads** (`.dmg`, `.pkg`, `.mpkg`, `.iso`, `.ipsw`, `.xip` di `~/Downloads` dengan filter umur)

#### Deep Clean
- **Cache Browser** (Chrome, Safari, Arc, Brave, Edge, Firefox — cookie, login, bookmark, dan history dilindungi)
- **Cache Chat & Media** (WhatsApp, Telegram, Discord, Slack, Spotify, VS Code, Cursor, Apple Mail Downloads)
- **Sampah Developer** (`DerivedData`, `iOS DeviceSupport`, Simulator, Homebrew, `npm`/`pnpm`/`Yarn`/`Bun`, `pip`/`uv`, CocoaPods, SwiftPM, Gradle, Go)
- **Sisa Aplikasi** (Review manual folder yatim di `~/Library`)
- **File Besar** (Review manual file besar di `Downloads`, `Desktop`, `Documents`, `Movies`)
- **Sistem & Snapshot** (`/Library/Caches`, `/Library/Logs`, dan Time Machine Local Snapshots dengan otorisasi Admin)

</details>

## Install

### Via npx (Disarankan)

Jika Mac sudah terpasang Node.js 18+, satu perintah ini otomatis mengunduh rilis terbaru, memasang ke `/Applications`, membersihkan atribut Gatekeeper quarantine, dan langsung membuka aplikasi:

```bash
# Install atau update ke versi terbaru
npx nataclean

# Cek versi terpasang vs rilis terbaru
npx nataclean --check

# Hapus NataClean.app
npx nataclean --uninstall
```

### Via Terminal (Tanpa Node.js)

```bash
curl -fsSL https://raw.githubusercontent.com/pandupradana2323/NataClean/main/scripts/install.sh | bash
```

### Download Installer DMG

Unduh `NataClean-3.2.0-universal.dmg` (mendukung Apple Silicon & Intel, macOS 14+) dari halaman [GitHub Releases](https://github.com/pandupradana2323/NataClean/releases/latest):

1. Buka file `.dmg`, lalu tarik `NataClean.app` ke folder **Applications** (jangan dijalankan langsung dari dalam `.dmg`).
2. Karena aplikasi belum di-notarize dengan sertifikat Apple Developer berbayar, pada pembukaan pertama pilih **Open Anyway** di **System Settings → Privacy & Security**, atau jalankan sekali di Terminal:

```bash
xattr -cr /Applications/NataClean.app
```

### Build dari Source

Membutuhkan macOS 14+ dan Xcode Command Line Tools (Swift 6).

```bash
git clone https://github.com/pandupradana2323/NataClean.git
cd NataClean

# Build Universal Binary & langsung pasang ke /Applications
./scripts/build-app.sh --install

# (Opsional) Sign dengan sertifikat lokal di Keychain agar izin Full Disk Access tidak reset saat update
NATACLEAN_SIGN_IDENTITY="NataClean Dev" ./scripts/build-app.sh --install

# Atau buat installer .dmg di folder dist/
./scripts/build-dmg.sh --rebuild

# Jalankan unit test
./scripts/run-tests.sh
```

## Update

Untuk mengecek apakah ada versi baru dan langsung memperbarui NataClean di `/Applications` dari Terminal:

```bash
# Cek versi terpasang vs rilis terbaru
npx nataclean --check

# Perbarui otomatis ke versi terbaru
npx nataclean
```

## Keamanan

NataClean memakai lapis validasi `PathSafetyGuard` sebelum operasi hapus dijalankan:

- **Default Move to Trash** — file dipindahkan ke Trash terlebih dahulu (kecuali item `~/.Trash`, sistem, atau saat mode Permanen dipilih secara sadar).
- **Data sensitif browser dilindungi** — cookie, login data, bookmark, history, dan ekstensi tidak pernah disentuh.
- **Anti-symlink & batas root** — symlink dan direktori induk sistem/pengguna selalu ditolak oleh validator.
- **Proteksi salinan asli File Duplikat** — penghapusan seluruh salinan dalam satu grup ditolak otomatis agar minimal 1 file tetap tersisa, serta ukuran dan hash `SHA-256` diverifikasi ulang tepat sebelum penghapusan.
- **Smart Trash Watcher aman** — mengabaikan aplikasi sistem Apple (`com.apple.*`) maupun `NataClean.app`, dan tidak pernah menghapus file sisa secara diam-diam tanpa tinjauan dan konfirmasi pengguna.
- **100% Lokal** — tidak ada akun, analitik, atau pengiriman data ke server luar.

## Shortcut Keyboard

| Shortcut | Aksi |
|:--|:--|
| `Cmd + R` | Jalankan Deep Scan |
| `Cmd + Shift + R` | Jalankan Scan Cepat (Harian) |
| `Cmd + Shift + B` | Jalankan Instan Boost Performa |
| `Cmd + 1` / `2` / `3` | Pindah ke Ringkasan / Performa & Boost / Uninstall Aplikasi |
| `Cmd + ,` | Buka Pengaturan |

## FAQ

**Kenapa muncul peringatan Gatekeeper saat pertama kali dibuka di Mac lain?**
Karena NataClean didistribusikan gratis tanpa sertifikat notarization berbayar Apple Developer. Cukup jalankan `xattr -cr /Applications/NataClean.app` satu kali atau klik **Open Anyway** di **System Settings → Privacy & Security**.

**Apakah membersihkan Cache Browser akan menghapus login atau bookmark?**
Tidak. Pembersihan dibatasi hanya pada direktori disk cache dan GPU cache; cookie, sesi login, bookmark, serta riwayat tetap aman.

**Kenapa ikon NataClean masih ada di Menu Bar setelah tombol tutup (`X`) diklik?**
Secara default, menutup jendela utama membuat NataClean tetap aktif di Menu Bar agar pemantauan CPU, RAM, dan pengingat kesehatan Mac terus berjalan. Klik ikon di Dock, Applications, atau Menu Bar untuk membuka jendela utama kembali, atau ubah perilakunya di **Pengaturan** (`Cmd+,`).

**Apakah izin Full Disk Access wajib diaktifkan?**
Opsional. Tanpa Full Disk Access, macOS membatasi akses ke `~/.Trash` (termasuk fitur **Smart Trash Watcher**) dan cache Safari; seluruh fitur pembersihan, Boost Performa, Space Lens, Duplikat, dan Uninstaller lainnya tetap berjalan normal.

**Bagaimana cara kerja Smart Trash Watcher dan bagaimana menonaktifkannya?**
Saat NataClean berjalan di Menu Bar dan izin akses Trash tersedia, Smart Trash Watcher memeriksa aplikasi `.app` baru yang masuk ke `~/.Trash` (mengabaikan isi Trash lama saat awal dijalankan). Jika ditemukan file sisa di `~/Library`, kamu akan menerima notifikasi dan tombol **Tinjau & Bersihkan** sebelum file apa pun dihapus. Fitur ini dapat diaktifkan atau dimatikan kapan saja lewat **Pengaturan** (`Cmd+,`) maupun ikon roda gigi di Menu Bar.

**Kenapa setelah update ke versi baru izin Full Disk Access perlu diaktifkan ulang?**
Rilis publik NataClean menggunakan *ad-hoc code signing* (gratis, tanpa sertifikat berbayar Apple Developer ID). Akibatnya macOS mengikat izin Full Disk Access ke hash binary (`CDHash`), sehingga saat versi baru menggantikan `.app` lama, hapus entri lama (`-`) lalu tambahkan kembali `NataClean.app` di **System Settings → Privacy & Security → Full Disk Access**. Jika melakukan build lokal di Mac sendiri, buat sertifikat *Code Signing* di Keychain Access dan jalankan `NATACLEAN_SIGN_IDENTITY="Nama Sertifikat" ./scripts/build-app.sh --install` agar izin tetap menempel antar update.

**Apakah aplikasi ini benar-benar gratis?**
Ya. NataClean dirilis di bawah lisensi MIT — gratis digunakan, dimodifikasi, dan dibagikan ke siapa saja.

## Kontribusi

Menemukan bug, masalah kompatibilitas macOS, atau punya ide fitur baru? Silakan buka [Issue](https://github.com/pandupradana2323/NataClean/issues) atau kirim Pull Request.

<hr>

<p align="center"><em>“Ringan, transparan, dan tetap aman.<br>
Dirancang untuk merawat Mac setiap hari tanpa biaya langganan.”</em></p>

<hr>

## License

MIT: [LICENSE](LICENSE)

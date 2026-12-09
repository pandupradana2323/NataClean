<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://github.com/pandupradana2323/NataClean/raw/main/assets/nataclean-banner-dark.png">
    <source media="(prefers-color-scheme: light)" srcset="https://github.com/pandupradana2323/NataClean/raw/main/assets/nataclean-banner-light.png">
    <img src="https://github.com/pandupradana2323/NataClean/raw/main/assets/nataclean-banner-light.png" alt="NataClean" width="100%" />
  </picture>
</p>

<div align="center">

# nataclean

<code>npx nataclean</code>

[![npm](https://img.shields.io/npm/v/nataclean?style=flat-square&color=cb3837&label=npm)](https://www.npmjs.com/package/nataclean)
[![Release](https://img.shields.io/github/v/release/pandupradana2323/NataClean?style=flat-square&color=0ea5a4&label=release)](https://github.com/pandupradana2323/NataClean/releases/latest)
[![macOS](https://img.shields.io/badge/macOS-14%2B%20Universal-0891b2?style=flat-square&logo=apple&logoColor=white)](https://github.com/pandupradana2323/NataClean/releases/latest)
[![License](https://img.shields.io/badge/license-MIT-f4c430?style=flat-square)](LICENSE)

</div>

---

Installer dan updater CLI untuk **NataClean** — aplikasi native macOS cleaner, performance booster, app uninstaller, dan Menu Bar monitor (Universal Binary Apple Silicon & Intel, macOS 14+).

## Penggunaan

```bash
# Install atau update ke versi terbaru dari GitHub Releases
npx nataclean

# Cek versi terpasang vs rilis terbaru
npx nataclean --check

# Pasang ulang paksa tanpa membuka aplikasi setelahnya
npx nataclean --force --no-open

# Hapus NataClean.app dari Applications
npx nataclean --uninstall
```

## Opsi

- `--check` — cek versi terpasang dan versi terbaru di GitHub tanpa mengunduh.
- `--update`, `--install` — pasang atau perbarui ke rilis terbaru (default).
- `--force` — unduh dan pasang ulang meskipun versi sudah terbaru.
- `--no-open` — jangan langsung membuka NataClean setelah selesai dipasang.
- `--uninstall` — tutup dan hapus `NataClean.app` dari `/Applications` atau `~/Applications`.
- `-v`, `--version` — tampilkan versi CLI `nataclean`.
- `-h`, `--help` — tampilkan bantuan.

Repositori utama & kode sumber: https://github.com/pandupradana2323/NataClean

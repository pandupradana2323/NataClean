# nataclean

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

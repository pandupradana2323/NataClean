import NataCleanCore
import SwiftUI

struct SettingsView: View {
    @Bindable var viewModel: AppViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Pengaturan")
                        .font(.title2.weight(.bold))
                    Text("Sesuaikan perilaku jendela, login otomatis, pengingat kesehatan Mac, dan izin sistem.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                windowBehaviorCard
                loginStartupCard
                healthRemindersCard
                permissionsCard
                aboutCard
            }
            .padding(24)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear {
            viewModel.refreshDiskSpace()
        }
    }

    private var windowBehaviorCard: some View {
        settingsCard(title: "Perilaku Jendela", icon: "macwindow") {
            Picker("Saat tombol tutup (X) diklik:", selection: $viewModel.quitOnWindowClose) {
                Text("Tetap aktif di Menu Bar (Disarankan)").tag(false)
                Text("Keluar aplikasi sepenuhnya").tag(true)
            }
            .pickerStyle(.radioGroup)

            Text("Jika tetap aktif di Menu Bar, NataClean tetap memantau kesehatan Mac. Klik ikon NataClean di Dock, Applications, atau Menu Bar kapan saja untuk membuka jendela utama kembali.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var loginStartupCard: some View {
        settingsCard(title: "Login & Startup", icon: "power") {
            Toggle(
                "Jalankan NataClean otomatis saat login macOS",
                isOn: Binding(
                    get: { viewModel.isLaunchAtLoginEnabled },
                    set: { newValue in
                        if newValue != viewModel.isLaunchAtLoginEnabled {
                            viewModel.toggleLaunchAtLogin()
                        }
                    }
                )
            )

            if let msg = viewModel.launchAtLoginMessage {
                Text(msg)
                    .font(.caption)
                    .foregroundStyle(.orange)
            } else {
                Text("Memastikan widget monitoring dan pengingat kesehatan Mac selalu siap di Menu Bar (disarankan terpasang di /Applications).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var healthRemindersCard: some View {
        settingsCard(title: "Pengingat Kesehatan & Smart Watcher", icon: "bell.badge") {
            Toggle("Tampilkan pengingat & notifikasi macOS otomatis", isOn: $viewModel.healthRemindersEnabled)

            Text("Memberi peringatan jika sisa storage di bawah 15 GB, tekanan RAM tinggi (≥ 85%), Tempat Sampah menumpuk, atau belum melakukan scan lebih dari 7 hari.")
                .font(.caption)
                .foregroundStyle(.secondary)

            Divider()

            Toggle("Smart Trash Watcher — Deteksi otomatis sisa aplikasi saat dibuang ke Trash", isOn: $viewModel.trashWatcherEnabled)

            Text("Saat kamu membuang aplikasi (.app) ke Trash lewat Finder, NataClean otomatis memeriksa sisa file-nya di ~/Library dan menawarkan pembersihan.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var permissionsCard: some View {
        settingsCard(title: "Izin Sistem (Full Disk Access)", icon: "lock.shield") {
            HStack {
                HStack(spacing: 8) {
                    Circle()
                        .fill(viewModel.needsFullDiskAccess ? Color.orange : Color.green)
                        .frame(width: 10, height: 10)
                    Text(viewModel.needsFullDiskAccess ? "Disarankan Diaktifkan" : "Aktif / Dapat Mengakses Trash")
                        .font(.subheadline.weight(.medium))
                }

                Spacer()

                Button("Buka Pengaturan Sistem") {
                    viewModel.openFullDiskAccessSettings()
                }
                .controlSize(.small)
            }

            Text("Diperlukan agar NataClean dapat membaca dan membersihkan ~/.Trash serta cache Safari.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var aboutCard: some View {
        settingsCard(title: "Tentang NataClean", icon: "sparkles") {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("NataClean v3.2.0")
                        .font(.headline)
                    Text("Universal Binary (Apple Silicon & Intel) • macOS 14+")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text("Total dibersihkan: \(ByteFormatting.string(from: viewModel.totalFreedEver))")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }

    private func settingsCard<Content: View>(
        title: String,
        icon: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: icon)
                .font(.headline)
            Divider()
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }
}

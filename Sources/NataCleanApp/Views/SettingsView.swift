import NataCleanCore
import SwiftUI

struct SettingsView: View {
    @Bindable var viewModel: AppViewModel
    @Environment(\.colorScheme) private var colorScheme

    private var palette: SpatialPalette {
        SpatialPalette(colorScheme: colorScheme)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SpatialGlassCard(cornerRadius: 22, padding: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Label(viewModel.t("Pengaturan", "Settings"), systemImage: "gearshape.fill")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(palette.primaryInk)
                        Text(viewModel.t(
                            "Sesuaikan tampilan kaca spasial, bahasa, perilaku jendela, login otomatis, pengingat kesehatan Mac, dan pembaruan.",
                            "Customize spatial glass appearance, language, window behavior, login startup, Mac health reminders, and updates."
                        ))
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                appearanceCard
                languageCard
                windowBehaviorCard
                loginStartupCard
                healthRemindersCard
                permissionsCard
                aboutCard
            }
            .padding(20)
        }
        .background(Color.clear)
        .onAppear {
            viewModel.refreshDiskSpace()
        }
    }

    private var appearanceCard: some View {
        settingsCard(title: viewModel.t("Tampilan Spatial Glass", "Spatial Glass Appearance"), icon: "sparkles.rectangle.stack") {
            HStack {
                Text(viewModel.t("Tema jendela mengambang:", "Floating window theme:"))
                    .font(.subheadline)
                    .foregroundStyle(palette.primaryInk)
                Spacer()
                HStack(spacing: 4) {
                    ForEach(AppAppearance.allCases) { mode in
                        let isActive = viewModel.appAppearance == mode
                        Button {
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.82)) {
                                viewModel.appAppearance = mode
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: mode == .light ? "sun.max.fill" : "moon.fill")
                                    .font(.caption)
                                Text(mode.displayName)
                                    .font(.caption.weight(.semibold))
                            }
                            .foregroundStyle(isActive ? palette.activePillInk : palette.secondaryInk)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(
                                isActive ? palette.activePillFill : Color.clear,
                                in: Capsule(style: .continuous)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(3)
                .background(palette.subtleWellFill, in: Capsule(style: .continuous))
            }

            Text(viewModel.t(
                "Kamu juga dapat mengganti Light / Dark langsung dari bilah atas mengambang.",
                "You can also switch Light / Dark anytime from the top floating pill bar."
            ))
            .font(.caption)
            .foregroundStyle(palette.secondaryInk)
        }
    }

    private var languageCard: some View {
        settingsCard(title: viewModel.t("Bahasa / Language", "Language"), icon: "globe") {
            HStack {
                Text(viewModel.t("Bahasa antarmuka aplikasi:", "Interface language:"))
                    .font(.subheadline)
                    .foregroundStyle(palette.primaryInk)
                Spacer()
                Picker("", selection: $viewModel.appLanguage) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(language.displayName).tag(language)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 310)
            }

            Text(viewModel.t(
                "Perubahan bahasa langsung diterapkan ke seluruh jendela dan Menu Bar.",
                "Language changes apply immediately across all windows and the Menu Bar."
            ))
            .font(.caption)
            .foregroundStyle(palette.secondaryInk)
        }
    }

    private var windowBehaviorCard: some View {
        settingsCard(title: viewModel.t("Perilaku Jendela", "Window Behavior"), icon: "macwindow") {
            Picker(viewModel.t("Saat tombol tutup (X) diklik:", "When clicking the close button (X):"), selection: $viewModel.quitOnWindowClose) {
                Text(viewModel.t("Tetap aktif di Menu Bar (Disarankan)", "Keep running in Menu Bar (Recommended)")).tag(false)
                Text(viewModel.t("Keluar aplikasi sepenuhnya", "Quit application completely")).tag(true)
            }
            .pickerStyle(.radioGroup)

            Text(viewModel.t(
                "Jika tetap aktif di Menu Bar, NataClean tetap memantau kesehatan Mac. Klik ikon NataClean di Dock, Applications, atau Menu Bar kapan saja untuk membuka jendela utama kembali.",
                "When kept active in the Menu Bar, NataClean continues monitoring your Mac's health. Click NataClean in the Dock, Applications, or Menu Bar anytime to reopen the main window."
            ))
            .font(.caption)
            .foregroundStyle(palette.secondaryInk)
        }
    }

    private var loginStartupCard: some View {
        settingsCard(title: viewModel.t("Login & Startup", "Login & Startup"), icon: "power") {
            HStack {
                Text(viewModel.t("Jalankan NataClean otomatis saat login macOS", "Launch NataClean automatically at macOS login"))
                    .font(.subheadline)
                    .foregroundStyle(palette.primaryInk)
                Spacer()
                Toggle(
                    "",
                    isOn: Binding(
                        get: { viewModel.isLaunchAtLoginEnabled },
                        set: { newValue in
                            if newValue != viewModel.isLaunchAtLoginEnabled {
                                viewModel.toggleLaunchAtLogin()
                            }
                        }
                    )
                )
                .labelsHidden()
                .toggleStyle(SpatialSwitchToggleStyle(activeColor: palette.spatialGreen, compact: true))
            }

            if let msg = viewModel.launchAtLoginMessage {
                Text(msg)
                    .font(.caption)
                    .foregroundStyle(palette.spatialOrange)
            } else {
                Text(viewModel.t(
                    "Memastikan widget monitoring dan pengingat kesehatan Mac selalu siap di Menu Bar (disarankan terpasang di /Applications).",
                    "Keeps the monitoring widget and Mac health reminders ready in the Menu Bar (recommended to install in /Applications)."
                ))
                .font(.caption)
                .foregroundStyle(palette.secondaryInk)
            }
        }
    }

    private var healthRemindersCard: some View {
        settingsCard(title: viewModel.t("Pengingat Kesehatan & Smart Watcher", "Health Reminders & Smart Watcher"), icon: "bell.badge") {
            HStack {
                Text(viewModel.t("Tampilkan pengingat & notifikasi macOS otomatis", "Show automatic macOS reminders & notifications"))
                    .font(.subheadline)
                    .foregroundStyle(palette.primaryInk)
                Spacer()
                Toggle("", isOn: $viewModel.healthRemindersEnabled)
                    .labelsHidden()
                    .toggleStyle(SpatialSwitchToggleStyle(activeColor: palette.spatialGreen, compact: true))
            }

            Text(viewModel.t(
                "Memberi peringatan jika sisa storage di bawah 15 GB, tekanan RAM tinggi (≥ 85%), Tempat Sampah menumpuk, atau belum melakukan scan lebih dari 7 hari.",
                "Alerts you when free storage drops below 15 GB, RAM pressure is high (≥ 85%), Trash builds up, or no scan has run for over 7 days."
            ))
            .font(.caption)
            .foregroundStyle(palette.secondaryInk)

            Rectangle()
                .fill(palette.hairline)
                .frame(height: 0.8)

            HStack {
                Text(viewModel.t(
                    "Smart Trash Watcher — Deteksi otomatis sisa aplikasi saat dibuang ke Trash",
                    "Smart Trash Watcher — Auto-detect leftover files when an app is trashed"
                ))
                .font(.subheadline)
                .foregroundStyle(palette.primaryInk)
                Spacer()
                Toggle("", isOn: $viewModel.trashWatcherEnabled)
                    .labelsHidden()
                    .toggleStyle(SpatialSwitchToggleStyle(activeColor: palette.spatialGreen, compact: true))
            }

            Text(viewModel.t(
                "Saat kamu membuang aplikasi (.app) ke Trash lewat Finder, NataClean otomatis memeriksa sisa file-nya di ~/Library dan menawarkan pembersihan.",
                "When you drag an app (.app) to Trash in Finder, NataClean automatically inspects its leftover files in ~/Library and offers cleanup."
            ))
            .font(.caption)
            .foregroundStyle(palette.secondaryInk)
        }
    }

    private var permissionsCard: some View {
        settingsCard(title: viewModel.t("Izin Sistem (Full Disk Access)", "System Permissions (Full Disk Access)"), icon: "lock.shield") {
            HStack {
                HStack(spacing: 8) {
                    Circle()
                        .fill(viewModel.needsFullDiskAccess ? palette.spatialOrange : palette.spatialGreen)
                        .frame(width: 10, height: 10)
                    Text(
                        viewModel.needsFullDiskAccess
                            ? viewModel.t("Disarankan Diaktifkan", "Recommended")
                            : viewModel.t("Aktif / Dapat Mengakses Trash", "Active / Can Access Trash")
                    )
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(palette.primaryInk)
                }

                Spacer()

                Button(viewModel.t("Buka Pengaturan Sistem", "Open System Settings")) {
                    viewModel.openFullDiskAccessSettings()
                }
                .buttonStyle(SpatialPillButtonStyle(variant: .frosted))
            }

            Text(viewModel.t(
                "Diperlukan agar NataClean dapat membaca dan membersihkan ~/.Trash, cache Safari, serta backup iOS lokal.",
                "Required so NataClean can read and clean ~/.Trash, Safari caches, and local iOS backups."
            ))
            .font(.caption)
            .foregroundStyle(palette.secondaryInk)
        }
    }

    private var aboutCard: some View {
        settingsCard(title: viewModel.t("Tentang NataClean & Pembaruan", "About NataClean & Updates"), icon: "sparkles") {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("NataClean v\(AppVersion.current)")
                        .font(.headline)
                        .foregroundStyle(palette.primaryInk)
                    Text("Universal Binary (Apple Silicon & Intel) • macOS 14+")
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                }

                Spacer()

                if viewModel.isCheckingUpdates {
                    HStack(spacing: 6) {
                        ProgressView()
                            .controlSize(.small)
                        Text(viewModel.t("Memeriksa...", "Checking..."))
                            .font(.caption)
                            .foregroundStyle(palette.secondaryInk)
                    }
                } else {
                    Button {
                        viewModel.checkForUpdates()
                    } label: {
                        Label(viewModel.t("Periksa Pembaruan", "Check for Updates"), systemImage: "arrow.triangle.2.circlepath")
                    }
                    .buttonStyle(SpatialPillButtonStyle(variant: .frosted))
                }
            }

            if let error = viewModel.updateCheckError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(palette.spatialOrange)
            } else if let result = viewModel.updateCheckResult {
                Rectangle()
                    .fill(palette.hairline)
                    .frame(height: 0.8)
                if result.isUpdateAvailable {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Label(
                                viewModel.t(
                                    "Versi baru tersedia: v\(result.latestVersion)",
                                    "New version available: v\(result.latestVersion)"
                                ),
                                systemImage: "arrow.down.circle.fill"
                            )
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.spatialGreen)

                            Spacer()
                        }

                        if let notes = result.releaseNotes, !notes.isEmpty {
                            Text(notes)
                                .font(.caption)
                                .foregroundStyle(palette.secondaryInk)
                                .lineLimit(4)
                        }

                        HStack(spacing: 8) {
                            Button(viewModel.t("Unduh DMG", "Download DMG")) {
                                viewModel.downloadLatestDMG()
                            }
                            .buttonStyle(SpatialPillButtonStyle(variant: .prominent, tint: palette.spatialGreen))

                            Button(viewModel.t("Buka Halaman Rilis", "Open Release Page")) {
                                viewModel.openUpdateReleasePage()
                            }
                            .buttonStyle(SpatialPillButtonStyle(variant: .frosted))

                            Button(
                                viewModel.copiedUpdateCommand
                                    ? viewModel.t("Tersalin: npx nataclean", "Copied: npx nataclean")
                                    : viewModel.t("Salin npx nataclean", "Copy npx nataclean")
                            ) {
                                viewModel.copyNpxUpdateCommand()
                            }
                            .buttonStyle(SpatialPillButtonStyle(variant: .frosted))
                        }
                    }
                    .padding(10)
                    .background(palette.spatialGreen.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                } else {
                    Label(
                        viewModel.t(
                            "Kamu sudah menggunakan versi terbaru (v\(result.currentVersion)).",
                            "You are already on the latest version (v\(result.currentVersion))."
                        ),
                        systemImage: "checkmark.seal.fill"
                    )
                    .font(.caption)
                    .foregroundStyle(palette.spatialGreen)
                }
            }

            Rectangle()
                .fill(palette.hairline)
                .frame(height: 0.8)

            Text(
                viewModel.isTotalFreedLegacyEstimate
                    ? "\(viewModel.t("Total dibersihkan", "Total freed")): \(ByteFormatting.string(from: viewModel.totalFreedEver)) (\(viewModel.t("estimasi lama", "legacy estimate")))"
                    : "\(viewModel.t("Total dibersihkan", "Total freed")): \(ByteFormatting.string(from: viewModel.totalFreedEver))"
            )
            .font(.caption.weight(.medium))
            .foregroundStyle(palette.secondaryInk)
            .monospacedDigit()
        }
    }

    private func settingsCard<Content: View>(
        title: String,
        icon: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: icon)
                .font(.headline.weight(.bold))
                .foregroundStyle(palette.primaryInk)
            Rectangle()
                .fill(palette.hairline)
                .frame(height: 0.8)
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .spatialGlassCard(cornerRadius: 22)
    }
}

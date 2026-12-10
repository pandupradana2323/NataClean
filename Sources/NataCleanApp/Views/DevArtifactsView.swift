import NataCleanCore
import SwiftUI

struct DevArtifactsView: View {
    @Bindable var viewModel: AppViewModel
    @Environment(\.colorScheme) private var colorScheme

    private var palette: SpatialPalette {
        SpatialPalette(colorScheme: colorScheme)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerCard
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .padding(.bottom, 12)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    projectArtifactsSection
                    iosBackupsSection
                    dockerSection
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }

            if viewModel.hasScannedDevArtifacts && (!viewModel.projectArtifacts.isEmpty || !viewModel.iosBackups.isEmpty) {
                footerBar
            }
        }
        .background(Color.clear)
        .onAppear {
            if !viewModel.hasScannedDevArtifacts && !viewModel.isScanningDevArtifacts {
                viewModel.scanDevArtifacts()
            } else if viewModel.dockerStatus == nil && !viewModel.isCheckingDocker {
                viewModel.refreshDockerStatus()
            }
        }
        .confirmationDialog(
            viewModel.t("Bersihkan Artefak Proyek / Backup iOS?", "Clean Project Artifacts / iOS Backups?"),
            isPresented: $viewModel.showingDevArtifactsConfirmation,
            titleVisibility: .visible
        ) {
            Button(
                viewModel.deletionMode == .permanent
                    ? viewModel.t("Hapus Permanen", "Delete Permanently")
                    : viewModel.t("Pindahkan ke Trash", "Move to Trash"),
                role: .destructive
            ) {
                viewModel.performDevArtifactClean()
            }
            Button(viewModel.t("Batal", "Cancel"), role: .cancel) {}
        } message: {
            Text(
                viewModel.t(
                    "\(viewModel.selectedDevArtifacts.count) item (\(ByteFormatting.string(from: viewModel.selectedDevArtifactBytes))) akan \(viewModel.deletionMode == .permanent ? "dihapus permanen" : "dipindahkan ke Trash"). Artefak build dapat dipasang ulang lewat package manager proyek.",
                    "\(viewModel.selectedDevArtifacts.count) items (\(ByteFormatting.string(from: viewModel.selectedDevArtifactBytes))) will be \(viewModel.deletionMode == .permanent ? "permanently deleted" : "moved to Trash"). Build artifacts can be reinstalled via your project package manager."
                )
            )
        }
        .alert(
            viewModel.t("Konfirmasi Docker Prune", "Confirm Docker Prune"),
            isPresented: Binding(
                get: { viewModel.pendingDockerPrune != nil },
                set: { if !$0 { viewModel.pendingDockerPrune = nil } }
            ),
            presenting: viewModel.pendingDockerPrune
        ) { kind in
            Button(kind.title, role: .destructive) {
                viewModel.pendingDockerPrune = nil
                viewModel.pruneDocker(kind)
            }
            Button(viewModel.t("Batal", "Cancel"), role: .cancel) {
                viewModel.pendingDockerPrune = nil
            }
        } message: { kind in
            let detail = kind == .buildCache
                ? viewModel.t(
                    "Build cache Docker yang tidak terpakai akan dihapus (volume dan container aktif tetap aman).",
                    "Unused Docker build cache will be removed (volumes and active containers stay safe)."
                )
                : viewModel.t(
                    "Image Docker tanpa tag (dangling) yang tidak digunakan akan dihapus (volume tetap aman).",
                    "Unused dangling Docker images will be removed (volumes stay safe)."
                )
            Text(detail)
        }
    }

    private var headerCard: some View {
        SpatialGlassCard(cornerRadius: 22, padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Label(viewModel.t("Dev & Proyek", "Dev & Projects"), systemImage: "hammer.circle")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(palette.primaryInk)
                        Text(
                            viewModel.t(
                                "Temukan proyek dormant (node_modules, .venv, target, .build, .next, Pods), backup iOS lama, dan ruang Docker yang bisa direklamasi.",
                                "Find dormant projects (node_modules, .venv, target, .build, .next, Pods), old iOS backups, and reclaimable Docker space."
                            )
                        )
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                    }

                    Spacer()

                    if viewModel.isScanningDevArtifacts {
                        HStack(spacing: 8) {
                            ProgressView()
                                .controlSize(.small)
                            Button(viewModel.t("Hentikan", "Stop")) {
                                viewModel.cancelDevArtifactsScan()
                            }
                            .buttonStyle(SpatialPillButtonStyle(variant: .danger))
                        }
                    } else {
                        Button {
                            viewModel.chooseDevArtifactsFolder()
                        } label: {
                            Label(viewModel.t("Folder...", "Folder..."), systemImage: "folder")
                        }
                        .buttonStyle(SpatialPillButtonStyle(variant: .frosted))
                        .disabled(viewModel.isCleaning)

                        Button {
                            viewModel.scanDevArtifacts()
                        } label: {
                            Label(viewModel.t("Pindai Sekarang", "Scan Now"), systemImage: "arrow.clockwise")
                        }
                        .buttonStyle(SpatialPillButtonStyle(variant: .prominent, tint: palette.spatialBlue))
                        .disabled(viewModel.isCleaning)
                    }
                }

                HStack(spacing: 12) {
                    Text(viewModel.t("Umur proyek dormant:", "Dormant project age:"))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(palette.secondaryInk)

                    Picker("", selection: $viewModel.dormantAgeFilter) {
                        ForEach(DormantAgeFilter.allCases) { filter in
                            Text(filter.title).tag(filter)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 260)
                    .onChange(of: viewModel.dormantAgeFilter) { _, _ in
                        if viewModel.hasScannedDevArtifacts {
                            viewModel.scanDevArtifacts()
                        }
                    }

                    if let customDir = viewModel.devArtifactsCustomDirectory {
                        HStack(spacing: 4) {
                            Text(customDir.lastPathComponent)
                                .font(.caption)
                                .foregroundStyle(palette.primaryInk)
                                .lineLimit(1)
                            Button {
                                viewModel.resetDevArtifactsFolder()
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.caption)
                                    .foregroundStyle(palette.secondaryInk)
                            }
                            .buttonStyle(.borderless)
                            .help(viewModel.t("Kembalikan ke folder default", "Reset to default project folders"))
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(palette.spatialBlue.opacity(0.14), in: Capsule())
                    }

                    Spacer()

                    if viewModel.isScanningDevArtifacts && !viewModel.devArtifactsScanStatus.isEmpty {
                        Text(viewModel.devArtifactsScanStatus)
                            .font(.caption)
                            .foregroundStyle(palette.secondaryInk)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
            }
        }
    }

    private var projectArtifactsSection: some View {
        SpatialGlassCard(cornerRadius: 22, padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(viewModel.t("Artefak Build Proyek", "Project Build Artifacts"))
                            .font(.headline.weight(.bold))
                            .foregroundStyle(palette.primaryInk)
                        Text(
                            viewModel.t(
                                "Default tidak tercentang otomatis. Hanya folder dengan penanda proyek valid (package.json, Cargo.toml, Package.swift, dll.) yang ditampilkan.",
                                "Unchecked by default. Only folders with a valid project marker (package.json, Cargo.toml, Package.swift, etc.) are listed."
                            )
                        )
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                    }
                    Spacer()
                    if !viewModel.projectArtifacts.isEmpty {
                        Button(viewModel.t("Pilih Semua", "Select All")) {
                            viewModel.selectAllProjectArtifacts()
                        }
                        .buttonStyle(SpatialPillButtonStyle(variant: .frosted))
                        Button(viewModel.t("Batal Pilih", "Clear")) {
                            viewModel.clearDevArtifactSelection()
                        }
                        .buttonStyle(SpatialPillButtonStyle(variant: .frosted))
                    }
                }

                if viewModel.isScanningDevArtifacts && !viewModel.hasScannedDevArtifacts {
                    HStack {
                        Spacer()
                        ProgressView(viewModel.t("Memindai folder proyek...", "Scanning project folders..."))
                            .padding(20)
                        Spacer()
                    }
                } else if viewModel.projectArtifacts.isEmpty {
                    Text(
                        viewModel.hasScannedDevArtifacts
                            ? viewModel.t("Tidak ditemukan artefak proyek dormant sesuai filter.", "No dormant project artifacts found for the selected filter.")
                            : viewModel.t("Klik Pindai Sekarang untuk memeriksa folder proyek.", "Click Scan Now to inspect your project folders.")
                    )
                    .font(.subheadline)
                    .foregroundStyle(palette.secondaryInk)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .spatialGlassCard(cornerRadius: 14, isSubCard: true)
                } else {
                    VStack(spacing: 8) {
                        ForEach(viewModel.projectArtifacts) { item in
                            artifactRow(item)
                        }
                    }
                }
            }
        }
    }

    private var iosBackupsSection: some View {
        SpatialGlassCard(cornerRadius: 22, padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(viewModel.t("Backup iOS / iPadOS Lokal", "Local iOS / iPadOS Backups"))
                        .font(.headline.weight(.bold))
                        .foregroundStyle(palette.primaryInk)
                    Text("~/Library/Application Support/MobileSync/Backup")
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                }

                if viewModel.iosBackupsPermissionDenied {
                    HStack(spacing: 12) {
                        Image(systemName: "lock.shield.fill")
                            .foregroundStyle(palette.spatialOrange)
                        Text(
                            viewModel.iosBackupsError ?? viewModel.t(
                                "Full Disk Access diperlukan untuk membaca backup iOS.",
                                "Full Disk Access is required to read iOS backups."
                            )
                        )
                        .font(.caption)
                        .foregroundStyle(palette.primaryInk)
                        Spacer()
                        Button(viewModel.t("Buka Pengaturan", "Open Settings")) {
                            viewModel.openFullDiskAccessSettings()
                        }
                        .buttonStyle(SpatialPillButtonStyle(variant: .prominent, tint: palette.spatialOrange))
                    }
                    .padding(12)
                    .background(palette.spatialOrange.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                } else if viewModel.iosBackups.isEmpty {
                    Text(viewModel.t("Tidak ditemukan backup perangkat iOS/iPadOS lokal.", "No local iOS/iPadOS device backups found."))
                        .font(.subheadline)
                        .foregroundStyle(palette.secondaryInk)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .spatialGlassCard(cornerRadius: 14, isSubCard: true)
                } else {
                    VStack(spacing: 8) {
                        ForEach(viewModel.iosBackups) { item in
                            artifactRow(item)
                        }
                    }
                }
            }
        }
    }

    private var dockerSection: some View {
        SpatialGlassCard(cornerRadius: 22, padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Docker & OrbStack")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(palette.primaryInk)
                        Text(
                            viewModel.t(
                                "Pantau ruang yang bisa diklaim kembali dari build cache dan dangling images (volume data tidak disentuh).",
                                "Inspect reclaimable space from build cache and dangling images (data volumes are never touched)."
                            )
                        )
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                    }
                    Spacer()
                    Button {
                        viewModel.refreshDockerStatus()
                    } label: {
                        Label(viewModel.t("Segarkan", "Refresh"), systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(SpatialPillButtonStyle(variant: .frosted))
                    .disabled(viewModel.isCheckingDocker || viewModel.isPruningDocker)
                }

                if let msg = viewModel.dockerActionMessage {
                    Text(msg)
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                }

                if viewModel.isCheckingDocker && viewModel.dockerStatus == nil {
                    ProgressView(viewModel.t("Memeriksa status Docker...", "Checking Docker status..."))
                        .padding(8)
                } else if let status = viewModel.dockerStatus {
                    if !status.isInstalled {
                        Text(status.errorMessage ?? viewModel.t("Docker CLI tidak terpasang.", "Docker CLI is not installed."))
                            .font(.subheadline)
                            .foregroundStyle(palette.secondaryInk)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .spatialGlassCard(cornerRadius: 14, isSubCard: true)
                    } else if !status.isDaemonRunning {
                        Text(status.errorMessage ?? viewModel.t("Daemon Docker sedang tidak berjalan.", "Docker daemon is not running."))
                            .font(.subheadline)
                            .foregroundStyle(palette.secondaryInk)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .spatialGlassCard(cornerRadius: 14, isSubCard: true)
                    } else {
                        if status.rows.isEmpty {
                            Text(viewModel.t("Tidak ada data penggunaan Docker.", "No Docker disk usage rows found."))
                                .font(.subheadline)
                                .foregroundStyle(palette.secondaryInk)
                        } else {
                            VStack(spacing: 8) {
                                ForEach(status.rows) { row in
                                    HStack {
                                        Text(row.type)
                                            .font(.body.weight(.medium))
                                            .foregroundStyle(palette.primaryInk)
                                        Text("(\(row.activeCount)/\(row.totalCount) \(viewModel.t("aktif", "active")))")
                                            .font(.caption)
                                            .foregroundStyle(palette.secondaryInk)
                                        Spacer()
                                        VStack(alignment: .trailing, spacing: 2) {
                                            Text(row.sizeText)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(palette.primaryInk)
                                                .monospacedDigit()
                                            Text("\(viewModel.t("Bisa direklamasi", "Reclaimable")): \(row.reclaimableText)")
                                                .font(.caption2)
                                                .foregroundStyle(palette.secondaryInk)
                                                .monospacedDigit()
                                        }
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .spatialGlassCard(cornerRadius: 14, isSubCard: true)
                                }
                            }
                        }

                        HStack(spacing: 10) {
                            Button {
                                viewModel.pendingDockerPrune = .buildCache
                            } label: {
                                Label(DockerPruneKind.buildCache.title, systemImage: "wrench.and.screwdriver")
                            }
                            .buttonStyle(SpatialPillButtonStyle(variant: .frosted))
                            .disabled(viewModel.isPruningDocker)

                            Button {
                                viewModel.pendingDockerPrune = .danglingImages
                            } label: {
                                Label(DockerPruneKind.danglingImages.title, systemImage: "square.stack.3d.down.right")
                            }
                            .buttonStyle(SpatialPillButtonStyle(variant: .frosted))
                            .disabled(viewModel.isPruningDocker)

                            if viewModel.isPruningDocker {
                                ProgressView()
                                    .controlSize(.small)
                            }
                            Spacer()
                        }
                    }
                } else {
                    Text(viewModel.t("Belum diperiksa.", "Not checked yet."))
                        .font(.subheadline)
                        .foregroundStyle(palette.secondaryInk)
                }
            }
        }
    }

    private func artifactRow(_ item: DevArtifactItem) -> some View {
        let isSelected = viewModel.selectedDevArtifactIDs.contains(item.id)
        return HStack(spacing: 12) {
            Toggle(
                "",
                isOn: Binding(
                    get: { isSelected },
                    set: { _ in viewModel.toggleDevArtifact(item) }
                )
            )
            .labelsHidden()
            .toggleStyle(.checkbox)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(item.projectName)
                        .font(.body.weight(.medium))
                        .foregroundStyle(palette.primaryInk)
                        .lineLimit(1)
                    Text(item.artifactName)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(palette.spatialBlue.opacity(0.16), in: Capsule())
                        .foregroundStyle(palette.spatialBlue)
                }

                HStack(spacing: 8) {
                    Text(item.displayPath)
                        .font(.caption2)
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if let date = item.lastActivityDate {
                        Text("• \(date.formatted(date: .abbreviated, time: .omitted))")
                            .font(.caption2)
                            .foregroundStyle(palette.tertiaryInk)
                    }
                }
            }

            Spacer()

            Text(ByteFormatting.string(from: item.sizeBytes))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.primaryInk)
                .monospacedDigit()

            Button {
                viewModel.revealURLInFinder(item.url)
            } label: {
                Image(systemName: "folder")
                    .foregroundStyle(palette.secondaryInk)
            }
            .buttonStyle(.borderless)
            .help(viewModel.t("Tampilkan di Finder", "Reveal in Finder"))

            Button {
                viewModel.excludeDevArtifact(item)
            } label: {
                Image(systemName: "hand.raised")
                    .foregroundStyle(palette.secondaryInk)
            }
            .buttonStyle(.borderless)
            .help(viewModel.t("Tambahkan ke Pengecualian", "Add to Exclusions"))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .spatialGlassCard(cornerRadius: 14, isSubCard: true)
    }

    private var footerBar: some View {
        HStack {
            Text(
                viewModel.t(
                    "Dipilih: \(viewModel.selectedDevArtifacts.count) item (\(ByteFormatting.string(from: viewModel.selectedDevArtifactBytes)))",
                    "Selected: \(viewModel.selectedDevArtifacts.count) items (\(ByteFormatting.string(from: viewModel.selectedDevArtifactBytes)))"
                )
            )
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(palette.primaryInk)
            .monospacedDigit()

            Spacer()

            Picker("", selection: $viewModel.deletionMode) {
                ForEach(DeletionMode.allCases) { mode in
                    Text(mode.shortTitle).tag(mode)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(width: 190)

            Button(
                viewModel.deletionMode == .permanent
                    ? viewModel.t("Hapus Permanen", "Delete Permanently")
                    : viewModel.t("Pindahkan ke Trash", "Move to Trash")
            ) {
                viewModel.showingDevArtifactsConfirmation = true
            }
            .buttonStyle(SpatialPillButtonStyle(
                variant: viewModel.deletionMode == .permanent ? .danger : .prominent,
                tint: palette.spatialBlue
            ))
            .disabled(viewModel.selectedDevArtifacts.isEmpty || viewModel.isCleaning || viewModel.isScanningDevArtifacts)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(palette.innerCardFill)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(palette.hairline)
                .frame(height: 0.8)
        }
    }
}

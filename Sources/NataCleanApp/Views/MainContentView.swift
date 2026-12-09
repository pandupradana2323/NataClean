import NataCleanCore
import SwiftUI

struct MainContentView: View {
    @Bindable var viewModel: AppViewModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        NavigationSplitView {
            List(selection: $viewModel.selectedSection) {
                Section("Utama") {
                    Label("Ringkasan", systemImage: "gauge.with.dots.needle.67percent")
                        .tag(SidebarSection.overview)

                    HStack {
                        Label("Performa & Boost", systemImage: "bolt.fill")
                        Spacer()
                        if viewModel.isBoosting {
                            ProgressView()
                                .controlSize(.mini)
                        } else if viewModel.systemSnapshot.memory.pressurePercent >= 80 {
                            Text("\(viewModel.systemSnapshot.memory.pressurePercent)%")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                                .background(Color.orange.opacity(0.18), in: Capsule())
                                .foregroundStyle(.orange)
                        }
                    }
                    .tag(SidebarSection.performance)

                    HStack {
                        Label("Uninstall Aplikasi", systemImage: "shippingbox.and.arrow.backward")
                        Spacer()
                        if viewModel.hasScannedApps {
                            Text("\(viewModel.installedApps.count)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                    .tag(SidebarSection.uninstaller)
                }

                Section("Alat Tambahan") {
                    Label("Space Lens", systemImage: "chart.bar.doc.horizontal")
                        .tag(SidebarSection.spaceLens)

                    HStack {
                        Label("File Duplikat", systemImage: "doc.on.doc")
                        Spacer()
                        if viewModel.hasScannedDuplicates && !viewModel.duplicateGroups.isEmpty {
                            Text("\(viewModel.duplicateGroups.count)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                    .tag(SidebarSection.duplicates)

                    HStack {
                        Label("Item Startup", systemImage: "power")
                        Spacer()
                        if viewModel.hasScannedStartupAgents {
                            Text("\(viewModel.startupAgents.filter(\.isEnabled).count)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                    .tag(SidebarSection.startupAgents)
                }

                Section("Sampah Harian") {
                    ForEach(JunkCategory.dailyCategories) { category in
                        sidebarCategoryRow(category)
                    }
                }

                Section("Deep Clean") {
                    ForEach(JunkCategory.deepCleanCategories) { category in
                        sidebarCategoryRow(category)
                    }
                }

                Section("Lainnya") {
                    HStack {
                        Label("Pengecualian", systemImage: "hand.raised")
                        Spacer()
                        if !viewModel.excludedPaths.isEmpty {
                            Text("\(viewModel.excludedPaths.count)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                    .tag(SidebarSection.exclusions)

                    Label("Riwayat", systemImage: "clock.arrow.circlepath")
                        .tag(SidebarSection.history)

                    Label("Pengaturan", systemImage: "gearshape")
                        .tag(SidebarSection.settings)
                }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 230, ideal: 260, max: 300)
        } detail: {
            VStack(spacing: 0) {
                if let detected = viewModel.pendingTrashedApp {
                    trashedAppBanner(detected)
                    Divider()
                }

                Group {
                    switch viewModel.selectedSection {
                    case .overview:
                        OverviewView(viewModel: viewModel)
                    case .performance:
                        PerformanceBoostView(viewModel: viewModel)
                    case .uninstaller:
                        UninstallerView(viewModel: viewModel)
                    case .spaceLens:
                        SpaceLensView(viewModel: viewModel)
                    case .duplicates:
                        DuplicateFinderView(viewModel: viewModel)
                    case .startupAgents:
                        StartupAgentsView(viewModel: viewModel)
                    case .category(let category):
                        CategoryDetailView(viewModel: viewModel, category: category)
                    case .exclusions:
                        ExclusionsView(viewModel: viewModel)
                    case .history:
                        HistoryView(viewModel: viewModel)
                    case .settings:
                        SettingsView(viewModel: viewModel)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(MainWindowBridge())
        .onAppear {
            WindowCoordinator.shared.registerOpenWindow {
                openWindow(id: "main")
            }
        }
        .sheet(isPresented: $viewModel.showingCleanConfirmation) {
            CleanConfirmationSheet(viewModel: viewModel)
        }
        .sheet(isPresented: $viewModel.showingUninstallConfirmation) {
            UninstallConfirmationSheet(viewModel: viewModel)
        }
        .sheet(isPresented: $viewModel.showingTrashedAppSheet) {
            TrashedAppLeftoverSheet(viewModel: viewModel)
        }
        .sheet(isPresented: $viewModel.showingCleanResultSheet) {
            if let result = viewModel.lastCleanResult {
                CleanResultSheet(result: result) {
                    viewModel.showingCleanResultSheet = false
                }
            }
        }
        .overlay {
            if viewModel.isCleaning {
                CleaningProgressOverlay(
                    current: viewModel.cleanProgressCount,
                    total: viewModel.cleanTotalCount,
                    itemName: viewModel.cleanCurrentItemName
                )
            }
        }
    }

    @ViewBuilder
    private func sidebarCategoryRow(_ category: JunkCategory) -> some View {
        let res = viewModel.result(for: category)
        HStack {
            Label(category.title, systemImage: category.systemImage)
            Spacer()
            if viewModel.hasScanned(category) {
                if category == .systemDeepClean && res.totalBytes == 0 && !res.items.isEmpty {
                    Text("\(res.items.count) snap")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                } else {
                    Text(ByteFormatting.string(from: res.totalBytes))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
        }
        .tag(SidebarSection.category(category))
    }

    private func trashedAppBanner(_ detection: TrashedAppDetection) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "sparkles.rectangle.stack.fill")
                .font(.title3)
                .foregroundStyle(.orange)

            VStack(alignment: .leading, spacing: 2) {
                Text("Smart Trash Watcher: \(detection.appName) baru dibuang ke Trash")
                    .font(.subheadline.weight(.semibold))
                Text("Ditemukan \(detection.leftoverFiles.count) file sisa (\(ByteFormatting.string(from: detection.totalLeftoverBytes))) di ~/Library.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button("Abaikan") {
                viewModel.dismissPendingTrashedApp()
            }
            .controlSize(.small)

            Button("Tinjau & Bersihkan") {
                viewModel.openTrashedAppCleanupSheet()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(Color.orange.opacity(0.11))
    }
}

private struct TrashedAppLeftoverSheet: View {
    @Bindable var viewModel: AppViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let detection = viewModel.pendingTrashedApp {
                HStack(spacing: 12) {
                    Image(systemName: "shippingbox.and.arrow.backward.fill")
                        .font(.system(size: 30))
                        .foregroundStyle(.orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Bersihkan Sisa \(detection.appName)")
                            .font(.headline)
                        Text("\(detection.leftoverFiles.count) file sisa ditemukan (\(ByteFormatting.string(from: detection.totalLeftoverBytes)))")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                Divider()

                List(detection.leftoverFiles) { file in
                    HStack(spacing: 10) {
                        Toggle("", isOn: Binding(
                            get: { viewModel.selectedTrashedLeftoverIDs.contains(file.id) },
                            set: { _ in viewModel.toggleTrashedLeftoverFile(file) }
                        ))
                        .toggleStyle(.checkbox)
                        .labelsHidden()

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(file.name)
                                    .font(.body)
                                    .lineLimit(1)
                                Text(file.kind.rawValue)
                                    .font(.caption2.weight(.medium))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1)
                                    .background(Color.secondary.opacity(0.14), in: Capsule())
                                    .foregroundStyle(.secondary)
                            }
                            Text(file.displayPath)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }

                        Spacer()

                        Text(ByteFormatting.string(from: file.sizeBytes))
                            .font(.subheadline.weight(.medium))
                            .monospacedDigit()

                        Button {
                            viewModel.revealURLInFinder(file.url)
                        } label: {
                            Image(systemName: "folder")
                        }
                        .buttonStyle(.borderless)
                    }
                }
                .listStyle(.inset)
                .frame(height: 220)

                HStack {
                    Picker("Mode:", selection: $viewModel.deletionMode) {
                        ForEach(DeletionMode.allCases) { mode in
                            Text(mode.shortTitle).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 190)

                    Spacer()

                    Button("Abaikan", role: .cancel) {
                        viewModel.dismissPendingTrashedApp()
                    }

                    Button("Bersihkan Sisa (\(ByteFormatting.string(from: viewModel.selectedTrashedLeftoverBytes)))") {
                        viewModel.cleanPendingTrashedAppLeftovers()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                    .disabled(viewModel.selectedTrashedLeftoverFiles.isEmpty || viewModel.isCleaning)
                }
            }
        }
        .padding(24)
        .frame(width: 540)
    }
}

private struct CleanConfirmationSheet: View {
    @Bindable var viewModel: AppViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: viewModel.hasPermanentItemsSelected || viewModel.hasAdminItemsSelected ? "exclamationmark.triangle.fill" : "trash.circle.fill")
                    .font(.system(size: 32))
                    .foregroundStyle(viewModel.hasPermanentItemsSelected || viewModel.hasAdminItemsSelected ? .orange : .accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Konfirmasi Pembersihan")
                        .font(.headline)
                    Text("\(viewModel.selectedItems.count) item (\(ByteFormatting.string(from: viewModel.selectedTotalBytes))) akan dibersihkan.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Mode Penghapusan:")
                        .font(.subheadline.weight(.medium))
                    Spacer()
                    Picker("", selection: $viewModel.deletionMode) {
                        ForEach(DeletionMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 260)
                }

                if viewModel.hasManualReviewItemsSelected {
                    Label(
                        "Termasuk item Review Manual (File Besar / Sisa Aplikasi) — pastikan item yang dicentang memang ingin dihapus.",
                        systemImage: "eye.trianglebadge.exclamationmark"
                    )
                    .font(.caption)
                    .foregroundStyle(.orange)
                }

                if viewModel.hasAdminItemsSelected {
                    Label(
                        "Termasuk item Sistem/Snapshot — macOS akan meminta password Admin atau Touch ID dan menghapusnya secara permanen.",
                        systemImage: "lock.shield"
                    )
                    .font(.caption)
                    .foregroundStyle(.orange)
                }

                if viewModel.deletionMode == .moveToTrash {
                    let trashItemsCount = viewModel.selectedItems.filter { $0.requiresPermanentDelete && !$0.requiresAdminPrivilege }.count
                    if trashItemsCount > 0 {
                        Label(
                            "\(trashItemsCount) item sudah berada di Tempat Sampah (~/.Trash) dan akan dihapus permanen.",
                            systemImage: "info.circle.fill"
                        )
                        .font(.caption)
                        .foregroundStyle(.orange)
                    } else if !viewModel.hasAdminItemsSelected {
                        Label(
                            "File akan dipindahkan ke Trash sehingga masih bisa dikembalikan jika diperlukan.",
                            systemImage: "checkmark.shield"
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                } else {
                    Label(
                        "Perhatian: Hapus Permanen tidak melewati Trash dan tidak dapat dibatalkan.",
                        systemImage: "exclamationmark.octagon.fill"
                    )
                    .font(.caption)
                    .foregroundStyle(.red)
                }
            }

            HStack {
                Spacer()
                Button("Batal", role: .cancel) {
                    viewModel.showingCleanConfirmation = false
                }
                .keyboardShortcut(.cancelAction)

                Button(viewModel.deletionMode == .permanent ? "Hapus Permanen" : "Bersihkan Sekarang") {
                    viewModel.performClean()
                }
                .buttonStyle(.borderedProminent)
                .tint(viewModel.hasPermanentItemsSelected || viewModel.hasAdminItemsSelected ? .orange : .accentColor)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 500)
    }
}

private struct UninstallConfirmationSheet: View {
    @Bindable var viewModel: AppViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: viewModel.uninstallAsResetOnly ? "arrow.counterclockwise.circle.fill" : "shippingbox.and.arrow.backward.fill")
                    .font(.system(size: 32))
                    .foregroundStyle(viewModel.uninstallAsResetOnly ? .orange : .red)
                VStack(alignment: .leading, spacing: 2) {
                    Text(viewModel.uninstallAsResetOnly ? "Konfirmasi Reset Aplikasi" : "Konfirmasi Uninstall Aplikasi")
                        .font(.headline)
                    if let app = viewModel.selectedApp {
                        Text("\(app.name) • \(viewModel.selectedUninstallFiles.count) item (\(ByteFormatting.string(from: viewModel.selectedUninstallBytes)))")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                if viewModel.uninstallAsResetOnly {
                    Label(
                        "Hanya cache, preferences, dan folder data aplikasi yang dihapus. File .app utama tetap dipertahankan.",
                        systemImage: "info.circle"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                } else {
                    Label(
                        "Aplikasi beserta file terkait yang dicentang akan dihapus. Jika aplikasi sedang berjalan, NataClean akan menutupnya terlebih dahulu.",
                        systemImage: "exclamationmark.triangle"
                    )
                    .font(.caption)
                    .foregroundStyle(.orange)
                }

                if viewModel.deletionMode == .permanent {
                    Label(
                        "Mode Hapus Permanen aktif — file tidak melewati Trash.",
                        systemImage: "exclamationmark.octagon.fill"
                    )
                    .font(.caption)
                    .foregroundStyle(.red)
                }
            }

            HStack {
                Spacer()
                Button("Batal", role: .cancel) {
                    viewModel.showingUninstallConfirmation = false
                }
                .keyboardShortcut(.cancelAction)

                Button(viewModel.uninstallAsResetOnly ? "Reset Sekarang" : "Uninstall Sekarang") {
                    viewModel.performUninstall()
                }
                .buttonStyle(.borderedProminent)
                .tint(viewModel.uninstallAsResetOnly ? .orange : .red)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 470)
    }
}

private struct CleanResultSheet: View {
    let result: CleanResult
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: result.failures.isEmpty ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .font(.system(size: 32))
                    .foregroundStyle(result.failures.isEmpty ? .green : .orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Pembersihan Selesai")
                        .font(.headline)
                    if result.freedBytes > 0 && result.trashedBytes > 0 {
                        Text("\(result.cleanedCount) item diproses • \(ByteFormatting.string(from: result.freedBytes)) dibebaskan, \(ByteFormatting.string(from: result.trashedBytes)) ke Trash")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else if result.trashedBytes > 0 {
                        Text("\(result.cleanedCount) item dipindahkan ke Trash (\(ByteFormatting.string(from: result.trashedBytes))) • 0 B dibebaskan permanen")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("\(result.cleanedCount) item dibersihkan • \(ByteFormatting.string(from: result.freedBytes)) dibebaskan")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if !result.failures.isEmpty {
                Divider()
                Text("\(result.failures.count) item dilewati (sedang dipakai, dibatalkan, atau dilindungi):")
                    .font(.subheadline.weight(.medium))

                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(result.failures) { failure in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(failure.itemName)
                                    .font(.caption.weight(.semibold))
                                Text(failure.reason)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(8)
                            .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
                        }
                    }
                }
                .frame(maxHeight: 160)
            }

            HStack {
                Spacer()
                Button("Tutup") {
                    onDismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 450)
    }
}

private struct CleaningProgressOverlay: View {
    let current: Int
    let total: Int
    let itemName: String

    var body: some View {
        ZStack {
            Color.black.opacity(0.25)
                .ignoresSafeArea()
            VStack(spacing: 12) {
                ProgressView(value: Double(current), total: Double(max(1, total)))
                    .progressViewStyle(.linear)
                    .frame(width: 260)
                Text("Memproses \(current) dari \(total)...")
                    .font(.headline)
                Text(itemName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: 260)
            }
            .padding(24)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
            .shadow(radius: 12)
        }
    }
}

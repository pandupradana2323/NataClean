import AppKit
import NataCleanCore
import SwiftUI

struct CategoryDetailView: View {
    @Bindable var viewModel: AppViewModel
    let category: JunkCategory

    private var categoryResult: CategoryScanResult {
        viewModel.result(for: category)
    }

    private var hasScannedCategory: Bool {
        viewModel.hasScanned(category)
    }

    private var filteredItems: [ScannedItem] {
        let base: [ScannedItem]
        if viewModel.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            base = categoryResult.items
        } else {
            let query = viewModel.searchText.lowercased()
            base = categoryResult.items.filter {
                $0.name.lowercased().contains(query) || $0.displayPath.lowercased().contains(query)
            }
        }

        switch viewModel.sortOrder {
        case .largest:
            return base.sorted { $0.sizeBytes > $1.sizeBytes }
        case .newest:
            return base.sorted { ($0.modifiedDate ?? .distantPast) > ($1.modifiedDate ?? .distantPast) }
        case .name:
            return base.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider()

            if !hasScannedCategory {
                ContentUnavailableView {
                    Label("Belum Dipindai", systemImage: category.systemImage)
                } description: {
                    Text(category.descriptionText)
                } actions: {
                    Button("Scan Kategori Ini") {
                        viewModel.rescanCategory(category)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(viewModel.isScanning || viewModel.isCleaning)
                }
            } else if categoryResult.permissionDenied {
                ContentUnavailableView {
                    Label("Izin Akses Diperlukan", systemImage: "lock.shield")
                } description: {
                    Text(categoryResult.errorMessage ?? "Berikan izin Full Disk Access untuk membaca \(category.shortSubtitle).")
                } actions: {
                    Button("Buka Pengaturan Privasi") {
                        viewModel.openFullDiskAccessSettings()
                    }
                    .buttonStyle(.borderedProminent)
                }
            } else if categoryResult.items.isEmpty {
                ContentUnavailableView {
                    Label("Bersih!", systemImage: "checkmark.seal.fill")
                } description: {
                    Text("Tidak ditemukan item pada kategori \(category.title).")
                }
            } else {
                toolbarControls
                Divider()
                List(filteredItems) { item in
                    ScannedItemRow(
                        item: item,
                        isSelected: viewModel.isSelected(item),
                        onToggle: { viewModel.toggleSelection(for: item) },
                        onReveal: { viewModel.revealInFinder(item) },
                        onExclude: { viewModel.exclude(item: item) }
                    )
                }
                .listStyle(.inset)
            }

            if hasScannedCategory && !categoryResult.items.isEmpty {
                Divider()
                footerBar
            }
        }
        .onChange(of: category) { _, _ in
            viewModel.searchText = ""
        }
    }

    private var headerBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(category.title, systemImage: category.systemImage)
                    .font(.title2.weight(.bold))
                Spacer()
                if hasScannedCategory {
                    Text(ByteFormatting.string(from: categoryResult.totalBytes))
                        .font(.title3.weight(.semibold))
                        .monospacedDigit()
                }
                Button {
                    viewModel.rescanCategory(category)
                } label: {
                    Label("Scan Kategori Ini", systemImage: "arrow.clockwise")
                }
                .controlSize(.small)
                .disabled(viewModel.isScanning || viewModel.isCleaning)
            }

            Text(category.descriptionText)
                .font(.caption)
                .foregroundStyle(.secondary)

            if category.requiresManualReview {
                Label(
                    "Review Manual: item di kategori ini sengaja tidak dicentang otomatis agar kamu bisa memeriksa satu per satu sebelum menghapus.",
                    systemImage: "exclamationmark.triangle.fill"
                )
                .font(.caption)
                .foregroundStyle(.orange)
            }

            if category == .oldInstallers {
                HStack {
                    Text("Filter usia file:")
                        .font(.caption.weight(.medium))
                    Picker("", selection: $viewModel.installerAgeFilter) {
                        ForEach(InstallerAgeFilter.allCases) { filter in
                            Text(filter.title).tag(filter)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 240)
                    .onChange(of: viewModel.installerAgeFilter) { _, _ in
                        if hasScannedCategory {
                            viewModel.rescanInstallersOnly()
                        }
                    }
                    Spacer()
                }
                .padding(.top, 2)
            }

            if category == .largeFiles {
                HStack {
                    Text("Ukuran minimum:")
                        .font(.caption.weight(.medium))
                    Picker("", selection: $viewModel.largeFileSizeFilter) {
                        ForEach(LargeFileSizeFilter.allCases) { filter in
                            Text(filter.title).tag(filter)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 320)
                    .onChange(of: viewModel.largeFileSizeFilter) { _, _ in
                        if hasScannedCategory {
                            viewModel.rescanCategory(.largeFiles)
                        }
                    }
                    Spacer()
                }
                .padding(.top, 2)
            }

            if category == .systemDeepClean {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 10) {
                        Label(
                            "Pembersihan sistem & snapshot memerlukan password Admin / Touch ID dan bersifat permanen.",
                            systemImage: "lock.shield"
                        )
                        .font(.caption)
                        .foregroundStyle(.blue)

                        Spacer()

                        Button {
                            viewModel.thinTimeMachineSnapshots()
                        } label: {
                            if viewModel.isThinningSnapshots {
                                Text("Menipiskan...")
                            } else {
                                Label("Tipiskan Snapshot (10 GB)", systemImage: "clock.arrow.2.circlepath")
                            }
                        }
                        .controlSize(.small)
                        .disabled(viewModel.isThinningSnapshots || viewModel.isScanning || viewModel.isCleaning)
                    }

                    if let statusMsg = viewModel.snapshotStatusMessage {
                        Text(statusMsg)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(10)
                .background(Color.blue.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    private var toolbarControls: some View {
        HStack(spacing: 12) {
            TextField("Cari nama atau path...", text: $viewModel.searchText)
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 260)

            Picker("Urutkan", selection: $viewModel.sortOrder) {
                ForEach(ItemSortOrder.allCases) { order in
                    Text(order.rawValue).tag(order)
                }
            }
            .labelsHidden()
            .frame(width: 110)

            Spacer()

            let selectedCount = viewModel.selectedItems(in: category).count
            Text("\(selectedCount)/\(categoryResult.items.count) dipilih")
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()

            Button("Pilih Semua") {
                viewModel.selectAll(in: category)
            }
            .controlSize(.small)

            Button("Batal Pilih") {
                viewModel.deselectAll(in: category)
            }
            .controlSize(.small)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
    }

    private var footerBar: some View {
        HStack {
            let categorySelectedBytes = viewModel.selectedBytes(in: category)
            VStack(alignment: .leading, spacing: 2) {
                Text("Dipilih di kategori ini: \(ByteFormatting.string(from: categorySelectedBytes))")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                if viewModel.selectedItems.count > viewModel.selectedItems(in: category).count {
                    Text("Total semua kategori terpilih: \(ByteFormatting.string(from: viewModel.selectedTotalBytes))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            Picker("Mode:", selection: $viewModel.deletionMode) {
                ForEach(DeletionMode.allCases) { mode in
                    Text(mode.shortTitle).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .frame(width: 200)

            Button("Bersihkan Sekarang") {
                viewModel.requestCleanConfirmation()
            }
            .buttonStyle(.borderedProminent)
            .disabled(viewModel.selectedItems.isEmpty || viewModel.isScanning || viewModel.isCleaning)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.bar)
    }
}

private struct ScannedItemRow: View {
    let item: ScannedItem
    let isSelected: Bool
    let onToggle: () -> Void
    let onReveal: () -> Void
    let onExclude: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Toggle("", isOn: Binding(
                get: { isSelected },
                set: { _ in onToggle() }
            ))
            .toggleStyle(.checkbox)
            .labelsHidden()

            if case .timeMachineSnapshot = item.kind {
                Image(systemName: "clock.arrow.2.circlepath")
                    .font(.title3)
                    .foregroundStyle(.blue)
                    .frame(width: 24, height: 24)
            } else {
                Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path))
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 24, height: 24)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(item.name)
                        .font(.body)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if item.requiresAdminPrivilege {
                        Text("Admin")
                            .font(.caption2.weight(.medium))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Color.blue.opacity(0.15), in: Capsule())
                            .foregroundStyle(.blue)
                    } else if item.requiresPermanentDelete {
                        Text("Permanen")
                            .font(.caption2.weight(.medium))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Color.orange.opacity(0.15), in: Capsule())
                            .foregroundStyle(.orange)
                    }
                }
                HStack(spacing: 8) {
                    Text(item.displayPath)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if let date = item.modifiedDate {
                        Text("• \(date.formatted(date: .abbreviated, time: .omitted))")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }
            }

            Spacer()

            if case .timeMachineSnapshot = item.kind {
                Text("Snapshot")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            } else {
                Text(ByteFormatting.string(from: item.sizeBytes))
                    .font(.body.weight(.medium))
                    .monospacedDigit()
            }

            if case .filesystem = item.kind {
                HStack(spacing: 4) {
                    Button {
                        onReveal()
                    } label: {
                        Image(systemName: "folder")
                    }
                    .buttonStyle(.borderless)
                    .help("Tampilkan di Finder")

                    Button {
                        onExclude()
                    } label: {
                        Image(systemName: "hand.raised")
                    }
                    .buttonStyle(.borderless)
                    .help("Kecualikan dari pembersihan")
                }
            }
        }
        .padding(.vertical, 3)
    }
}

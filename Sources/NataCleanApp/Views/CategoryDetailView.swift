import AppKit
import NataCleanCore
import SwiftUI

struct CategoryDetailView: View {
    @Bindable var viewModel: AppViewModel
    let category: JunkCategory
    @Environment(\.colorScheme) private var colorScheme

    private var palette: SpatialPalette {
        SpatialPalette(colorScheme: colorScheme)
    }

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
            categorySwitcherStrip
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 10)

            headerCard
                .padding(.horizontal, 20)

            if !hasScannedCategory {
                SpatialEmptyState(
                    title: viewModel.t("Belum Dipindai", "Not Scanned Yet"),
                    systemImage: category.systemImage,
                    description: category.descriptionText,
                    iconTint: palette.spatialBlue
                ) {
                    Button(viewModel.t("Scan Kategori Ini", "Scan This Category")) {
                        viewModel.rescanCategory(category)
                    }
                    .buttonStyle(SpatialPillButtonStyle(variant: .prominent, tint: palette.spatialBlue))
                    .disabled(viewModel.isScanning || viewModel.isCleaning)
                }
            } else if categoryResult.permissionDenied {
                SpatialEmptyState(
                    title: viewModel.t("Izin Akses Diperlukan", "Access Permission Required"),
                    systemImage: "lock.shield",
                    description: categoryResult.errorMessage ?? viewModel.t(
                        "Berikan izin Full Disk Access untuk membaca \(category.shortSubtitle).",
                        "Grant Full Disk Access to read \(category.shortSubtitle)."
                    ),
                    iconTint: palette.spatialOrange
                ) {
                    Button(viewModel.t("Buka Pengaturan Privasi", "Open Privacy Settings")) {
                        viewModel.openFullDiskAccessSettings()
                    }
                    .buttonStyle(SpatialPillButtonStyle(variant: .prominent, tint: palette.spatialOrange))
                }
            } else if categoryResult.items.isEmpty {
                SpatialEmptyState(
                    title: viewModel.t("Bersih!", "Clean!"),
                    systemImage: "checkmark.seal.fill",
                    description: viewModel.t("Tidak ditemukan item pada kategori \(category.title).", "No items found in \(category.title)."),
                    iconTint: palette.spatialGreen
                )
            } else {
                toolbarControls
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .padding(.bottom, 8)

                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(filteredItems) { item in
                            ScannedItemRow(
                                item: item,
                                isSelected: viewModel.isSelected(item),
                                onToggle: { viewModel.toggleSelection(for: item) },
                                onReveal: { viewModel.revealInFinder(item) },
                                onExclude: { viewModel.exclude(item: item) }
                            )
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 16)
                }
            }

            if hasScannedCategory && !categoryResult.items.isEmpty {
                footerBar
            }
        }
        .background(Color.clear)
        .onChange(of: category) { _, _ in
            viewModel.searchText = ""
        }
    }

    private var categorySwitcherStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(JunkCategory.allCases) { cat in
                    let isActive = cat == category
                    let res = viewModel.result(for: cat)
                    let scanned = viewModel.hasScanned(cat)

                    Button {
                        viewModel.selectedSection = .category(cat)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: cat.systemImage)
                                .font(.caption.weight(.semibold))
                            Text(cat.title)
                                .font(.caption.weight(isActive ? .bold : .medium))
                            if scanned && res.totalBytes > 0 {
                                Text(ByteFormatting.string(from: res.totalBytes))
                                    .font(.caption2.weight(.semibold))
                                    .monospacedDigit()
                                    .opacity(0.8)
                            }
                        }
                        .foregroundStyle(isActive ? palette.activePillInk : palette.primaryInk)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(
                            isActive ? palette.activePillFill : palette.innerSubCardFill,
                            in: Capsule(style: .continuous)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(isActive ? Color.white : palette.hairline, lineWidth: 0.8)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var headerCard: some View {
        SpatialGlassCard(cornerRadius: 22, padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(palette.spatialBlue.opacity(0.16))
                            .frame(width: 40, height: 40)
                        Image(systemName: category.systemImage)
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(palette.spatialBlue)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(category.title)
                            .font(.title3.weight(.bold))
                            .foregroundStyle(palette.primaryInk)
                        Text(category.descriptionText)
                            .font(.caption)
                            .foregroundStyle(palette.secondaryInk)
                    }

                    Spacer()

                    if hasScannedCategory {
                        Text(ByteFormatting.string(from: categoryResult.totalBytes))
                            .font(.title3.weight(.bold))
                            .foregroundStyle(palette.primaryInk)
                            .monospacedDigit()
                    }

                    Button {
                        viewModel.rescanCategory(category)
                    } label: {
                        Label(viewModel.t("Scan Kategori Ini", "Scan Category"), systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(SpatialPillButtonStyle(variant: .frosted))
                    .disabled(viewModel.isScanning || viewModel.isCleaning)
                }

                if category.requiresManualReview {
                    Label(
                        viewModel.t(
                            "Review Manual: item di kategori ini sengaja tidak dicentang otomatis agar kamu bisa memeriksa satu per satu sebelum menghapus.",
                            "Manual Review: items in this category are intentionally unchecked by default so you can inspect them one by one before deleting."
                        ),
                        systemImage: "exclamationmark.triangle.fill"
                    )
                    .font(.caption)
                    .foregroundStyle(palette.spatialOrange)
                }

                if category == .oldInstallers {
                    HStack {
                        Text(viewModel.t("Filter usia file:", "File age filter:"))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(palette.secondaryInk)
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
                }

                if category == .largeFiles {
                    HStack {
                        Text(viewModel.t("Ukuran minimum:", "Minimum size:"))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(palette.secondaryInk)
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
                }

                if category == .systemDeepClean {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 10) {
                            Label(
                                viewModel.t(
                                    "Pembersihan sistem & snapshot memerlukan password Admin / Touch ID dan bersifat permanen.",
                                    "System & snapshot cleanup requires an Admin password / Touch ID and is permanent."
                                ),
                                systemImage: "lock.shield"
                            )
                            .font(.caption)
                            .foregroundStyle(palette.spatialBlue)

                            Spacer()

                            Button {
                                viewModel.thinTimeMachineSnapshots()
                            } label: {
                                if viewModel.isThinningSnapshots {
                                    Text(viewModel.t("Menipiskan...", "Thinning..."))
                                } else {
                                    Label(viewModel.t("Tipiskan Snapshot (10 GB)", "Thin Snapshots (10 GB)"), systemImage: "clock.arrow.2.circlepath")
                                }
                            }
                            .buttonStyle(SpatialPillButtonStyle(variant: .prominent, tint: palette.spatialBlue))
                            .disabled(viewModel.isThinningSnapshots || viewModel.isScanning || viewModel.isCleaning)
                        }

                        if let statusMsg = viewModel.snapshotStatusMessage {
                            Text(statusMsg)
                                .font(.caption2)
                                .foregroundStyle(palette.secondaryInk)
                        }
                    }
                    .padding(10)
                    .background(palette.spatialBlue.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
        }
    }

    private var toolbarControls: some View {
        HStack(spacing: 10) {
            SpatialSearchField(
                placeholder: viewModel.t("Cari nama atau path...", "Search name or path..."),
                text: $viewModel.searchText
            )
            .frame(maxWidth: 260)

            Picker(viewModel.t("Urutkan", "Sort"), selection: $viewModel.sortOrder) {
                ForEach(ItemSortOrder.allCases) { order in
                    Text(order.title).tag(order)
                }
            }
            .labelsHidden()
            .frame(width: 115)

            Spacer()

            let selectedCount = viewModel.selectedItems(in: category).count
            Text(viewModel.t("\(selectedCount)/\(categoryResult.items.count) dipilih", "\(selectedCount)/\(categoryResult.items.count) selected"))
                .font(.caption.weight(.medium))
                .foregroundStyle(palette.secondaryInk)
                .monospacedDigit()

            Button(viewModel.t("Pilih Semua", "Select All")) {
                viewModel.selectAll(in: category)
            }
            .buttonStyle(SpatialPillButtonStyle(variant: .frosted))

            Button(viewModel.t("Batal Pilih", "Clear")) {
                viewModel.deselectAll(in: category)
            }
            .buttonStyle(SpatialPillButtonStyle(variant: .frosted))
        }
    }

    private var footerBar: some View {
        HStack {
            let categorySelectedBytes = viewModel.selectedBytes(in: category)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(viewModel.t("Dipilih di kategori ini", "Selected in this category")): \(ByteFormatting.string(from: categorySelectedBytes))")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(palette.primaryInk)
                    .monospacedDigit()
                if viewModel.selectedItems.count > viewModel.selectedItems(in: category).count {
                    Text("\(viewModel.t("Total semua kategori terpilih", "Total selected across categories")): \(ByteFormatting.string(from: viewModel.selectedTotalBytes))")
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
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

            Button(viewModel.t("Bersihkan Sekarang", "Clean Now")) {
                viewModel.requestCleanConfirmation()
            }
            .buttonStyle(SpatialPillButtonStyle(variant: .prominent, tint: palette.spatialGreen))
            .disabled(viewModel.selectedItems.isEmpty || viewModel.isScanning || viewModel.isCleaning)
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

private struct ScannedItemRow: View {
    let item: ScannedItem
    let isSelected: Bool
    let onToggle: () -> Void
    let onReveal: () -> Void
    let onExclude: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = SpatialPalette(colorScheme: colorScheme)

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
                    .foregroundStyle(palette.spatialBlue)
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
                        .font(.body.weight(.medium))
                        .foregroundStyle(palette.primaryInk)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if item.requiresAdminPrivilege {
                        Text("Admin")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(palette.spatialBlue.opacity(0.16), in: Capsule())
                            .foregroundStyle(palette.spatialBlue)
                    } else if item.requiresPermanentDelete {
                        Text(L10n.tr("Permanen", "Permanent"))
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(palette.spatialOrange.opacity(0.16), in: Capsule())
                            .foregroundStyle(palette.spatialOrange)
                    }
                }
                HStack(spacing: 8) {
                    Text(item.displayPath)
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if let date = item.modifiedDate {
                        Text("• \(date.formatted(date: .abbreviated, time: .omitted))")
                            .font(.caption)
                            .foregroundStyle(palette.tertiaryInk)
                    }
                }
            }

            Spacer()

            if case .timeMachineSnapshot = item.kind {
                Text("Snapshot")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(palette.secondaryInk)
            } else {
                Text(ByteFormatting.string(from: item.sizeBytes))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.primaryInk)
                    .monospacedDigit()
            }

            if case .filesystem = item.kind {
                HStack(spacing: 6) {
                    Button {
                        onReveal()
                    } label: {
                        Image(systemName: "folder")
                            .foregroundStyle(palette.secondaryInk)
                    }
                    .buttonStyle(.borderless)
                    .help(L10n.tr("Tampilkan di Finder", "Reveal in Finder"))

                    Button {
                        onExclude()
                    } label: {
                        Image(systemName: "hand.raised")
                            .foregroundStyle(palette.secondaryInk)
                    }
                    .buttonStyle(.borderless)
                    .help(L10n.tr("Kecualikan dari pembersihan", "Exclude from cleaning"))
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .spatialGlassCard(cornerRadius: 16, isSubCard: true)
    }
}

import AppKit
import NataCleanCore
import SwiftUI

struct DuplicateFinderView: View {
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

            if viewModel.isScanningDuplicates {
                VStack(spacing: 12) {
                    ProgressView()
                    Text(viewModel.duplicateScanStatus.isEmpty ? viewModel.t("Memindai file duplikat...", "Scanning duplicate files...") : viewModel.duplicateScanStatus)
                        .font(.subheadline)
                        .foregroundStyle(palette.secondaryInk)
                    Button(viewModel.t("Hentikan", "Stop")) {
                        viewModel.cancelDuplicateScan()
                    }
                    .buttonStyle(SpatialPillButtonStyle(variant: .danger))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if !viewModel.hasScannedDuplicates {
                SpatialEmptyState(
                    title: viewModel.t("Pencari File Duplikat", "Duplicate File Finder"),
                    systemImage: "doc.on.doc",
                    description: viewModel.duplicateCustomDirectory.map {
                        viewModel.t(
                            "Membandingkan ukuran dan hash SHA-256 di folder \($0.lastPathComponent) untuk menemukan file kembar dengan aman.",
                            "Comparing sizes and SHA-256 hashes in \($0.lastPathComponent) to safely find identical files."
                        )
                    } ?? viewModel.t(
                        "Membandingkan ukuran dan hash SHA-256 di Downloads, Desktop, Documents, dan Movies untuk menemukan file kembar dengan aman.",
                        "Comparing sizes and SHA-256 hashes across Downloads, Desktop, Documents, and Movies to safely find identical files."
                    ),
                    iconTint: palette.spatialBlue
                ) {
                    Button(viewModel.t("Scan Duplikat Sekarang", "Scan Duplicates Now")) {
                        viewModel.scanDuplicates()
                    }
                    .buttonStyle(SpatialPillButtonStyle(variant: .prominent, tint: palette.spatialBlue))
                }
            } else if viewModel.duplicateGroups.isEmpty {
                SpatialEmptyState(
                    title: viewModel.t("Tidak Ada File Duplikat", "No Duplicate Files Found"),
                    systemImage: "checkmark.seal.fill",
                    description: viewModel.t(
                        "Tidak ditemukan file kembar berukuran \(viewModel.duplicateMinSizeFilter.title) di lokasi terpilih.",
                        "No duplicate files sized \(viewModel.duplicateMinSizeFilter.title) were found in the selected location."
                    ),
                    iconTint: palette.spatialGreen
                )
            } else {
                toolbarBar
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .padding(.bottom, 8)

                if let notice = viewModel.duplicateSelectionNotice {
                    HStack(spacing: 8) {
                        Image(systemName: "info.circle.fill")
                            .foregroundStyle(palette.spatialOrange)
                        Text(notice)
                            .font(.caption)
                            .foregroundStyle(palette.primaryInk)
                        Spacer()
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(palette.spatialOrange.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .padding(.horizontal, 20)
                    .padding(.bottom, 8)
                }

                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(viewModel.duplicateGroups) { group in
                            SpatialGlassCard(cornerRadius: 20, padding: 14) {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Text(viewModel.t(
                                            "\(group.files.count) salinan identik • \(ByteFormatting.string(from: group.fileSizeBytes)) per file",
                                            "\(group.files.count) identical copies • \(ByteFormatting.string(from: group.fileSizeBytes)) each"
                                        ))
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(palette.primaryInk)
                                        Spacer()
                                        Text("\(viewModel.t("Terbuang", "Wasted")): \(ByteFormatting.string(from: group.wastedBytes))")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(palette.spatialOrange)
                                            .monospacedDigit()
                                    }

                                    ForEach(Array(group.files.enumerated()), id: \.element.id) { index, file in
                                        duplicateFileRow(file, index: index, in: group)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 16)
                }

                footerBar
            }
        }
        .background(Color.clear)
        .alert(viewModel.t("Hapus File Duplikat?", "Remove Duplicate Files?"), isPresented: $viewModel.showingDuplicateDeleteConfirmation) {
            Button(viewModel.t("Batal", "Cancel"), role: .cancel) {}
            Button(
                viewModel.deletionMode == .permanent
                    ? viewModel.t("Hapus Permanen", "Delete Permanently")
                    : viewModel.t("Pindahkan ke Trash", "Move to Trash"),
                role: .destructive
            ) {
                viewModel.performDuplicateDelete()
            }
        } message: {
            Text(viewModel.t(
                "\(viewModel.selectedDuplicateFiles.count) file duplikat (\(ByteFormatting.string(from: viewModel.selectedDuplicateBytes))) akan dihapus. Minimal 1 salinan di setiap grup tetap aman.",
                "\(viewModel.selectedDuplicateFiles.count) duplicate files (\(ByteFormatting.string(from: viewModel.selectedDuplicateBytes))) will be removed. At least 1 copy in every group stays safe."
            ))
        }
    }

    private var headerCard: some View {
        SpatialGlassCard(cornerRadius: 22, padding: 16) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Label(viewModel.t("File Duplikat", "Duplicate Files"), systemImage: "doc.on.doc")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(palette.primaryInk)
                    HStack(spacing: 6) {
                        Text(viewModel.t("Lokasi:", "Location:"))
                            .font(.caption)
                            .foregroundStyle(palette.secondaryInk)
                        if let customDir = viewModel.duplicateCustomDirectory {
                            HStack(spacing: 4) {
                                Text(customDir.lastPathComponent)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(palette.primaryInk)
                                Button {
                                    viewModel.setDuplicateCustomDirectory(nil)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.caption2)
                                        .foregroundStyle(palette.secondaryInk)
                                }
                                .buttonStyle(.borderless)
                                .help(viewModel.t("Kembali ke folder pengguna default", "Reset to default user folders"))
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(palette.spatialBlue.opacity(0.16), in: Capsule())
                        } else {
                            Text("Downloads, Desktop, Documents & Movies")
                                .font(.caption)
                                .foregroundStyle(palette.secondaryInk)
                        }
                    }
                }

                Spacer()

                Button {
                    chooseCustomFolder()
                } label: {
                    Label("Folder...", systemImage: "folder.badge.plus")
                }
                .buttonStyle(SpatialPillButtonStyle(variant: .frosted))
                .disabled(viewModel.isScanningDuplicates || viewModel.isCleaning)

                Picker(viewModel.t("Ukuran Min:", "Min Size:"), selection: $viewModel.duplicateMinSizeFilter) {
                    ForEach(DuplicateMinSizeFilter.allCases) { filter in
                        Text(filter.title).tag(filter)
                    }
                }
                .frame(width: 150)

                Button {
                    viewModel.scanDuplicates()
                } label: {
                    Label(
                        viewModel.hasScannedDuplicates
                            ? viewModel.t("Scan Ulang", "Rescan")
                            : viewModel.t("Scan Duplikat", "Scan Duplicates"),
                        systemImage: "magnifyingglass"
                    )
                }
                .buttonStyle(SpatialPillButtonStyle(variant: .prominent, tint: palette.spatialBlue))
                .disabled(viewModel.isScanningDuplicates || viewModel.isCleaning)
            }
        }
    }

    private var toolbarBar: some View {
        HStack(spacing: 8) {
            Text(viewModel.t(
                "\(viewModel.duplicateGroups.count) grup • Potensi hemat \(ByteFormatting.string(from: viewModel.totalDuplicateWastedBytes))",
                "\(viewModel.duplicateGroups.count) groups • Potential savings \(ByteFormatting.string(from: viewModel.totalDuplicateWastedBytes))"
            ))
            .font(.caption.weight(.medium))
            .foregroundStyle(palette.secondaryInk)
            .monospacedDigit()

            Spacer()

            Button(viewModel.t("Simpan Terlama", "Keep Oldest")) {
                viewModel.selectSmartDuplicates(keepNewest: false)
            }
            .buttonStyle(SpatialPillButtonStyle(variant: .frosted))

            Button(viewModel.t("Simpan Terbaru", "Keep Newest")) {
                viewModel.selectSmartDuplicates(keepNewest: true)
            }
            .buttonStyle(SpatialPillButtonStyle(variant: .frosted))

            Button(viewModel.t("Batal Pilih Semua", "Clear All")) {
                viewModel.clearDuplicateSelection()
            }
            .buttonStyle(SpatialPillButtonStyle(variant: .frosted))
        }
    }

    private func duplicateFileRow(_ file: DuplicateFileEntry, index: Int, in group: DuplicateGroup) -> some View {
        let isSelected = viewModel.selectedDuplicateFileIDs.contains(file.id)
        let isKept = !isSelected && (index == 0 || group.files.filter { !viewModel.selectedDuplicateFileIDs.contains($0.id) }.count == 1)

        return HStack(spacing: 10) {
            Toggle("", isOn: Binding(
                get: { isSelected },
                set: { _ in viewModel.toggleDuplicateFile(file, in: group) }
            ))
            .toggleStyle(.checkbox)
            .labelsHidden()

            Image(nsImage: NSWorkspace.shared.icon(forFile: file.url.path))
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 22, height: 22)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(file.name)
                        .font(.body)
                        .foregroundStyle(palette.primaryInk)
                        .lineLimit(1)
                    if isKept {
                        Text(index == 0 ? viewModel.t("Asli", "Original") : viewModel.t("Disimpan", "Kept"))
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(palette.spatialGreen.opacity(0.18), in: Capsule())
                            .foregroundStyle(palette.spatialGreen)
                    }
                }
                Text(file.displayPath)
                    .font(.caption)
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer()

            if let modified = file.modifiedDate {
                Text(modified.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(palette.secondaryInk)
            }

            Button {
                viewModel.revealURLInFinder(file.url)
            } label: {
                Image(systemName: "folder")
                    .foregroundStyle(palette.secondaryInk)
            }
            .buttonStyle(.borderless)
            .help(viewModel.t("Tampilkan di Finder", "Reveal in Finder"))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .spatialGlassCard(cornerRadius: 14, isSubCard: true)
    }

    private var footerBar: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(viewModel.t("Terpilih", "Selected")): \(ByteFormatting.string(from: viewModel.selectedDuplicateBytes))")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(palette.primaryInk)
                    .monospacedDigit()
                Text(viewModel.t(
                    "\(viewModel.selectedDuplicateFiles.count) file duplikat akan dibersihkan",
                    "\(viewModel.selectedDuplicateFiles.count) duplicate files will be cleaned"
                ))
                .font(.caption)
                .foregroundStyle(palette.secondaryInk)
            }

            Spacer()

            Picker("Mode:", selection: $viewModel.deletionMode) {
                ForEach(DeletionMode.allCases) { mode in
                    Text(mode.shortTitle).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .frame(width: 190)

            Button(viewModel.t("Hapus Duplikat", "Remove Duplicates")) {
                viewModel.showingDuplicateDeleteConfirmation = true
            }
            .buttonStyle(SpatialPillButtonStyle(variant: .prominent, tint: palette.spatialOrange))
            .disabled(viewModel.selectedDuplicateFiles.isEmpty || viewModel.isCleaning || viewModel.isScanningDuplicates)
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

    private func chooseCustomFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = viewModel.t("Scan Folder Ini", "Scan This Folder")
        panel.message = viewModel.t("Pilih folder yang ingin dipindai untuk file duplikat.", "Choose a folder to scan for duplicate files.")
        if panel.runModal() == .OK, let url = panel.url {
            viewModel.setDuplicateCustomDirectory(url)
        }
    }
}

import AppKit
import NataCleanCore
import SwiftUI

struct DuplicateFinderView: View {
    @Bindable var viewModel: AppViewModel

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider()

            if viewModel.isScanningDuplicates {
                VStack(spacing: 12) {
                    ProgressView()
                    Text(viewModel.duplicateScanStatus.isEmpty ? "Memindai file duplikat..." : viewModel.duplicateScanStatus)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if !viewModel.hasScannedDuplicates {
                ContentUnavailableView {
                    Label("Pencari File Duplikat", systemImage: "doc.on.doc")
                } description: {
                    Text("Membandingkan ukuran dan hash SHA-256 di Downloads, Desktop, Documents, dan Movies untuk menemukan file kembar dengan aman.")
                } actions: {
                    Button("Scan Duplikat Sekarang") {
                        viewModel.scanDuplicates()
                    }
                    .buttonStyle(.borderedProminent)
                }
            } else if viewModel.duplicateGroups.isEmpty {
                ContentUnavailableView {
                    Label("Tidak Ada File Duplikat", systemImage: "checkmark.seal.fill")
                } description: {
                    Text("Tidak ditemukan file kembar berukuran \(viewModel.duplicateMinSizeFilter.title) di folder pengguna.")
                }
            } else {
                toolbarBar
                Divider()
                if let notice = viewModel.duplicateSelectionNotice {
                    HStack(spacing: 8) {
                        Image(systemName: "info.circle.fill")
                            .foregroundStyle(.orange)
                        Text(notice)
                            .font(.caption)
                        Spacer()
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 6)
                    .background(Color.orange.opacity(0.1))
                }
                List {
                    ForEach(viewModel.duplicateGroups) { group in
                        Section {
                            ForEach(Array(group.files.enumerated()), id: \.element.id) { index, file in
                                duplicateFileRow(file, index: index, in: group)
                            }
                        } header: {
                            HStack {
                                Text("\(group.files.count) salinan identik • \(ByteFormatting.string(from: group.fileSizeBytes)) per file")
                                    .font(.caption.weight(.semibold))
                                Spacer()
                                Text("Terbuang: \(ByteFormatting.string(from: group.wastedBytes))")
                                    .font(.caption)
                                    .foregroundStyle(.orange)
                                    .monospacedDigit()
                            }
                        }
                    }
                }
                .listStyle(.inset)

                Divider()
                footerBar
            }
        }
        .alert("Hapus File Duplikat?", isPresented: $viewModel.showingDuplicateDeleteConfirmation) {
            Button("Batal", role: .cancel) {}
            Button(viewModel.deletionMode == .permanent ? "Hapus Permanen" : "Pindahkan ke Trash", role: .destructive) {
                viewModel.performDuplicateDelete()
            }
        } message: {
            Text("\(viewModel.selectedDuplicateFiles.count) file duplikat (\(ByteFormatting.string(from: viewModel.selectedDuplicateBytes))) akan dihapus. Minimal 1 salinan di setiap grup tetap aman.")
        }
    }

    private var headerBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Label("File Duplikat", systemImage: "doc.on.doc")
                    .font(.title2.weight(.bold))
                Text("Hapus salinan kembar tanpa menghapus file asli menggunakan verifikasi hash SHA-256.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Picker("Ukuran Min:", selection: $viewModel.duplicateMinSizeFilter) {
                ForEach(DuplicateMinSizeFilter.allCases) { filter in
                    Text(filter.title).tag(filter)
                }
            }
            .frame(width: 170)

            Button {
                viewModel.scanDuplicates()
            } label: {
                Label(viewModel.hasScannedDuplicates ? "Scan Ulang" : "Scan Duplikat", systemImage: "magnifyingglass")
            }
            .buttonStyle(.borderedProminent)
            .disabled(viewModel.isScanningDuplicates || viewModel.isCleaning)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    private var toolbarBar: some View {
        HStack(spacing: 12) {
            Text("\(viewModel.duplicateGroups.count) grup • Potensi hemat \(ByteFormatting.string(from: viewModel.totalDuplicateWastedBytes))")
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()

            Spacer()

            Button("Pilih Salinan (Simpan Asli)") {
                viewModel.selectSmartDuplicates(keepNewest: false)
            }
            .controlSize(.small)

            Button("Batal Pilih Semua") {
                viewModel.clearDuplicateSelection()
            }
            .controlSize(.small)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
    }

    private func duplicateFileRow(_ file: DuplicateFileEntry, index: Int, in group: DuplicateGroup) -> some View {
        let isSelected = viewModel.selectedDuplicateFileIDs.contains(file.id)
        let isKeptOriginal = !isSelected && (index == 0 || group.files.filter { !viewModel.selectedDuplicateFileIDs.contains($0.id) }.count == 1)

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
                        .lineLimit(1)
                    if isKeptOriginal {
                        Text("Asli")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Color.green.opacity(0.16), in: Capsule())
                            .foregroundStyle(.green)
                    }
                }
                Text(file.displayPath)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer()

            if let modified = file.modifiedDate {
                Text(modified.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Button {
                viewModel.revealURLInFinder(file.url)
            } label: {
                Image(systemName: "folder")
            }
            .buttonStyle(.borderless)
            .help("Tampilkan di Finder")
        }
        .padding(.vertical, 2)
    }

    private var footerBar: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Terpilih: \(ByteFormatting.string(from: viewModel.selectedDuplicateBytes))")
                    .font(.headline)
                    .monospacedDigit()
                Text("\(viewModel.selectedDuplicateFiles.count) file duplikat akan dibersihkan")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Picker("Mode:", selection: $viewModel.deletionMode) {
                ForEach(DeletionMode.allCases) { mode in
                    Text(mode.shortTitle).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .frame(width: 190)

            Button("Hapus Duplikat") {
                viewModel.showingDuplicateDeleteConfirmation = true
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)
            .disabled(viewModel.selectedDuplicateFiles.isEmpty || viewModel.isCleaning || viewModel.isScanningDuplicates)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.bar)
    }
}

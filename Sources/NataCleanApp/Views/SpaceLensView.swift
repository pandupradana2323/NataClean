import AppKit
import NataCleanCore
import SwiftUI

struct SpaceLensView: View {
    @Bindable var viewModel: AppViewModel

    private var snapshot: SpaceLensDirectorySnapshot? {
        viewModel.spaceLensSnapshot
    }

    private var maxEntryBytes: Int64 {
        max(1, snapshot?.entries.first?.sizeBytes ?? 1)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider()
            breadcrumbBar
            Divider()

            if let error = viewModel.spaceLensError {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text(error)
                        .font(.caption)
                    Spacer()
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .background(Color.orange.opacity(0.1))
            }

            if viewModel.isScanningSpaceLens {
                VStack(spacing: 12) {
                    ProgressView()
                    Text(viewModel.spaceLensStatus.isEmpty ? "Memindai ukuran folder..." : viewModel.spaceLensStatus)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let snapshot, !snapshot.entries.isEmpty {
                List(snapshot.entries) { entry in
                    entryRow(entry, totalFolderBytes: max(1, snapshot.totalBytes))
                }
                .listStyle(.inset)
            } else {
                ContentUnavailableView {
                    Label("Folder Kosong", systemImage: "externaldrive.badge.checkmark")
                } description: {
                    Text("Tidak ditemukan file atau subfolder terlihat di lokasi ini.")
                } actions: {
                    Button("Scan Folder Ini") {
                        viewModel.scanSpaceLens(at: viewModel.spaceLensCurrentURL)
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .onAppear {
            if viewModel.spaceLensSnapshot == nil && !viewModel.isScanningSpaceLens {
                viewModel.scanSpaceLens(at: viewModel.spaceLensCurrentURL)
            }
        }
        .alert(
            "Pindahkan ke Trash?",
            isPresented: Binding(
                get: { viewModel.spaceLensPendingTrashEntry != nil },
                set: { if !$0 { viewModel.spaceLensPendingTrashEntry = nil } }
            ),
            presenting: viewModel.spaceLensPendingTrashEntry
        ) { entry in
            Button("Batal", role: .cancel) {
                viewModel.spaceLensPendingTrashEntry = nil
            }
            Button("Pindahkan ke Trash", role: .destructive) {
                viewModel.confirmTrashSpaceLensEntry(entry)
            }
        } message: { entry in
            Text("\"\(entry.name)\" (\(ByteFormatting.string(from: entry.sizeBytes))) akan dipindahkan ke Trash.")
        }
    }

    private var headerBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Label("Space Lens (Peta Ruang Penyimpanan)", systemImage: "chart.bar.doc.horizontal")
                    .font(.title2.weight(.bold))
                Text("Telusuri folder dan file terbesar di direktori pengguna untuk menemukan pemakan storage tersembunyi.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if let snapshot {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(ByteFormatting.string(from: snapshot.totalBytes))
                        .font(.title3.weight(.semibold))
                        .monospacedDigit()
                    Text("\(snapshot.entries.count) item")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Button {
                viewModel.scanSpaceLens(at: viewModel.spaceLensCurrentURL)
            } label: {
                Label("Scan Ulang", systemImage: "arrow.clockwise")
            }
            .controlSize(.small)
            .disabled(viewModel.isScanningSpaceLens)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    private var breadcrumbBar: some View {
        HStack(spacing: 8) {
            Button {
                viewModel.spaceLensGoUp()
            } label: {
                Label("Naik", systemImage: "chevron.left")
            }
            .controlSize(.small)
            .disabled(viewModel.spaceLensBreadcrumbs().count <= 1 || viewModel.isScanningSpaceLens)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    let crumbs = viewModel.spaceLensBreadcrumbs()
                    ForEach(Array(crumbs.enumerated()), id: \.offset) { index, url in
                        if index > 0 {
                            Image(systemName: "chevron.right")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                        Button(index == 0 ? "Home (~)" : url.lastPathComponent) {
                            viewModel.scanSpaceLens(at: url)
                        }
                        .buttonStyle(.borderless)
                        .font(.caption.weight(index == crumbs.count - 1 ? .semibold : .regular))
                    }
                }
            }

            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.6))
    }

    private func entryRow(_ entry: SpaceLensEntry, totalFolderBytes: Int64) -> some View {
        let fractionOfMax = min(1.0, max(0.02, Double(entry.sizeBytes) / Double(maxEntryBytes)))
        let percentOfTotal = Double(entry.sizeBytes) * 100.0 / Double(totalFolderBytes)

        return HStack(spacing: 12) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: entry.url.path))
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 24, height: 24)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(entry.name)
                        .font(.body.weight(.medium))
                        .lineLimit(1)
                    if !entry.canDeleteSafely {
                        Text("Dilindungi")
                            .font(.caption2)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Color.secondary.opacity(0.14), in: Capsule())
                            .foregroundStyle(.secondary)
                    }
                }

                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Color.secondary.opacity(0.14))
                        RoundedRectangle(cornerRadius: 3)
                            .fill(entry.isDirectory ? Color.accentColor : Color.teal)
                            .frame(width: max(4, proxy.size.width * fractionOfMax))
                    }
                }
                .frame(height: 6)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text(ByteFormatting.string(from: entry.sizeBytes))
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
                Text(String(format: "%.1f%%", percentOfTotal))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .frame(width: 90, alignment: .trailing)

            HStack(spacing: 6) {
                Button {
                    viewModel.revealURLInFinder(entry.url)
                } label: {
                    Image(systemName: "folder")
                }
                .buttonStyle(.borderless)
                .help("Tampilkan di Finder")

                if entry.canDeleteSafely {
                    Button(role: .destructive) {
                        viewModel.spaceLensPendingTrashEntry = entry
                    } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.borderless)
                    .help("Pindahkan ke Trash")
                }

                if entry.isDirectory {
                    Button {
                        viewModel.scanSpaceLens(at: entry.url)
                    } label: {
                        Image(systemName: "chevron.right.circle")
                    }
                    .buttonStyle(.borderless)
                    .help("Buka folder")
                }
            }
            .frame(width: 76, alignment: .trailing)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            if entry.isDirectory {
                viewModel.scanSpaceLens(at: entry.url)
            }
        }
    }
}

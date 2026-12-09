import AppKit
import NataCleanCore
import SwiftUI

struct SpaceLensView: View {
    @Bindable var viewModel: AppViewModel

    private static let treemapPalette: [Color] = [
        Color(red: 0.14, green: 0.54, blue: 0.88),
        Color(red: 0.08, green: 0.66, blue: 0.64),
        Color(red: 0.36, green: 0.42, blue: 0.88),
        Color(red: 0.56, green: 0.36, blue: 0.86),
        Color(red: 0.86, green: 0.48, blue: 0.18),
        Color(red: 0.82, green: 0.30, blue: 0.52),
        Color(red: 0.18, green: 0.66, blue: 0.44),
        Color(red: 0.16, green: 0.64, blue: 0.82)
    ]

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
                VStack(spacing: 0) {
                    if viewModel.spaceLensShowTreemap {
                        treemapSection(snapshot)
                        Divider()
                    }

                    List(snapshot.entries) { entry in
                        entryRow(entry, totalFolderBytes: max(1, snapshot.totalBytes))
                    }
                    .listStyle(.inset)
                }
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
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Label("Space Lens (Peta Visual Storage)", systemImage: "chart.bar.doc.horizontal")
                    .font(.title2.weight(.bold))
                Text("Klik kotak pada peta visual atau folder di daftar untuk menelusuri pemakan storage terbesar.")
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

            Toggle(isOn: $viewModel.spaceLensShowTreemap) {
                Label("Peta Visual", systemImage: "square.grid.2x2")
            }
            .toggleStyle(.button)
            .controlSize(.small)

            Button {
                chooseCustomFolder()
            } label: {
                Label("Pilih Folder...", systemImage: "folder.badge.plus")
            }
            .controlSize(.small)
            .disabled(viewModel.isScanningSpaceLens)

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
                        Button(index == 0 && url == FileManager.default.homeDirectoryForCurrentUser ? "Home (~)" : (url.path == "/" ? "/" : url.lastPathComponent)) {
                            viewModel.scanSpaceLens(at: url)
                        }
                        .buttonStyle(.borderless)
                        .font(.caption.weight(index == crumbs.count - 1 ? .semibold : .regular))
                    }
                }
            }

            Spacer()

            HStack(spacing: 6) {
                quickJumpButton("Home", url: FileManager.default.homeDirectoryForCurrentUser)
                quickJumpButton("Downloads", url: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads"))
                quickJumpButton("Documents", url: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Documents"))
                quickJumpButton("Library", url: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library"))
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.6))
    }

    private func quickJumpButton(_ title: String, url: URL) -> some View {
        Button(title) {
            viewModel.scanSpaceLens(at: url)
        }
        .buttonStyle(.bordered)
        .controlSize(.mini)
        .disabled(viewModel.isScanningSpaceLens)
    }

    private func treemapSection(_ snapshot: SpaceLensDirectorySnapshot) -> some View {
        GeometryReader { proxy in
            let w = Double(max(10, proxy.size.width))
            let h = Double(max(10, proxy.size.height))
            let tiles = SpaceLensTreemapLayout.computeTiles(entries: snapshot.entries, width: w, height: h)

            ZStack(alignment: .topLeading) {
                ForEach(tiles) { tile in
                    treemapTileView(tile)
                        .frame(width: max(2, tile.width - 3), height: max(2, tile.height - 3))
                        .offset(x: tile.x + 1.5, y: tile.y + 1.5)
                }
            }
        }
        .frame(height: 210)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.45))
    }

    private func treemapTileView(_ tile: SpaceLensTreemapTile) -> some View {
        let baseColor = Self.treemapPalette[tile.colorIndex % Self.treemapPalette.count]
        let showFullLabels = tile.width >= 78 && tile.height >= 42
        let showCompactLabel = !showFullLabels && tile.width >= 48 && tile.height >= 24

        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [baseColor.opacity(0.92), baseColor.opacity(0.74)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .stroke(Color.white.opacity(0.22), lineWidth: 1)
                )

            if showFullLabels {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Image(systemName: tile.entry.isDirectory ? "folder.fill" : "doc.fill")
                            .font(.caption2)
                        Text(tile.entry.name)
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    Text(ByteFormatting.string(from: tile.entry.sizeBytes))
                        .font(.caption2.weight(.medium))
                        .opacity(0.9)
                        .monospacedDigit()
                }
                .foregroundStyle(.white)
                .padding(7)
            } else if showCompactLabel {
                Text(tile.entry.name)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .padding(4)
            }
        }
        .help("\(tile.entry.name) — \(ByteFormatting.string(from: tile.entry.sizeBytes))")
        .contentShape(Rectangle())
        .onTapGesture {
            if tile.entry.isDirectory {
                viewModel.scanSpaceLens(at: tile.entry.url)
            } else {
                viewModel.revealURLInFinder(tile.entry.url)
            }
        }
        .contextMenu {
            if tile.entry.isDirectory {
                Button("Buka Folder Ini") {
                    viewModel.scanSpaceLens(at: tile.entry.url)
                }
            }
            Button("Tampilkan di Finder") {
                viewModel.revealURLInFinder(tile.entry.url)
            }
            if tile.entry.canDeleteSafely {
                Divider()
                Button("Pindahkan ke Trash", role: .destructive) {
                    viewModel.spaceLensPendingTrashEntry = tile.entry
                }
            }
        }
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

    private func chooseCustomFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Pilih"
        panel.message = "Pilih folder yang ingin dianalisis di Space Lens."
        if panel.runModal() == .OK, let url = panel.url {
            viewModel.scanSpaceLens(at: url)
        }
    }
}

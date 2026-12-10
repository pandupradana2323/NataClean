import AppKit
import NataCleanCore
import SwiftUI

struct SpaceLensView: View {
    @Bindable var viewModel: AppViewModel
    @Environment(\.colorScheme) private var colorScheme

    private var palette: SpatialPalette {
        SpatialPalette(colorScheme: colorScheme)
    }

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
        VStack(spacing: 12) {
            headerCard
                .padding(.horizontal, 20)
                .padding(.top, 20)

            breadcrumbBar
                .padding(.horizontal, 20)

            if let error = viewModel.spaceLensError {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(palette.spatialOrange)
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(palette.primaryInk)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(palette.spatialOrange.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .padding(.horizontal, 20)
            }

            if viewModel.isScanningSpaceLens {
                VStack(spacing: 12) {
                    ProgressView()
                    Text(viewModel.spaceLensStatus.isEmpty ? viewModel.t("Memindai ukuran folder...", "Scanning folder sizes...") : viewModel.spaceLensStatus)
                        .font(.subheadline)
                        .foregroundStyle(palette.secondaryInk)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let snapshot, !snapshot.entries.isEmpty {
                VStack(spacing: 12) {
                    if viewModel.spaceLensShowTreemap {
                        treemapSection(snapshot)
                            .padding(.horizontal, 20)
                    }

                    ScrollView {
                        LazyVStack(spacing: 8) {
                            ForEach(snapshot.entries) { entry in
                                entryRow(entry, totalFolderBytes: max(1, snapshot.totalBytes))
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.bottom, 20)
                    }
                }
            } else {
                SpatialEmptyState(
                    title: viewModel.t("Folder Kosong", "Empty Folder"),
                    systemImage: "externaldrive.badge.checkmark",
                    description: viewModel.t("Tidak ditemukan file atau subfolder terlihat di lokasi ini.", "No visible files or subfolders found here."),
                    iconTint: palette.spatialCyan
                ) {
                    Button(viewModel.t("Scan Folder Ini", "Scan This Folder")) {
                        viewModel.scanSpaceLens(at: viewModel.spaceLensCurrentURL)
                    }
                    .buttonStyle(SpatialPillButtonStyle(variant: .prominent, tint: palette.spatialBlue))
                }
            }
        }
        .background(Color.clear)
        .onAppear {
            if viewModel.spaceLensSnapshot == nil && !viewModel.isScanningSpaceLens {
                viewModel.scanSpaceLens(at: viewModel.spaceLensCurrentURL)
            }
        }
        .alert(
            viewModel.t("Pindahkan ke Trash?", "Move to Trash?"),
            isPresented: Binding(
                get: { viewModel.spaceLensPendingTrashEntry != nil },
                set: { if !$0 { viewModel.spaceLensPendingTrashEntry = nil } }
            ),
            presenting: viewModel.spaceLensPendingTrashEntry
        ) { entry in
            Button(viewModel.t("Batal", "Cancel"), role: .cancel) {
                viewModel.spaceLensPendingTrashEntry = nil
            }
            Button(viewModel.t("Pindahkan ke Trash", "Move to Trash"), role: .destructive) {
                viewModel.confirmTrashSpaceLensEntry(entry)
            }
        } message: { entry in
            Text(viewModel.t(
                "\"\(entry.name)\" (\(ByteFormatting.string(from: entry.sizeBytes))) akan dipindahkan ke Trash.",
                "\"\(entry.name)\" (\(ByteFormatting.string(from: entry.sizeBytes))) will be moved to Trash."
            ))
        }
    }

    private var headerCard: some View {
        SpatialGlassCard(cornerRadius: 22, padding: 16) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Label(viewModel.t("Space Lens (Peta Visual Storage)", "Space Lens (Visual Storage Map)"), systemImage: "chart.bar.doc.horizontal")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(palette.primaryInk)
                    Text(viewModel.t(
                        "Klik kotak pada peta visual atau folder di daftar untuk menelusuri pemakan storage terbesar.",
                        "Click a treemap tile or folder in the list to drill down into the largest storage consumers."
                    ))
                    .font(.caption)
                    .foregroundStyle(palette.secondaryInk)
                }

                Spacer()

                if let snapshot {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(ByteFormatting.string(from: snapshot.totalBytes))
                            .font(.title3.weight(.bold))
                            .foregroundStyle(palette.primaryInk)
                            .monospacedDigit()
                        Text("\(snapshot.entries.count) item")
                            .font(.caption)
                            .foregroundStyle(palette.secondaryInk)
                    }
                    .padding(.trailing, 4)
                }

                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        viewModel.spaceLensShowTreemap.toggle()
                    }
                } label: {
                    Label(viewModel.t("Peta Visual", "Visual Map"), systemImage: "square.grid.2x2")
                }
                .buttonStyle(SpatialPillButtonStyle(variant: viewModel.spaceLensShowTreemap ? .solidWhite : .frosted))

                Button {
                    chooseCustomFolder()
                } label: {
                    Label(viewModel.t("Folder...", "Folder..."), systemImage: "folder.badge.plus")
                }
                .buttonStyle(SpatialPillButtonStyle(variant: .frosted))
                .disabled(viewModel.isScanningSpaceLens)

                Button {
                    viewModel.scanSpaceLens(at: viewModel.spaceLensCurrentURL)
                } label: {
                    Label(viewModel.t("Scan Ulang", "Rescan"), systemImage: "arrow.clockwise")
                }
                .buttonStyle(SpatialPillButtonStyle(variant: .prominent, tint: palette.spatialBlue))
                .disabled(viewModel.isScanningSpaceLens)
            }
        }
    }

    private var breadcrumbBar: some View {
        HStack(spacing: 10) {
            Button {
                viewModel.spaceLensGoUp()
            } label: {
                Label(viewModel.t("Naik", "Up"), systemImage: "chevron.left")
            }
            .buttonStyle(SpatialPillButtonStyle(variant: .frosted))
            .disabled(viewModel.spaceLensBreadcrumbs().count <= 1 || viewModel.isScanningSpaceLens)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    let crumbs = viewModel.spaceLensBreadcrumbs()
                    ForEach(Array(crumbs.enumerated()), id: \.offset) { index, url in
                        if index > 0 {
                            Image(systemName: "chevron.right")
                                .font(.caption2)
                                .foregroundStyle(palette.tertiaryInk)
                        }
                        Button(index == 0 && url == FileManager.default.homeDirectoryForCurrentUser ? "Home (~)" : (url.path == "/" ? "/" : url.lastPathComponent)) {
                            viewModel.scanSpaceLens(at: url)
                        }
                        .buttonStyle(.borderless)
                        .font(.caption.weight(index == crumbs.count - 1 ? .bold : .regular))
                        .foregroundStyle(index == crumbs.count - 1 ? palette.primaryInk : palette.secondaryInk)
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
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .spatialGlassCard(cornerRadius: 16, isSubCard: true)
    }

    private func quickJumpButton(_ title: String, url: URL) -> some View {
        Button(title) {
            viewModel.scanSpaceLens(at: url)
        }
        .buttonStyle(.plain)
        .font(.caption2.weight(.semibold))
        .foregroundStyle(palette.primaryInk)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(palette.innerCardFill, in: Capsule())
        .overlay(Capsule().strokeBorder(palette.hairline, lineWidth: 0.7))
        .disabled(viewModel.isScanningSpaceLens)
    }

    private func treemapSection(_ snapshot: SpaceLensDirectorySnapshot) -> some View {
        SpatialGlassCard(cornerRadius: 20, padding: 10) {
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
            .frame(height: 200)
        }
    }

    private func treemapTileView(_ tile: SpaceLensTreemapTile) -> some View {
        let baseColor = Self.treemapPalette[tile.colorIndex % Self.treemapPalette.count]
        let showFullLabels = tile.width >= 78 && tile.height >= 42
        let showCompactLabel = !showFullLabels && tile.width >= 48 && tile.height >= 24

        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [baseColor.opacity(0.92), baseColor.opacity(0.76)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(Color.white.opacity(0.28), lineWidth: 1)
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
                Button(viewModel.t("Buka Folder Ini", "Open Folder")) {
                    viewModel.scanSpaceLens(at: tile.entry.url)
                }
            }
            Button(viewModel.t("Tampilkan di Finder", "Reveal in Finder")) {
                viewModel.revealURLInFinder(tile.entry.url)
            }
            if tile.entry.canDeleteSafely {
                Divider()
                Button(viewModel.t("Pindahkan ke Trash", "Move to Trash"), role: .destructive) {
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
                        .foregroundStyle(palette.primaryInk)
                        .lineLimit(1)
                    if !entry.canDeleteSafely {
                        Text(viewModel.t("Dilindungi", "Protected"))
                            .font(.caption2)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(palette.subtleWellFill, in: Capsule())
                            .foregroundStyle(palette.secondaryInk)
                    }
                }

                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(palette.subtleWellFill)
                        Capsule()
                            .fill(entry.isDirectory ? palette.spatialBlue : palette.spatialCyan)
                            .frame(width: max(4, proxy.size.width * fractionOfMax))
                    }
                }
                .frame(height: 6)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text(ByteFormatting.string(from: entry.sizeBytes))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.primaryInk)
                    .monospacedDigit()
                Text(String(format: "%.1f%%", percentOfTotal))
                    .font(.caption2)
                    .foregroundStyle(palette.secondaryInk)
                    .monospacedDigit()
            }
            .frame(width: 90, alignment: .trailing)

            HStack(spacing: 6) {
                Button {
                    viewModel.revealURLInFinder(entry.url)
                } label: {
                    Image(systemName: "folder")
                        .foregroundStyle(palette.secondaryInk)
                }
                .buttonStyle(.borderless)
                .help(viewModel.t("Tampilkan di Finder", "Reveal in Finder"))

                if entry.canDeleteSafely {
                    Button(role: .destructive) {
                        viewModel.spaceLensPendingTrashEntry = entry
                    } label: {
                        Image(systemName: "trash")
                            .foregroundStyle(palette.spatialRed)
                    }
                    .buttonStyle(.borderless)
                    .help(viewModel.t("Pindahkan ke Trash", "Move to Trash"))
                }

                if entry.isDirectory {
                    Button {
                        viewModel.scanSpaceLens(at: entry.url)
                    } label: {
                        Image(systemName: "chevron.right.circle")
                            .foregroundStyle(palette.spatialBlue)
                    }
                    .buttonStyle(.borderless)
                    .help(viewModel.t("Buka folder", "Open folder"))
                }
            }
            .frame(width: 78, alignment: .trailing)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .spatialGlassCard(cornerRadius: 16, isSubCard: true)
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
        panel.prompt = viewModel.t("Pilih", "Select")
        panel.message = viewModel.t("Pilih folder yang ingin dianalisis di Space Lens.", "Choose a folder to analyze in Space Lens.")
        if panel.runModal() == .OK, let url = panel.url {
            viewModel.scanSpaceLens(at: url)
        }
    }
}

import AppKit
import NataCleanCore
import SwiftUI

struct ExclusionsView: View {
    @Bindable var viewModel: AppViewModel
    @Environment(\.colorScheme) private var colorScheme

    private var palette: SpatialPalette {
        SpatialPalette(colorScheme: colorScheme)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SpatialGlassCard(cornerRadius: 22, padding: 16) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Label(viewModel.t("Daftar Pengecualian", "Exclusion List"), systemImage: "hand.raised")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(palette.primaryInk)
                        Text(viewModel.t(
                            "File atau folder di sini tidak akan pernah dipindai atau dihapus oleh NataClean.",
                            "Files or folders listed here will never be scanned or deleted by NataClean."
                        ))
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                    }
                    Spacer()
                    Button {
                        pickExclusionPath()
                    } label: {
                        Label(viewModel.t("Tambah Folder/File...", "Add Folder/File..."), systemImage: "plus")
                    }
                    .buttonStyle(SpatialPillButtonStyle(variant: .prominent, tint: palette.spatialBlue))
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)

            if viewModel.excludedPaths.isEmpty {
                SpatialEmptyState(
                    title: viewModel.t("Belum Ada Pengecualian", "No Exclusions Yet"),
                    systemImage: "hand.raised",
                    description: viewModel.t(
                        "Klik ikon tangan pada item hasil scan atau tekan tombol \"Tambah Folder/File...\" untuk melindungi folder cache tertentu.",
                        "Click the hand icon on any scanned item or click \"Add Folder/File...\" to protect specific folders."
                    ),
                    iconTint: palette.spatialOrange
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(viewModel.excludedPaths, id: \.self) { path in
                            HStack(spacing: 12) {
                                Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                                    .resizable()
                                    .aspectRatio(contentMode: .fit)
                                    .frame(width: 22, height: 22)

                                Text(path)
                                    .font(.body)
                                    .foregroundStyle(palette.primaryInk)
                                    .lineLimit(1)
                                    .truncationMode(.middle)

                                Spacer()

                                Button(role: .destructive) {
                                    viewModel.removeExclusion(path: path)
                                } label: {
                                    Image(systemName: "trash")
                                        .foregroundStyle(palette.spatialRed)
                                }
                                .buttonStyle(.borderless)
                                .help(viewModel.t("Hapus dari pengecualian", "Remove from exclusions"))
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .spatialGlassCard(cornerRadius: 16, isSubCard: true)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 20)
                }
            }
        }
        .background(Color.clear)
    }

    private func pickExclusionPath() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.prompt = viewModel.t("Kecualikan", "Exclude")
        panel.message = viewModel.t("Pilih file atau folder yang ingin dilindungi dari pembersihan.", "Choose files or folders to protect from cleanup.")
        if panel.runModal() == .OK {
            for url in panel.urls {
                viewModel.addExclusion(url: url)
            }
        }
    }
}

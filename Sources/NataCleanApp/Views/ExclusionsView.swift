import AppKit
import NataCleanCore
import SwiftUI

struct ExclusionsView: View {
    @Bindable var viewModel: AppViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Daftar Pengecualian")
                        .font(.title2.weight(.bold))
                    Text("File atau folder di sini tidak akan pernah dipindai atau dihapus oleh NataClean.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    pickExclusionPath()
                } label: {
                    Label("Tambah Folder/File...", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(20)

            Divider()

            if viewModel.excludedPaths.isEmpty {
                ContentUnavailableView {
                    Label("Belum Ada Pengecualian", systemImage: "hand.raised")
                } description: {
                    Text("Klik ikon tangan pada item hasil scan atau tekan tombol \"Tambah Folder/File...\" untuk melindungi folder cache tertentu.")
                }
            } else {
                List {
                    ForEach(viewModel.excludedPaths, id: \.self) { path in
                        HStack(spacing: 12) {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: 22, height: 22)

                            Text(path)
                                .font(.body)
                                .lineLimit(1)
                                .truncationMode(.middle)

                            Spacer()

                            Button(role: .destructive) {
                                viewModel.removeExclusion(path: path)
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                            .help("Hapus dari pengecualian")
                        }
                        .padding(.vertical, 2)
                    }
                }
                .listStyle(.inset)
            }
        }
    }

    private func pickExclusionPath() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.prompt = "Kecualikan"
        panel.message = "Pilih file atau folder yang ingin dilindungi dari pembersihan."
        if panel.runModal() == .OK {
            for url in panel.urls {
                viewModel.addExclusion(url: url)
            }
        }
    }
}

import AppKit
import NataCleanCore
import SwiftUI

struct UninstallerView: View {
    @Bindable var viewModel: AppViewModel

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider()

            if viewModel.isScanningApps {
                VStack(spacing: 12) {
                    ProgressView()
                    Text("Memindai aplikasi terpasang dan file terkait...")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if viewModel.installedApps.isEmpty {
                ContentUnavailableView {
                    Label("Tidak Ada Aplikasi Pihak Ketiga", systemImage: "shippingbox")
                } description: {
                    Text("Aplikasi bawaan macOS dan NataClean disembunyikan demi keamanan.")
                } actions: {
                    Button("Scan Ulang") {
                        viewModel.scanInstalledApps()
                    }
                    .buttonStyle(.borderedProminent)
                }
            } else {
                HSplitView {
                    appListPane
                        .frame(minWidth: 260, idealWidth: 300, maxWidth: 360)

                    appDetailPane
                        .frame(minWidth: 360, maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .onAppear {
            if !viewModel.hasScannedApps && !viewModel.isScanningApps {
                viewModel.scanInstalledApps()
            }
        }
    }

    private var headerBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Label("Uninstall Aplikasi", systemImage: "shippingbox.and.arrow.backward")
                    .font(.title2.weight(.bold))
                Text("Hapus aplikasi beserta seluruh file sisa di ~/Library secara bersih, atau reset pengaturannya saja.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if viewModel.hasScannedApps {
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(viewModel.installedApps.count) aplikasi")
                        .font(.subheadline.weight(.semibold))
                    Text(ByteFormatting.string(from: viewModel.totalInstalledAppsBytes))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }

            Button {
                viewModel.scanInstalledApps()
            } label: {
                Label("Scan Ulang", systemImage: "arrow.clockwise")
            }
            .controlSize(.small)
            .disabled(viewModel.isScanningApps || viewModel.isUninstalling)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    private var appListPane: some View {
        VStack(spacing: 0) {
            TextField("Cari nama aplikasi atau bundle ID...", text: $viewModel.appSearchText)
                .textFieldStyle(.roundedBorder)
                .padding(10)

            Divider()

            List(viewModel.filteredInstalledApps) { app in
                let isCurrent = viewModel.selectedApp?.id == app.id
                Button {
                    viewModel.selectApp(app)
                } label: {
                    HStack(spacing: 10) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: app.bundleURL.path))
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 28, height: 28)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(app.name)
                                .font(.body.weight(isCurrent ? .semibold : .regular))
                                .lineLimit(1)
                            HStack(spacing: 6) {
                                if let version = app.version {
                                    Text("v\(version)")
                                }
                                Text("• \(app.relatedFiles.count) file")
                            }
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Text(ByteFormatting.string(from: app.totalSizeBytes))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    .padding(.vertical, 4)
                    .padding(.horizontal, 6)
                    .background(isCurrent ? Color.accentColor.opacity(0.14) : Color.clear, in: RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
            }
            .listStyle(.plain)
        }
    }

    @ViewBuilder
    private var appDetailPane: some View {
        if let app = viewModel.selectedApp {
            VStack(spacing: 0) {
                HStack(spacing: 14) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: app.bundleURL.path))
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 48, height: 48)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(app.name)
                            .font(.title3.weight(.bold))
                        HStack(spacing: 8) {
                            if let bundleID = app.bundleIdentifier {
                                Text(bundleID)
                            }
                            if let version = app.version {
                                Text("• v\(version)")
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 2) {
                        Text(ByteFormatting.string(from: app.totalSizeBytes))
                            .font(.title3.weight(.semibold))
                            .monospacedDigit()
                        Text("\(app.relatedFiles.count) file terkait")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(16)

                Divider()

                List(app.relatedFiles) { file in
                    HStack(spacing: 10) {
                        Toggle("", isOn: Binding(
                            get: { viewModel.isUninstallFileSelected(file) },
                            set: { _ in viewModel.toggleUninstallFile(file) }
                        ))
                        .toggleStyle(.checkbox)
                        .labelsHidden()

                        Image(nsImage: NSWorkspace.shared.icon(forFile: file.url.path))
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 20, height: 20)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(file.name)
                                    .font(.body)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Text(file.kind.rawValue)
                                    .font(.caption2.weight(.medium))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1)
                                    .background(
                                        file.kind == .appBundle ? Color.accentColor.opacity(0.15) : Color.secondary.opacity(0.14),
                                        in: Capsule()
                                    )
                                    .foregroundStyle(file.kind == .appBundle ? Color.accentColor : Color.secondary)
                            }
                            Text(file.displayPath)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }

                        Spacer()

                        Text(ByteFormatting.string(from: file.sizeBytes))
                            .font(.body.weight(.medium))
                            .monospacedDigit()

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
                .listStyle(.inset)

                Divider()

                HStack(spacing: 12) {
                    let hasDataFiles = app.relatedFiles.contains { $0.kind != .appBundle && viewModel.isUninstallFileSelected($0) }
                    Button("Reset Aplikasi") {
                        viewModel.requestUninstall(resetOnly: true)
                    }
                    .disabled(!hasDataFiles || viewModel.isUninstalling || viewModel.isScanningApps)
                    .help("Hapus cache & pengaturan aplikasi saja tanpa menghapus aplikasinya")

                    Spacer()

                    Picker("Mode:", selection: $viewModel.deletionMode) {
                        ForEach(DeletionMode.allCases) { mode in
                            Text(mode.shortTitle).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 180)

                    Button("Uninstall Aplikasi") {
                        viewModel.requestUninstall(resetOnly: false)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .disabled(viewModel.selectedUninstallFiles.isEmpty || viewModel.isUninstalling || viewModel.isScanningApps)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(.bar)
            }
        } else {
            ContentUnavailableView("Pilih Aplikasi", systemImage: "cursorarrow.click")
        }
    }
}

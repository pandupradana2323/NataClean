import AppKit
import NataCleanCore
import SwiftUI

struct UninstallerView: View {
    @Bindable var viewModel: AppViewModel
    @Environment(\.colorScheme) private var colorScheme

    private var palette: SpatialPalette {
        SpatialPalette(colorScheme: colorScheme)
    }

    var body: some View {
        VStack(spacing: 14) {
            headerCard
                .padding(.horizontal, 20)
                .padding(.top, 20)

            if viewModel.isScanningApps {
                VStack(spacing: 12) {
                    ProgressView()
                    Text(viewModel.t("Memindai aplikasi terpasang dan file terkait...", "Scanning installed apps and related files..."))
                        .font(.subheadline)
                        .foregroundStyle(palette.secondaryInk)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if viewModel.installedApps.isEmpty {
                SpatialEmptyState(
                    title: viewModel.t("Tidak Ada Aplikasi Pihak Ketiga", "No Third-Party Apps Found"),
                    systemImage: "shippingbox",
                    description: viewModel.t("Aplikasi bawaan macOS dan NataClean disembunyikan demi keamanan.", "Built-in macOS apps and NataClean are hidden for safety."),
                    iconTint: palette.spatialOrange
                ) {
                    Button(viewModel.t("Scan Ulang", "Rescan")) {
                        viewModel.scanInstalledApps()
                    }
                    .buttonStyle(SpatialPillButtonStyle(variant: .prominent, tint: palette.spatialBlue))
                }
            } else {
                HStack(spacing: 14) {
                    appListPane
                        .frame(width: 300)

                    appDetailPane
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }
        }
        .background(Color.clear)
        .onAppear {
            if !viewModel.hasScannedApps && !viewModel.isScanningApps {
                viewModel.scanInstalledApps()
            }
        }
    }

    private var headerCard: some View {
        SpatialGlassCard(cornerRadius: 22, padding: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Label(viewModel.t("Uninstall Aplikasi", "App Uninstaller"), systemImage: "shippingbox.and.arrow.backward")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(palette.primaryInk)
                    Text(viewModel.t(
                        "Hapus aplikasi beserta seluruh file sisa di ~/Library secara bersih, atau reset pengaturannya saja.",
                        "Completely remove apps along with leftover files in ~/Library, or reset their data only."
                    ))
                    .font(.caption)
                    .foregroundStyle(palette.secondaryInk)
                }

                Spacer()

                if viewModel.hasScannedApps {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("\(viewModel.installedApps.count) \(viewModel.t("aplikasi", "apps"))")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(palette.primaryInk)
                        Text(ByteFormatting.string(from: viewModel.totalInstalledAppsBytes))
                            .font(.caption)
                            .foregroundStyle(palette.secondaryInk)
                            .monospacedDigit()
                    }
                    .padding(.trailing, 8)
                }

                Button {
                    viewModel.scanInstalledApps()
                } label: {
                    Label(viewModel.t("Scan Ulang", "Rescan"), systemImage: "arrow.clockwise")
                }
                .buttonStyle(SpatialPillButtonStyle(variant: .frosted))
                .disabled(viewModel.isScanningApps || viewModel.isUninstalling)
            }
        }
    }

    private var appListPane: some View {
        SpatialGlassCard(cornerRadius: 22, padding: 12) {
            VStack(spacing: 10) {
                SpatialSearchField(
                    placeholder: viewModel.t("Cari aplikasi / bundle ID...", "Search app or bundle ID..."),
                    text: $viewModel.appSearchText
                )

                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(viewModel.filteredInstalledApps) { app in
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
                                            .font(.subheadline.weight(isCurrent ? .bold : .medium))
                                            .foregroundStyle(isCurrent ? palette.activePillInk : palette.primaryInk)
                                            .lineLimit(1)
                                        HStack(spacing: 5) {
                                            if let version = app.version {
                                                Text("v\(version)")
                                            }
                                            Text("• \(app.relatedFiles.count) file")
                                        }
                                        .font(.caption2)
                                        .foregroundStyle(isCurrent ? palette.activePillInk.opacity(0.65) : palette.secondaryInk)
                                    }

                                    Spacer()

                                    Text(ByteFormatting.string(from: app.totalSizeBytes))
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(isCurrent ? palette.activePillInk.opacity(0.8) : palette.secondaryInk)
                                        .monospacedDigit()
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(
                                    isCurrent ? palette.activePillFill : palette.innerSubCardFill,
                                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                                )
                                .shadow(color: isCurrent ? palette.cardShadowColor : .clear, radius: 4, y: 1)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var appDetailPane: some View {
        if let app = viewModel.selectedApp {
            SpatialGlassCard(cornerRadius: 22, padding: 0) {
                VStack(spacing: 0) {
                    HStack(spacing: 14) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: app.bundleURL.path))
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 48, height: 48)

                        VStack(alignment: .leading, spacing: 3) {
                            Text(app.name)
                                .font(.title3.weight(.bold))
                                .foregroundStyle(palette.primaryInk)
                            HStack(spacing: 8) {
                                if let bundleID = app.bundleIdentifier {
                                    Text(bundleID)
                                }
                                if let version = app.version {
                                    Text("• v\(version)")
                                }
                            }
                            .font(.caption)
                            .foregroundStyle(palette.secondaryInk)
                        }

                        Spacer()

                        VStack(alignment: .trailing, spacing: 2) {
                            Text(ByteFormatting.string(from: app.totalSizeBytes))
                                .font(.title3.weight(.bold))
                                .foregroundStyle(palette.primaryInk)
                                .monospacedDigit()
                            Text("\(app.relatedFiles.count) \(viewModel.t("file terkait", "related files"))")
                                .font(.caption)
                                .foregroundStyle(palette.secondaryInk)
                        }
                    }
                    .padding(16)

                    Rectangle()
                        .fill(palette.hairline)
                        .frame(height: 0.8)

                    ScrollView {
                        LazyVStack(spacing: 8) {
                            ForEach(app.relatedFiles) { file in
                                relatedFileRow(file)
                            }
                        }
                        .padding(14)
                    }

                    Rectangle()
                        .fill(palette.hairline)
                        .frame(height: 0.8)

                    HStack(spacing: 10) {
                        let hasDataFiles = app.relatedFiles.contains { $0.kind != .appBundle && viewModel.isUninstallFileSelected($0) }
                        Button(viewModel.t("Reset Aplikasi", "Reset App")) {
                            viewModel.requestUninstall(resetOnly: true)
                        }
                        .buttonStyle(SpatialPillButtonStyle(variant: .frosted))
                        .disabled(!hasDataFiles || viewModel.isUninstalling || viewModel.isScanningApps)
                        .help(viewModel.t(
                            "Hapus cache & pengaturan aplikasi saja tanpa menghapus aplikasinya",
                            "Remove only app caches & preferences without deleting the app"
                        ))

                        Spacer()

                        Picker("Mode:", selection: $viewModel.deletionMode) {
                            ForEach(DeletionMode.allCases) { mode in
                                Text(mode.shortTitle).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 180)

                        Button(viewModel.t("Uninstall Aplikasi", "Uninstall App")) {
                            viewModel.requestUninstall(resetOnly: false)
                        }
                        .buttonStyle(SpatialPillButtonStyle(variant: .danger))
                        .disabled(viewModel.selectedUninstallFiles.isEmpty || viewModel.isUninstalling || viewModel.isScanningApps)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
            }
        } else {
            SpatialEmptyState(
                title: viewModel.t("Pilih Aplikasi", "Select an App"),
                systemImage: "cursorarrow.click",
                description: viewModel.t("Pilih aplikasi di daftar sebelah kiri untuk melihat file terkait.", "Select an app from the left list to inspect related files.")
            )
        }
    }

    private func relatedFileRow(_ file: AppRelatedFile) -> some View {
        let exclusionReason = viewModel.uninstallExclusionReason(for: file)

        return HStack(spacing: 10) {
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
                        .foregroundStyle(palette.primaryInk)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(file.kind.title)
                        .font(.caption2.weight(.medium))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(
                            file.kind == .appBundle ? palette.spatialBlue.opacity(0.16) : palette.subtleWellFill,
                            in: Capsule()
                        )
                        .foregroundStyle(file.kind == .appBundle ? palette.spatialBlue : palette.secondaryInk)

                    if exclusionReason != nil {
                        Text(viewModel.t("Dikecualikan", "Excluded"))
                            .font(.caption2.weight(.medium))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(palette.spatialOrange.opacity(0.16), in: Capsule())
                            .foregroundStyle(palette.spatialOrange)
                    }
                }
                Text(file.displayPath)
                    .font(.caption)
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let exclusionReason {
                    Text("\(viewModel.t("Dilewati saat pembersihan", "Skipped during cleanup")): \(exclusionReason)")
                        .font(.caption2)
                        .foregroundStyle(palette.spatialOrange)
                        .lineLimit(2)
                }
            }

            Spacer()

            Text(ByteFormatting.string(from: file.sizeBytes))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.primaryInk)
                .monospacedDigit()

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
}

import AppKit
import NataCleanCore
import SwiftUI

struct StartupAgentsView: View {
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

            if let msg = viewModel.startupAgentActionMessage {
                HStack(spacing: 8) {
                    Image(systemName: "info.circle.fill")
                        .foregroundStyle(palette.spatialBlue)
                    Text(msg)
                        .font(.caption)
                        .foregroundStyle(palette.primaryInk)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(palette.spatialBlue.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .padding(.horizontal, 20)
            }

            if viewModel.isScanningStartupAgents {
                VStack(spacing: 12) {
                    ProgressView()
                    Text(viewModel.t("Memindai LaunchAgents pihak ketiga...", "Scanning third-party LaunchAgents..."))
                        .font(.subheadline)
                        .foregroundStyle(palette.secondaryInk)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if viewModel.startupAgents.isEmpty {
                SpatialEmptyState(
                    title: viewModel.t("Tidak Ada Item Startup", "No Startup Items"),
                    systemImage: "power",
                    description: viewModel.t(
                        "Tidak ditemukan LaunchAgents pihak ketiga di ~/Library/LaunchAgents atau /Library/LaunchAgents.",
                        "No third-party LaunchAgents found in ~/Library/LaunchAgents or /Library/LaunchAgents."
                    ),
                    iconTint: palette.spatialGreen
                ) {
                    Button(viewModel.t("Scan Ulang", "Rescan")) {
                        viewModel.scanStartupAgents()
                    }
                    .buttonStyle(SpatialPillButtonStyle(variant: .prominent, tint: palette.spatialBlue))
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(viewModel.startupAgents) { agent in
                            agentRow(agent)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 20)
                }
            }
        }
        .background(Color.clear)
        .onAppear {
            if !viewModel.hasScannedStartupAgents && !viewModel.isScanningStartupAgents {
                viewModel.scanStartupAgents()
            }
        }
    }

    private var headerCard: some View {
        SpatialGlassCard(cornerRadius: 22, padding: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Label(viewModel.t("Item Startup (LaunchAgents)", "Startup Items (LaunchAgents)"), systemImage: "power")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(palette.primaryInk)
                    Text(viewModel.t(
                        "Kelola layanan background pihak ketiga yang otomatis berjalan saat Mac dinyalakan atau login.",
                        "Manage third-party background services that run automatically at startup or login."
                    ))
                    .font(.caption)
                    .foregroundStyle(palette.secondaryInk)
                }

                Spacer()

                if viewModel.hasScannedStartupAgents {
                    let enabledCount = viewModel.startupAgents.filter(\.isEnabled).count
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("\(enabledCount) \(viewModel.t("aktif", "enabled"))")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(palette.primaryInk)
                        Text(viewModel.t("dari \(viewModel.startupAgents.count) item", "of \(viewModel.startupAgents.count) items"))
                            .font(.caption)
                            .foregroundStyle(palette.secondaryInk)
                    }
                    .padding(.trailing, 8)
                }

                Button {
                    viewModel.scanStartupAgents()
                } label: {
                    Label(viewModel.t("Scan Ulang", "Rescan"), systemImage: "arrow.clockwise")
                }
                .buttonStyle(SpatialPillButtonStyle(variant: .frosted))
                .disabled(viewModel.isScanningStartupAgents)
            }
        }
    }

    private func agentRow(_ agent: StartupAgentItem) -> some View {
        HStack(spacing: 12) {
            Circle()
                .fill(agent.isEnabled ? palette.spatialGreen : palette.tertiaryInk)
                .frame(width: 10, height: 10)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(agent.displayName)
                        .font(.body.weight(.medium))
                        .foregroundStyle(palette.primaryInk)
                    Text(agent.scope.title)
                        .font(.caption2.weight(.medium))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(
                            agent.scope == .system ? palette.spatialOrange.opacity(0.16) : palette.spatialBlue.opacity(0.16),
                            in: Capsule()
                        )
                        .foregroundStyle(agent.scope == .system ? palette.spatialOrange : palette.spatialBlue)

                    Text(agent.isEnabled ? viewModel.t("Aktif", "Enabled") : viewModel.t("Nonaktif", "Disabled"))
                        .font(.caption2.weight(.medium))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(
                            agent.isEnabled ? palette.spatialGreen.opacity(0.16) : palette.subtleWellFill,
                            in: Capsule()
                        )
                        .foregroundStyle(agent.isEnabled ? palette.spatialGreen : palette.secondaryInk)
                }

                Text("\(agent.label) • \(agent.displayPath)")
                    .font(.caption)
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer()

            Toggle("", isOn: Binding(
                get: { agent.isEnabled },
                set: { _ in viewModel.toggleStartupAgent(agent) }
            ))
            .labelsHidden()
            .toggleStyle(SpatialSwitchToggleStyle(activeColor: palette.spatialGreen, compact: true))

            Button {
                viewModel.revealURLInFinder(agent.plistURL)
            } label: {
                Image(systemName: "folder")
                    .foregroundStyle(palette.secondaryInk)
            }
            .buttonStyle(.borderless)
            .help(viewModel.t("Tampilkan plist di Finder", "Reveal plist in Finder"))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .spatialGlassCard(cornerRadius: 16, isSubCard: true)
    }
}

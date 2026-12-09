import AppKit
import NataCleanCore
import SwiftUI

struct StartupAgentsView: View {
    @Bindable var viewModel: AppViewModel

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider()

            if let msg = viewModel.startupAgentActionMessage {
                HStack(spacing: 8) {
                    Image(systemName: "info.circle.fill")
                        .foregroundStyle(Color.accentColor)
                    Text(msg)
                        .font(.caption)
                    Spacer()
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .background(Color.accentColor.opacity(0.08))
                Divider()
            }

            if viewModel.isScanningStartupAgents {
                VStack(spacing: 12) {
                    ProgressView()
                    Text("Memindai LaunchAgents pihak ketiga...")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if viewModel.startupAgents.isEmpty {
                ContentUnavailableView {
                    Label("Tidak Ada Item Startup", systemImage: "power")
                } description: {
                    Text("Tidak ditemukan LaunchAgents pihak ketiga di ~/Library/LaunchAgents atau /Library/LaunchAgents.")
                } actions: {
                    Button("Scan Ulang") {
                        viewModel.scanStartupAgents()
                    }
                    .buttonStyle(.borderedProminent)
                }
            } else {
                List(viewModel.startupAgents) { agent in
                    agentRow(agent)
                }
                .listStyle(.inset)
            }
        }
        .onAppear {
            if !viewModel.hasScannedStartupAgents && !viewModel.isScanningStartupAgents {
                viewModel.scanStartupAgents()
            }
        }
    }

    private var headerBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Label("Item Startup (LaunchAgents)", systemImage: "power")
                    .font(.title2.weight(.bold))
                Text("Kelola layanan background pihak ketiga yang otomatis berjalan saat Mac dinyalakan atau login.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if viewModel.hasScannedStartupAgents {
                let enabledCount = viewModel.startupAgents.filter(\.isEnabled).count
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(enabledCount) aktif")
                        .font(.subheadline.weight(.semibold))
                    Text("dari \(viewModel.startupAgents.count) item")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Button {
                viewModel.scanStartupAgents()
            } label: {
                Label("Scan Ulang", systemImage: "arrow.clockwise")
            }
            .controlSize(.small)
            .disabled(viewModel.isScanningStartupAgents)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    private func agentRow(_ agent: StartupAgentItem) -> some View {
        HStack(spacing: 12) {
            Circle()
                .fill(agent.isEnabled ? Color.green : Color.secondary.opacity(0.45))
                .frame(width: 10, height: 10)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(agent.displayName)
                        .font(.body.weight(.medium))
                    Text(agent.scope.title)
                        .font(.caption2.weight(.medium))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(
                            agent.scope == .system ? Color.orange.opacity(0.15) : Color.accentColor.opacity(0.15),
                            in: Capsule()
                        )
                        .foregroundStyle(agent.scope == .system ? .orange : .accentColor)

                    Text(agent.isEnabled ? "Aktif" : "Nonaktif")
                        .font(.caption2.weight(.medium))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(
                            agent.isEnabled ? Color.green.opacity(0.15) : Color.secondary.opacity(0.14),
                            in: Capsule()
                        )
                        .foregroundStyle(agent.isEnabled ? .green : .secondary)
                }

                Text("\(agent.label) • \(agent.displayPath)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer()

            Button(agent.isEnabled ? "Nonaktifkan" : "Aktifkan") {
                viewModel.toggleStartupAgent(agent)
            }
            .controlSize(.small)

            Button {
                viewModel.revealURLInFinder(agent.plistURL)
            } label: {
                Image(systemName: "folder")
            }
            .buttonStyle(.borderless)
            .help("Tampilkan plist di Finder")
        }
        .padding(.vertical, 4)
    }
}

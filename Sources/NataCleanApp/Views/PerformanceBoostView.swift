import AppKit
import NataCleanCore
import SwiftUI

struct PerformanceBoostView: View {
    @Bindable var viewModel: AppViewModel

    private var snap: SystemSnapshot {
        viewModel.systemSnapshot
    }

    private var activeProcesses: [ProcessUsageInfo] {
        switch viewModel.processSortTab {
        case .cpu:
            return viewModel.topCPUProcesses
        case .memory:
            return viewModel.topMemoryProcesses
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                heroBoostCard
                metricsStrip
                topProcessesSection
            }
            .padding(24)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear {
            viewModel.refreshMonitorNow()
            if viewModel.topCPUProcesses.isEmpty && !viewModel.isLoadingProcesses {
                viewModel.refreshTopProcesses()
            }
        }
    }

    private var heroBoostCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 16) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14)
                        .fill(
                            LinearGradient(
                                colors: [Color.cyan.opacity(0.32), Color.indigo.opacity(0.35)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 56, height: 56)
                    Image(systemName: viewModel.isBoosting ? "bolt.circle.fill" : "bolt.fill")
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundStyle(Color.cyan)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Instan Boost Performa")
                        .font(.title2.weight(.bold))
                    Text("Segarkan RAM, DNS cache, pratinjau QuickLook, dan responsivitas sistem dalam satu klik.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if let lastBoost = viewModel.lastBoostDate {
                        Text("Boost terakhir: \(lastBoost.formatted(date: .abbreviated, time: .shortened))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                if viewModel.isBoosting {
                    HStack(spacing: 8) {
                        ProgressView()
                            .controlSize(.small)
                        Text(viewModel.boostStatusText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Button {
                        viewModel.runInstantBoost(useCustomOptions: true)
                    } label: {
                        Label("Boost Sekarang", systemImage: "bolt.fill")
                            .padding(.horizontal, 8)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text("Opsi Penyegaran:")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 200), spacing: 10)],
                    alignment: .leading,
                    spacing: 8
                ) {
                    Toggle("Bebaskan RAM Cache", isOn: $viewModel.boostOptions.purgeMemory)
                    Toggle("Segarkan DNS Cache", isOn: $viewModel.boostOptions.flushDNSCache)
                    Toggle("Bersihkan QuickLook Cache", isOn: $viewModel.boostOptions.clearQuickLookCache)
                    Toggle("Tipiskan Snapshot Lokal", isOn: $viewModel.boostOptions.thinSnapshots)
                    Toggle("Segarkan Finder", isOn: $viewModel.boostOptions.restartFinder)
                }
                .toggleStyle(.checkbox)
                .font(.subheadline)
            }

            if let result = viewModel.lastBoostResult {
                boostResultBanner(result)
            }
        }
        .padding(20)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    private func boostResultBanner(_ result: SystemBoostResult) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: result.wasCancelled ? "exclamationmark.circle.fill" : "checkmark.seal.fill")
                    .foregroundStyle(result.wasCancelled ? .orange : .green)
                if result.wasCancelled {
                    Text("Sebagian langkah Admin dibatalkan pengguna.")
                        .font(.subheadline.weight(.semibold))
                } else {
                    Text("Sistem disegarkan • RAM dibebaskan: \(ByteFormatting.string(from: result.memoryFreedBytes))")
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                }
                Spacer()
                Text("Tekanan RAM: \(result.pressureBeforePercent)% → \(result.pressureAfterPercent)% • \(String(format: "%.1fs", result.durationSeconds))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            if !result.steps.isEmpty {
                HStack(spacing: 8) {
                    ForEach(result.steps) { step in
                        HStack(spacing: 4) {
                            Image(systemName: step.succeeded ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .font(.caption2)
                                .foregroundStyle(step.succeeded ? .green : .orange)
                            Text(step.title)
                                .font(.caption)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.secondary.opacity(0.12), in: Capsule())
                        .help(step.detail)
                    }
                }
            }
        }
        .padding(12)
        .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
    }

    private var metricsStrip: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            metricCard(
                title: "Beban CPU",
                value: "\(snap.cpu.loadPercent)%",
                subtitle: "\(snap.cpu.coreCount) Core",
                icon: "cpu",
                tint: snap.cpu.loadPercent >= 85 ? .orange : .accentColor
            )
            metricCard(
                title: "Suhu / Termal",
                value: snap.cpu.thermalLevel.title,
                subtitle: "Status Mac: \(snap.healthStatus.title)",
                icon: "thermometer.medium",
                tint: thermalColor
            )
            metricCard(
                title: "Tekanan RAM",
                value: "\(snap.memory.pressurePercent)%",
                subtitle: "\(ByteFormatting.string(from: snap.memory.usedBytes)) / \(ByteFormatting.string(from: snap.memory.totalBytes))",
                icon: "memorychip",
                tint: snap.memory.pressurePercent >= 85 ? .red : .green
            )
            metricCard(
                title: "Storage Tersedia",
                value: ByteFormatting.string(from: snap.diskSpace.availableBytes),
                subtitle: "Total \(ByteFormatting.string(from: snap.diskSpace.totalBytes))",
                icon: "internaldrive",
                tint: snap.diskSpace.availableBytes < 15_000_000_000 ? .orange : .cyan
            )
        }
    }

    private var thermalColor: Color {
        switch snap.cpu.thermalLevel {
        case .nominal: return .green
        case .fair: return .yellow
        case .serious: return .orange
        case .critical: return .red
        }
    }

    private func metricCard(title: String, value: String, subtitle: String, icon: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .foregroundStyle(tint)
                Text(title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            Text(value)
                .font(.title3.weight(.bold))
                .monospacedDigit()
            Text(subtitle)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .monospacedDigit()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    private var topProcessesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Top Aplikasi & Proses")
                        .font(.title3.weight(.semibold))
                    Text("Pantau aplikasi paling boros CPU atau RAM dan tutup jika membebani Mac.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Picker("", selection: $viewModel.processSortTab) {
                    ForEach(ProcessSortTab.allCases) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 240)

                Button {
                    viewModel.refreshTopProcesses()
                } label: {
                    Label("Segarkan", systemImage: "arrow.clockwise")
                }
                .controlSize(.small)
                .disabled(viewModel.isLoadingProcesses)
            }

            if let msg = viewModel.processActionMessage {
                Text(msg)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: 0) {
                if viewModel.isLoadingProcesses && activeProcesses.isEmpty {
                    HStack {
                        Spacer()
                        ProgressView("Membaca daftar proses...")
                            .padding(24)
                        Spacer()
                    }
                } else if activeProcesses.isEmpty {
                    Text("Belum ada data proses.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(24)
                } else {
                    ForEach(Array(activeProcesses.enumerated()), id: \.element.id) { index, proc in
                        if index > 0 {
                            Divider()
                        }
                        processRow(proc)
                    }
                }
            }
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 1)
            )
        }
    }

    private func processRow(_ proc: ProcessUsageInfo) -> some View {
        HStack(spacing: 12) {
            processIcon(for: proc)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 24, height: 24)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(proc.name)
                        .font(.body.weight(.medium))
                        .lineLimit(1)
                    if proc.isProtectedSystemProcess {
                        Text("Sistem")
                            .font(.caption2.weight(.medium))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Color.secondary.opacity(0.16), in: Capsule())
                            .foregroundStyle(.secondary)
                    }
                }
                Text("PID \(proc.pid) • \(proc.executablePath)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text(String(format: "%.1f%% CPU", proc.cpuPercent))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(proc.cpuPercent >= 50 ? .orange : .primary)
                    .monospacedDigit()
                Text(ByteFormatting.string(from: proc.memoryBytes))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .frame(width: 96, alignment: .trailing)

            if proc.isProtectedSystemProcess {
                Text("Dilindungi")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .frame(width: 82, alignment: .trailing)
            } else {
                HStack(spacing: 4) {
                    Button("Tutup") {
                        viewModel.terminateProcess(proc, force: false)
                    }
                    .controlSize(.small)

                    Menu {
                        Button("Tutup Normal") {
                            viewModel.terminateProcess(proc, force: false)
                        }
                        Button("Paksa Tutup (Force Quit)", role: .destructive) {
                            viewModel.terminateProcess(proc, force: true)
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .menuStyle(.borderlessButton)
                    .frame(width: 20)
                }
                .frame(width: 82, alignment: .trailing)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private func processIcon(for proc: ProcessUsageInfo) -> Image {
        if let appIcon = NSRunningApplication(processIdentifier: proc.pid)?.icon {
            return Image(nsImage: appIcon)
        }
        return Image(nsImage: NSWorkspace.shared.icon(forFile: proc.executablePath))
    }
}

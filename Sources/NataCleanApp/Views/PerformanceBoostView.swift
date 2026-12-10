import AppKit
import NataCleanCore
import SwiftUI

struct PerformanceBoostView: View {
    @Bindable var viewModel: AppViewModel
    @Environment(\.colorScheme) private var colorScheme

    private var palette: SpatialPalette {
        SpatialPalette(colorScheme: colorScheme)
    }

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

    private var filteredSleepAssertions: [SleepAssertionInfo] {
        if viewModel.showAllSleepAssertions {
            return viewModel.sleepAssertions
        }
        return viewModel.sleepAssertions.filter(\.preventsSleep)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                heroBoostCard
                metricsStrip
                maintenanceToolkitSection
                sleepAssertionsSection
                topProcessesSection
            }
            .padding(20)
        }
        .background(Color.clear)
        .onAppear {
            viewModel.refreshMonitorNow()
            if viewModel.topCPUProcesses.isEmpty && !viewModel.isLoadingProcesses {
                viewModel.refreshTopProcesses()
            }
            if viewModel.sleepAssertions.isEmpty && !viewModel.isLoadingSleepAssertions {
                viewModel.refreshSleepAssertions()
            }
        }
        .alert(
            viewModel.t("Jalankan Perintah Maintenance?", "Run Maintenance Command?"),
            isPresented: Binding(
                get: { viewModel.pendingConfirmMaintenanceAction != nil },
                set: { if !$0 { viewModel.pendingConfirmMaintenanceAction = nil } }
            ),
            presenting: viewModel.pendingConfirmMaintenanceAction
        ) { action in
            Button(viewModel.t("Jalankan", "Run")) {
                viewModel.runMaintenanceAction(action)
            }
            Button(viewModel.t("Batal", "Cancel"), role: .cancel) {
                viewModel.pendingConfirmMaintenanceAction = nil
            }
        } message: { action in
            Text(action.confirmationMessage)
        }
    }

    private var heroBoostCard: some View {
        SpatialGlassCard(cornerRadius: 24, padding: 18) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 14) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [palette.spatialCyan.opacity(0.28), palette.spatialBlue.opacity(0.28)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 54, height: 54)
                            .overlay(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .strokeBorder(palette.cardRimGradient, lineWidth: 0.9)
                            )
                        Image(systemName: viewModel.isBoosting ? "bolt.circle.fill" : "bolt.fill")
                            .font(.system(size: 24, weight: .semibold))
                            .foregroundStyle(palette.spatialCyan)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text(viewModel.t("Instan Boost Performa", "Instant Performance Boost"))
                            .font(.title2.weight(.bold))
                            .foregroundStyle(palette.primaryInk)
                        Text(viewModel.t(
                            "Segarkan RAM, DNS cache, pratinjau QuickLook, dan responsivitas sistem dalam satu klik.",
                            "Refresh RAM, DNS cache, QuickLook previews, and system responsiveness in one click."
                        ))
                        .font(.subheadline)
                        .foregroundStyle(palette.secondaryInk)
                        if let lastBoost = viewModel.lastBoostDate {
                            Text("\(viewModel.t("Boost terakhir", "Last boost")): \(lastBoost.formatted(date: .abbreviated, time: .shortened))")
                                .font(.caption)
                                .foregroundStyle(palette.tertiaryInk)
                        }
                    }

                    Spacer()

                    if viewModel.isBoosting {
                        HStack(spacing: 8) {
                            ProgressView()
                                .controlSize(.small)
                            Text(viewModel.boostStatusText)
                                .font(.caption)
                                .foregroundStyle(palette.secondaryInk)
                        }
                    } else {
                        Button {
                            viewModel.runInstantBoost(useCustomOptions: true)
                        } label: {
                            Label(viewModel.t("Boost Sekarang", "Boost Now"), systemImage: "bolt.fill")
                        }
                        .buttonStyle(SpatialPillButtonStyle(variant: .prominent, tint: palette.spatialGreen))
                    }
                }

                Rectangle()
                    .fill(palette.hairline)
                    .frame(height: 0.8)

                VStack(alignment: .leading, spacing: 10) {
                    Text(viewModel.t("Opsi Penyegaran", "Refresh Options"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.secondaryInk)

                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 220), spacing: 10)],
                        alignment: .leading,
                        spacing: 8
                    ) {
                        optionToggleTile(viewModel.t("Bebaskan RAM Cache", "Free RAM Cache"), isOn: $viewModel.boostOptions.purgeMemory)
                        optionToggleTile(viewModel.t("Segarkan DNS Cache", "Flush DNS Cache"), isOn: $viewModel.boostOptions.flushDNSCache)
                        optionToggleTile(viewModel.t("Bersihkan QuickLook Cache", "Clear QuickLook Cache"), isOn: $viewModel.boostOptions.clearQuickLookCache)
                        optionToggleTile(viewModel.t("Tipiskan Snapshot Lokal", "Thin Local Snapshots"), isOn: $viewModel.boostOptions.thinSnapshots)
                        optionToggleTile(viewModel.t("Segarkan Finder", "Refresh Finder"), isOn: $viewModel.boostOptions.restartFinder)
                    }
                }

                if let result = viewModel.lastBoostResult {
                    boostResultBanner(result)
                }
            }
        }
    }

    private func optionToggleTile(_ title: String, isOn: Binding<Bool>) -> some View {
        HStack {
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(palette.primaryInk)
                .lineLimit(1)
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(SpatialSwitchToggleStyle(activeColor: palette.spatialGreen, compact: true))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .spatialGlassCard(cornerRadius: 14, isSubCard: true)
    }

    private func boostResultBanner(_ result: SystemBoostResult) -> some View {
        let accent = result.wasCancelled ? palette.spatialOrange : palette.spatialGreen
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: result.wasCancelled ? "exclamationmark.circle.fill" : "checkmark.seal.fill")
                    .foregroundStyle(accent)
                if result.wasCancelled {
                    Text(viewModel.t("Sebagian langkah Admin dibatalkan pengguna.", "Some Admin steps were cancelled by user."))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.primaryInk)
                } else {
                    Text("\(viewModel.t("Sistem disegarkan • RAM dibebaskan", "System refreshed • RAM freed")): \(ByteFormatting.string(from: result.memoryFreedBytes))")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.primaryInk)
                        .monospacedDigit()
                }
                Spacer()
                Text("\(viewModel.t("Tekanan RAM", "RAM Pressure")): \(result.pressureBeforePercent)% → \(result.pressureAfterPercent)% • \(String(format: "%.1fs", result.durationSeconds))")
                    .font(.caption)
                    .foregroundStyle(palette.secondaryInk)
                    .monospacedDigit()
            }

            if !result.steps.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(result.steps) { step in
                            HStack(spacing: 4) {
                                Image(systemName: step.succeeded ? "checkmark.circle.fill" : "xmark.circle.fill")
                                    .font(.caption2)
                                    .foregroundStyle(step.succeeded ? palette.spatialGreen : palette.spatialOrange)
                                Text(step.title)
                                    .font(.caption)
                                    .foregroundStyle(palette.primaryInk)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(palette.subtleWellFill, in: Capsule())
                            .help(step.detail)
                        }
                    }
                }
            }
        }
        .padding(12)
        .background(accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(accent.opacity(0.3), lineWidth: 0.8)
        )
    }

    private var metricsStrip: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 12) {
            ringMetricCard(
                title: viewModel.t("Beban CPU", "CPU Load"),
                value: "\(snap.cpu.loadPercent)%",
                subtitle: "\(snap.cpu.coreCount) Core",
                icon: "cpu",
                fraction: Double(snap.cpu.loadPercent) / 100.0,
                tint: snap.cpu.loadPercent >= 85 ? palette.spatialOrange : palette.spatialGreen
            )
            ringMetricCard(
                title: viewModel.t("Suhu / Termal", "Thermal State"),
                value: snap.cpu.thermalLevel.title,
                subtitle: "\(viewModel.t("Status", "Health")): \(snap.healthStatus.title)",
                icon: "thermometer.medium",
                fraction: thermalFraction,
                tint: thermalColor
            )
            ringMetricCard(
                title: viewModel.t("Tekanan RAM", "RAM Pressure"),
                value: "\(snap.memory.pressurePercent)%",
                subtitle: "\(ByteFormatting.string(from: snap.memory.usedBytes)) / \(ByteFormatting.string(from: snap.memory.totalBytes))",
                icon: "memorychip",
                fraction: Double(snap.memory.pressurePercent) / 100.0,
                tint: snap.memory.pressurePercent >= 85 ? palette.spatialRed : palette.spatialGreen
            )
            ringMetricCard(
                title: viewModel.t("Storage Tersedia", "Available Storage"),
                value: ByteFormatting.string(from: snap.diskSpace.availableBytes),
                subtitle: "Total \(ByteFormatting.string(from: snap.diskSpace.totalBytes))",
                icon: "internaldrive",
                fraction: snap.diskSpace.usedFraction,
                tint: snap.diskSpace.availableBytes < 15_000_000_000 ? palette.spatialOrange : palette.spatialCyan
            )
        }
    }

    private var thermalFraction: Double {
        switch snap.cpu.thermalLevel {
        case .nominal: return 0.25
        case .fair: return 0.55
        case .serious: return 0.80
        case .critical: return 1.0
        }
    }

    private var thermalColor: Color {
        switch snap.cpu.thermalLevel {
        case .nominal: return palette.spatialGreen
        case .fair: return palette.spatialOrange
        case .serious: return palette.spatialOrange
        case .critical: return palette.spatialRed
        }
    }

    private func ringMetricCard(
        title: String,
        value: String,
        subtitle: String,
        icon: String,
        fraction: Double,
        tint: Color
    ) -> some View {
        SpatialGlassCard(cornerRadius: 20, padding: 14) {
            HStack(spacing: 12) {
                SpatialRingGauge(
                    fraction: fraction,
                    icon: icon,
                    tint: tint,
                    size: 52,
                    lineWidth: 5.5
                )

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(palette.secondaryInk)
                    Text(value)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(palette.primaryInk)
                        .monospacedDigit()
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(palette.tertiaryInk)
                        .lineLimit(1)
                        .monospacedDigit()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var maintenanceToolkitSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(viewModel.t("Toolkit Maintenance macOS", "macOS Maintenance Toolkit"))
                    .font(.headline.weight(.bold))
                    .foregroundStyle(palette.primaryInk)
                Text(viewModel.t(
                    "Perbaiki menu Open With ganda, bersihkan cache font, atau bangun ulang indeks Spotlight.",
                    "Fix duplicate Open With menus, flush font caches, or rebuild the Spotlight index."
                ))
                .font(.caption)
                .foregroundStyle(palette.secondaryInk)
            }

            if let result = viewModel.lastMaintenanceResult {
                let accent = result.succeeded ? palette.spatialGreen : palette.spatialOrange
                HStack(spacing: 8) {
                    Image(systemName: result.succeeded ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(accent)
                    Text("\(result.action.title): \(result.message)")
                        .font(.caption)
                        .foregroundStyle(palette.primaryInk)
                    Spacer()
                }
                .padding(10)
                .background(accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                ForEach(MaintenanceAction.allCases) { action in
                    SpatialGlassCard(cornerRadius: 20, padding: 14) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Image(systemName: action.systemImage)
                                    .font(.title3)
                                    .foregroundStyle(palette.spatialBlue)
                                    .frame(width: 32, height: 32)
                                    .background(palette.spatialBlue.opacity(0.14), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                                Spacer()
                                if action.requiresAdminPrivilege {
                                    Text("Admin")
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(palette.spatialBlue.opacity(0.16), in: Capsule())
                                        .foregroundStyle(palette.spatialBlue)
                                }
                            }

                            Text(action.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(palette.primaryInk)

                            Text(action.descriptionText)
                                .font(.caption)
                                .foregroundStyle(palette.secondaryInk)
                                .fixedSize(horizontal: false, vertical: true)

                            Spacer(minLength: 0)

                            HStack {
                                Spacer()
                                if viewModel.runningMaintenanceAction == action {
                                    ProgressView()
                                        .controlSize(.small)
                                } else {
                                    Button(viewModel.t("Jalankan", "Run")) {
                                        viewModel.pendingConfirmMaintenanceAction = action
                                    }
                                    .buttonStyle(SpatialPillButtonStyle(variant: .frosted))
                                    .disabled(viewModel.runningMaintenanceAction != nil)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 142, alignment: .topLeading)
                    }
                }
            }
        }
    }

    private var sleepAssertionsSection: some View {
        SpatialGlassCard(cornerRadius: 22, padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(viewModel.t("Inspektor Sleep Assertions", "Sleep Assertions Inspector"))
                            .font(.headline.weight(.bold))
                            .foregroundStyle(palette.primaryInk)
                        Text(viewModel.t(
                            "Lihat proses yang sedang menahan Mac agar tidak tidur (pmset -g assertions).",
                            "Inspect processes currently preventing your Mac from sleeping (pmset -g assertions)."
                        ))
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                    }

                    Spacer()

                    Toggle(isOn: $viewModel.showAllSleepAssertions) {
                        Text(viewModel.t("Semua", "Show all"))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(palette.secondaryInk)
                    }
                    .toggleStyle(SpatialSwitchToggleStyle(activeColor: palette.spatialBlue, compact: true))

                    Button {
                        viewModel.refreshSleepAssertions()
                    } label: {
                        Label(viewModel.t("Segarkan", "Refresh"), systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(SpatialPillButtonStyle(variant: .frosted))
                    .disabled(viewModel.isLoadingSleepAssertions)
                }

                if viewModel.isLoadingSleepAssertions && viewModel.sleepAssertions.isEmpty {
                    HStack {
                        Spacer()
                        ProgressView(viewModel.t("Memeriksa sleep assertions...", "Checking sleep assertions..."))
                            .padding(16)
                        Spacer()
                    }
                } else if filteredSleepAssertions.isEmpty {
                    Text(viewModel.t(
                        "Tidak ada aplikasi yang menahan tidur saat ini.",
                        "No processes are currently blocking sleep."
                    ))
                    .font(.subheadline)
                    .foregroundStyle(palette.secondaryInk)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .spatialGlassCard(cornerRadius: 14, isSubCard: true)
                } else {
                    VStack(spacing: 8) {
                        ForEach(filteredSleepAssertions) { assertion in
                            HStack(spacing: 12) {
                                Image(systemName: assertion.preventsSleep ? "moon.zzz.fill" : "bolt.horizontal.circle")
                                    .foregroundStyle(assertion.preventsSleep ? palette.spatialOrange : palette.secondaryInk)
                                    .frame(width: 22)

                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(assertion.processName)
                                            .font(.body.weight(.medium))
                                            .foregroundStyle(palette.primaryInk)
                                        Text("PID \(assertion.pid)")
                                            .font(.caption2)
                                            .foregroundStyle(palette.secondaryInk)
                                            .monospacedDigit()
                                        Text(assertion.assertionType)
                                            .font(.caption2.weight(.medium))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 1)
                                            .background(
                                                (assertion.preventsSleep ? palette.spatialOrange : palette.secondaryInk).opacity(0.15),
                                                in: Capsule()
                                            )
                                            .foregroundStyle(assertion.preventsSleep ? palette.spatialOrange : palette.secondaryInk)
                                    }
                                    Text("\(assertion.reason) • \(viewModel.t("Durasi", "Duration")): \(assertion.durationText)")
                                        .font(.caption2)
                                        .foregroundStyle(palette.secondaryInk)
                                        .lineLimit(1)
                                }

                                Spacer()

                                if assertion.isProtectedSystemProcess {
                                    Text(viewModel.t("Sistem", "System"))
                                        .font(.caption2)
                                        .foregroundStyle(palette.tertiaryInk)
                                } else {
                                    Button(viewModel.t("Tutup", "Quit")) {
                                        viewModel.terminateSleepAssertionProcess(assertion, force: false)
                                    }
                                    .buttonStyle(SpatialPillButtonStyle(variant: .frosted))
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .spatialGlassCard(cornerRadius: 14, isSubCard: true)
                        }
                    }
                }
            }
        }
    }

    private var topProcessesSection: some View {
        SpatialGlassCard(cornerRadius: 22, padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(viewModel.t("Top Aplikasi & Proses", "Top Apps & Processes"))
                            .font(.headline.weight(.bold))
                            .foregroundStyle(palette.primaryInk)
                        Text(viewModel.t(
                            "Pantau aplikasi paling boros CPU atau RAM dan tutup jika membebani Mac.",
                            "Monitor the heaviest CPU or RAM processes and quit them if they slow down your Mac."
                        ))
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                    }

                    Spacer()

                    HStack(spacing: 3) {
                        ForEach(ProcessSortTab.allCases) { tab in
                            let isActive = viewModel.processSortTab == tab
                            Button {
                                viewModel.processSortTab = tab
                            } label: {
                                Text(tab.title)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(isActive ? palette.activePillInk : palette.secondaryInk)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(isActive ? palette.activePillFill : Color.clear, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(3)
                    .background(palette.subtleWellFill, in: Capsule())

                    Button {
                        viewModel.refreshTopProcesses()
                    } label: {
                        Label(viewModel.t("Segarkan", "Refresh"), systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(SpatialPillButtonStyle(variant: .frosted))
                    .disabled(viewModel.isLoadingProcesses)
                }

                if let msg = viewModel.processActionMessage {
                    Text(msg)
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                }

                if viewModel.isLoadingProcesses && activeProcesses.isEmpty {
                    HStack {
                        Spacer()
                        ProgressView(viewModel.t("Membaca daftar proses...", "Reading process list..."))
                            .padding(20)
                        Spacer()
                    }
                } else if activeProcesses.isEmpty {
                    Text(viewModel.t("Belum ada data proses.", "No process data yet."))
                        .font(.subheadline)
                        .foregroundStyle(palette.secondaryInk)
                        .padding(12)
                } else {
                    VStack(spacing: 8) {
                        ForEach(activeProcesses) { proc in
                            processRow(proc)
                        }
                    }
                }
            }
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
                        .foregroundStyle(palette.primaryInk)
                        .lineLimit(1)
                    if proc.isProtectedSystemProcess {
                        Text(viewModel.t("Sistem", "System"))
                            .font(.caption2.weight(.medium))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(palette.subtleWellFill, in: Capsule())
                            .foregroundStyle(palette.secondaryInk)
                    }
                }
                Text("PID \(proc.pid) • \(proc.executablePath)")
                    .font(.caption2)
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text(String(format: "%.1f%% CPU", proc.cpuPercent))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(proc.cpuPercent >= 50 ? palette.spatialOrange : palette.primaryInk)
                    .monospacedDigit()
                Text(ByteFormatting.string(from: proc.memoryBytes))
                    .font(.caption)
                    .foregroundStyle(palette.secondaryInk)
                    .monospacedDigit()
            }
            .frame(width: 96, alignment: .trailing)

            if proc.isProtectedSystemProcess {
                Text(viewModel.t("Dilindungi", "Protected"))
                    .font(.caption2)
                    .foregroundStyle(palette.tertiaryInk)
                    .frame(width: 82, alignment: .trailing)
            } else {
                HStack(spacing: 6) {
                    Button(viewModel.t("Tutup", "Quit")) {
                        viewModel.terminateProcess(proc, force: false)
                    }
                    .buttonStyle(SpatialPillButtonStyle(variant: .frosted))

                    Menu {
                        Button(viewModel.t("Tutup Normal", "Quit Normally")) {
                            viewModel.terminateProcess(proc, force: false)
                        }
                        Button(viewModel.t("Paksa Tutup (Force Quit)", "Force Quit"), role: .destructive) {
                            viewModel.terminateProcess(proc, force: true)
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .foregroundStyle(palette.secondaryInk)
                    }
                    .menuStyle(.borderlessButton)
                    .frame(width: 20)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .spatialGlassCard(cornerRadius: 14, isSubCard: true)
    }

    private func processIcon(for proc: ProcessUsageInfo) -> Image {
        if let appIcon = NSRunningApplication(processIdentifier: proc.pid)?.icon {
            return Image(nsImage: appIcon)
        }
        return Image(nsImage: NSWorkspace.shared.icon(forFile: proc.executablePath))
    }
}

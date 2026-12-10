import AppKit
import NataCleanCore
import SwiftUI

private struct NavyGlassBackdrop: NSViewRepresentable {
    var colorScheme: ColorScheme

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        view.appearance = NSAppearance(named: colorScheme == .dark ? .darkAqua : .aqua)
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = .hudWindow
        nsView.blendingMode = .behindWindow
        nsView.state = .active
        nsView.appearance = NSAppearance(named: colorScheme == .dark ? .darkAqua : .aqua)
    }
}

struct MenuBarPopoverView: View {
    @Bindable var viewModel: AppViewModel
    @Environment(\.openWindow) private var openWindow

    private var colorScheme: ColorScheme {
        viewModel.appAppearance == .dark ? .dark : .light
    }

    private var isLight: Bool {
        viewModel.appAppearance == .light
    }

    private var palette: SpatialPalette {
        SpatialPalette(colorScheme: colorScheme)
    }

    private var inkPrimary: Color { palette.primaryInk }
    private var inkSecondary: Color { palette.secondaryInk }
    private var inkTertiary: Color { palette.tertiaryInk }

    private var snap: SystemSnapshot {
        viewModel.systemSnapshot
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            headerSection
            telemetryGrid
            instantBoostBar
            recommendationSection
            footerBar
        }
        .padding(16)
        .frame(width: 392)
        .background {
            ZStack {
                NavyGlassBackdrop(colorScheme: colorScheme)

                if isLight {
                    LinearGradient(
                        colors: [
                            Color(white: 0.96).opacity(0.66),
                            Color(red: 0.90, green: 0.94, blue: 0.99).opacity(0.62),
                            Color(white: 0.92).opacity(0.70)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                } else {
                    LinearGradient(
                        colors: [
                            Color(red: 0.039, green: 0.090, blue: 0.220).opacity(0.78), // #0A1738
                            Color(red: 0.059, green: 0.141, blue: 0.337).opacity(0.72), // #0F2456
                            Color(red: 0.027, green: 0.067, blue: 0.173).opacity(0.84)  // #07112C
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }

                RadialGradient(
                    colors: [
                        Color(red: 0.180, green: 0.486, blue: 0.965).opacity(isLight ? 0.14 : 0.22),
                        Color.clear
                    ],
                    center: .topLeading,
                    startRadius: 12,
                    endRadius: 270
                )

                RadialGradient(
                    colors: [
                        Color(red: 0.059, green: 0.690, blue: 0.831).opacity(isLight ? 0.10 : 0.14),
                        Color.clear
                    ],
                    center: .bottomTrailing,
                    startRadius: 10,
                    endRadius: 260
                )
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: isLight
                            ? [Color.white.opacity(0.85), Color.white.opacity(0.35), Color.black.opacity(0.10)]
                            : [
                                Color.white.opacity(0.32),
                                Color(red: 0.50, green: 0.78, blue: 1.0).opacity(0.14),
                                Color.black.opacity(0.35)
                            ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
                .padding(0.5)
        )
        .id(viewModel.appLanguage)
        .preferredColorScheme(colorScheme)
        .onAppear {
            WindowCoordinator.shared.registerOpenWindow {
                openWindow(id: "main")
            }
            viewModel.refreshMonitorNow()
        }
    }

    private var headerSection: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 7) {
                    Text("Mac Health")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(inkPrimary)
                        .shadow(color: isLight ? .clear : .black.opacity(0.35), radius: 2, y: 1)

                    Text(snap.healthStatus.title)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(healthColor)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3)
                        .background(
                            Capsule()
                                .fill(healthColor.opacity(0.16))
                                .overlay(
                                    Capsule()
                                        .stroke(
                                            LinearGradient(
                                                colors: [healthColor.opacity(0.65), healthColor.opacity(0.22)],
                                                startPoint: .top,
                                                endPoint: .bottom
                                            ),
                                            lineWidth: 1
                                        )
                                )
                        )
                        .shadow(color: healthColor.opacity(0.25), radius: 6, y: 2)
                }

                Text(snap.macModelName)
                    .font(.caption)
                    .foregroundStyle(isLight ? inkSecondary : Color(red: 0.72, green: 0.82, blue: 0.96).opacity(0.82))
            }

            Spacer()

            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color(red: 0.25, green: 0.72, blue: 1.0).opacity(0.38),
                                Color(red: 0.08, green: 0.22, blue: 0.55).opacity(0.55),
                                Color(red: 0.03, green: 0.08, blue: 0.22).opacity(0.85)
                            ],
                            center: UnitPoint(x: 0.34, y: 0.26),
                            startRadius: 2,
                            endRadius: 28
                        )
                    )
                    .frame(width: 48, height: 48)
                    .overlay(
                        Circle()
                            .stroke(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(0.55),
                                        Color(red: 0.42, green: 0.82, blue: 1.0).opacity(0.25),
                                        Color.black.opacity(0.45)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 1.2
                            )
                    )
                    .shadow(color: Color(red: 0.16, green: 0.58, blue: 1.0).opacity(0.35), radius: 10, y: 4)
                    .shadow(color: Color.black.opacity(0.45), radius: 4, y: 3)

                Ellipse()
                    .fill(
                        LinearGradient(
                            colors: [Color.white.opacity(0.34), Color.clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 28, height: 12)
                    .offset(y: -14)

                Image(systemName: "laptopcomputer")
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color.white, Color(red: 0.55, green: 0.88, blue: 1.0)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .shadow(color: Color.black.opacity(0.45), radius: 2, y: 2)
            }
        }
    }

    private var healthColor: Color {
        switch snap.healthStatus {
        case .good:
            return Color(red: 0.34, green: 0.92, blue: 0.90)
        case .attention:
            return Color(red: 1.0, green: 0.72, blue: 0.30)
        case .critical:
            return Color(red: 1.0, green: 0.44, blue: 0.48)
        }
    }

    private var telemetryGrid: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                storageCard
                memoryCard
            }
            HStack(spacing: 10) {
                batteryCard
                cpuCard
            }
            HStack(spacing: 10) {
                networkCard
                connectedDevicesCard
            }
        }
    }

    private var storageCard: some View {
        glassCard {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 7) {
                    mini3DIcon("internaldrive.fill", accent: Color(red: 0.32, green: 0.76, blue: 1.0))
                    Text("Macintosh HD")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(inkPrimary)
                        .lineLimit(1)
                }

                Text("\(viewModel.t("Tersedia", "Available")): \(ByteFormatting.string(from: snap.diskSpace.availableBytes))")
                    .font(.caption)
                    .foregroundStyle(storageStatusColor)
                    .monospacedDigit()

                miniGauge(fraction: snap.diskSpace.usedFraction, tint: storageGaugeTint)

                Spacer(minLength: 0)

                HStack {
                    Spacer()
                    miniGlassButton(viewModel.t("Bebaskan", "Free Up")) {
                        openMainApp()
                        if !viewModel.hasScannedOnce && !viewModel.isScanning {
                            viewModel.startDeepScan()
                        }
                    }
                }
            }
        }
    }

    private var storageStatusColor: Color {
        if snap.diskSpace.availableBytes < 15_000_000_000 {
            return palette.spatialRed
        }
        if snap.diskSpace.availableBytes < 35_000_000_000 {
            return palette.spatialOrange
        }
        return inkPrimary.opacity(0.84)
    }

    private var storageGaugeTint: Color {
        if snap.diskSpace.usedFraction > 0.88 { return Color(red: 1.0, green: 0.44, blue: 0.48) }
        if snap.diskSpace.usedFraction > 0.75 { return Color(red: 1.0, green: 0.70, blue: 0.28) }
        return Color(red: 0.32, green: 0.82, blue: 1.0)
    }

    private var memoryCard: some View {
        glassCard {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 7) {
                    mini3DIcon("memorychip", accent: Color(red: 0.36, green: 0.86, blue: 0.96))
                    Text("Memory")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(inkPrimary)
                }

                HStack(spacing: 4) {
                    Text("\(viewModel.t("Tekanan", "Pressure")): \(snap.memory.pressurePercent)%")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(memoryColor)
                        .monospacedDigit()
                    Spacer()
                }

                miniGauge(fraction: Double(snap.memory.pressurePercent) / 100.0, tint: memoryColor)

                HStack {
                    if let msg = viewModel.memoryActionMessage {
                        Text(msg)
                            .font(.caption2)
                            .foregroundStyle(Color(red: 0.62, green: 0.88, blue: 1.0))
                            .lineLimit(1)
                    } else {
                        Text("\(ByteFormatting.string(from: snap.memory.usedBytes)) / \(ByteFormatting.string(from: snap.memory.totalBytes))")
                            .font(.caption2)
                            .foregroundStyle(inkSecondary)
                            .lineLimit(1)
                            .monospacedDigit()
                    }
                    Spacer(minLength: 4)
                    if viewModel.isPurgingMemory {
                        ProgressView()
                            .controlSize(.mini)
                    } else {
                        miniGlassButton(viewModel.t("Bebaskan", "Free Up")) {
                            viewModel.freeUpMemory()
                        }
                    }
                }
            }
        }
    }

    private var memoryColor: Color {
        if snap.memory.pressurePercent >= 85 { return Color(red: 1.0, green: 0.48, blue: 0.52) }
        if snap.memory.pressurePercent >= 65 { return Color(red: 1.0, green: 0.72, blue: 0.30) }
        return Color(red: 0.34, green: 0.92, blue: 0.76)
    }

    private var batteryCard: some View {
        glassCard {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 7) {
                    mini3DIcon(
                        snap.battery.isCharging ? "battery.100.bolt" : "battery.75",
                        accent: Color(red: 0.30, green: 0.90, blue: 0.72)
                    )
                    Text("Battery")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(inkPrimary)
                    Spacer()
                    if snap.battery.isPresent {
                        Text("\(snap.battery.percent)%")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(inkPrimary)
                            .monospacedDigit()
                    }
                }

                Text(snap.battery.statusText)
                    .font(.caption)
                    .foregroundStyle(inkSecondary)
                    .lineLimit(1)

                if snap.battery.isPresent {
                    miniGauge(
                        fraction: Double(snap.battery.percent) / 100.0,
                        tint: snap.battery.percent <= 20
                            ? Color(red: 1.0, green: 0.50, blue: 0.40)
                            : Color(red: 0.34, green: 0.92, blue: 0.74)
                    )
                }

                if let health = snap.battery.healthPercent {
                    Text("\(viewModel.t("Kesehatan", "Health")): \(health)%")
                        .font(.caption2)
                        .foregroundStyle(inkTertiary)
                        .monospacedDigit()
                }
            }
        }
    }

    private var cpuCard: some View {
        glassCard {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 7) {
                    mini3DIcon("cpu", accent: Color(red: 0.38, green: 0.72, blue: 1.0))
                    Text("CPU")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(inkPrimary)
                    Spacer()
                    Text(snap.cpu.thermalLevel.title)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(thermalColor)
                }

                Text("\(viewModel.t("Beban", "Load")): \(snap.cpu.loadPercent)%")
                    .font(.caption)
                    .foregroundStyle(inkSecondary)
                    .monospacedDigit()

                miniGauge(fraction: Double(snap.cpu.loadPercent) / 100.0, tint: thermalColor)

                HStack {
                    Text("\(snap.cpu.coreCount) Core")
                        .font(.caption2)
                        .foregroundStyle(inkTertiary)
                    Spacer()
                    miniGlassButton(viewModel.t("Proses", "Processes")) {
                        viewModel.selectedSection = .performance
                        openMainApp()
                    }
                }
            }
        }
    }

    private var thermalColor: Color {
        switch snap.cpu.thermalLevel {
        case .nominal:
            return Color(red: 0.34, green: 0.92, blue: 0.76)
        case .fair:
            return Color.yellow
        case .serious:
            return Color(red: 1.0, green: 0.72, blue: 0.30)
        case .critical:
            return Color(red: 1.0, green: 0.44, blue: 0.48)
        }
    }

    private var networkCard: some View {
        glassCard {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 7) {
                    mini3DIcon(
                        snap.network.isConnected ? "wifi" : "wifi.slash",
                        accent: Color(red: 0.28, green: 0.80, blue: 1.0)
                    )
                    Text("Wi-Fi")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(inkPrimary)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("↑ \(SystemMonitorService.formatThroughput(bytesPerSec: snap.network.uploadBytesPerSec))")
                    Text("↓ \(SystemMonitorService.formatThroughput(bytesPerSec: snap.network.downloadBytesPerSec))")
                }
                .font(.caption)
                .foregroundStyle(inkSecondary)
                .monospacedDigit()

                if let speed = viewModel.speedTestResult {
                    Text(String(format: "↓%.0f / ↑%.0f Mbps", speed.downloadMbps, speed.uploadMbps))
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(Color(red: 0.34, green: 0.92, blue: 0.94))
                        .monospacedDigit()
                } else if let err = viewModel.speedTestError {
                    Text(err)
                        .font(.caption2)
                        .foregroundStyle(.orange)
                        .lineLimit(1)
                }

                Spacer(minLength: 2)

                HStack {
                    Spacer()
                    if viewModel.isRunningSpeedTest {
                        HStack(spacing: 4) {
                            ProgressView()
                                .controlSize(.mini)
                            Text(viewModel.t("Menguji...", "Testing..."))
                                .font(.caption2)
                                .foregroundStyle(inkSecondary)
                        }
                    } else {
                        miniGlassButton(viewModel.t("Tes Kecepatan", "Speed Test")) {
                            viewModel.runSpeedTest()
                        }
                    }
                }
            }
        }
    }

    private var connectedDevicesCard: some View {
        glassCard {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 7) {
                    mini3DIcon("dot.radiowaves.left.and.right", accent: Color(red: 0.42, green: 0.76, blue: 1.0))
                    Text(viewModel.t("Perangkat", "Devices"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(inkPrimary)
                        .lineLimit(1)
                }

                if snap.connectedDevices.isEmpty {
                    Text(viewModel.t("Tidak ada perangkat Bluetooth dengan info baterai.", "No Bluetooth devices with battery info."))
                        .font(.caption2)
                        .foregroundStyle(inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(snap.connectedDevices.prefix(3)) { device in
                            HStack(spacing: 5) {
                                Image(systemName: "wave.3.right")
                                    .font(.caption2)
                                    .foregroundStyle(palette.spatialBlue)
                                Text(device.name)
                                    .font(.caption)
                                    .foregroundStyle(inkPrimary)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                Spacer(minLength: 4)
                                Text("\(device.batteryPercent)%")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(inkPrimary)
                                    .monospacedDigit()
                            }
                        }
                    }
                }

                Spacer(minLength: 0)
            }
        }
    }

    private var instantBoostBar: some View {
        HStack(spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.16, green: 0.66, blue: 0.98).opacity(0.45),
                                Color(red: 0.06, green: 0.25, blue: 0.58).opacity(0.65)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 32, height: 32)
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .stroke(
                                LinearGradient(
                                    colors: [Color.white.opacity(0.55), Color.cyan.opacity(0.25), Color.black.opacity(0.35)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 1
                            )
                    )
                    .shadow(color: Color.cyan.opacity(0.32), radius: 6, y: 2)

                Image(systemName: viewModel.isBoosting ? "bolt.circle.fill" : "bolt.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color.white, Color(red: 0.45, green: 0.94, blue: 1.0)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(viewModel.t("Instan Boost Performa", "Instant Performance Boost"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(inkPrimary)

                if viewModel.isBoosting {
                    Text(viewModel.boostStatusText.isEmpty ? viewModel.t("Menyegarkan sistem...", "Refreshing system...") : viewModel.boostStatusText)
                        .font(.caption2)
                        .foregroundStyle(inkSecondary)
                        .lineLimit(1)
                } else if let boost = viewModel.lastBoostResult {
                    if boost.wasCancelled {
                        Text(viewModel.t("Dibatalkan oleh pengguna.", "Cancelled by user."))
                            .font(.caption2)
                            .foregroundStyle(palette.spatialOrange)
                            .lineLimit(1)
                    } else {
                        Text(
                            boost.memoryFreedBytes > 0
                                ? "RAM +\(ByteFormatting.string(from: boost.memoryFreedBytes)) • \(viewModel.t("Sistem segar", "System refreshed"))"
                                : "\(viewModel.t("RAM & DNS disegarkan", "RAM & DNS refreshed")) (\(String(format: "%.1fs", boost.durationSeconds)))"
                        )
                        .font(.caption2)
                        .foregroundStyle(palette.spatialGreen)
                        .lineLimit(1)
                    }
                } else {
                    Text(viewModel.t("Segarkan RAM, DNS & QuickLook dalam 1 klik", "Refresh RAM, DNS & QuickLook in 1 click"))
                        .font(.caption2)
                        .foregroundStyle(inkSecondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            if viewModel.isBoosting {
                ProgressView()
                    .controlSize(.small)
            } else {
                glossy3DButton(
                    "Boost",
                    topColor: Color(red: 0.16, green: 0.72, blue: 0.98),
                    bottomColor: Color(red: 0.09, green: 0.36, blue: 0.82),
                    disabled: false
                ) {
                    viewModel.runInstantBoost()
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(.ultraThinMaterial)
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: isLight
                                ? [Color.white.opacity(0.68), Color.white.opacity(0.46)]
                                : [
                                    Color(red: 0.18, green: 0.58, blue: 0.96).opacity(0.24),
                                    Color(red: 0.05, green: 0.16, blue: 0.40).opacity(0.45)
                                ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            }
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: isLight
                            ? [Color.white.opacity(0.88), Color.white.opacity(0.35), Color.black.opacity(0.08)]
                            : [
                                Color.white.opacity(0.45),
                                Color(red: 0.28, green: 0.84, blue: 1.0).opacity(0.32),
                                Color.black.opacity(0.35)
                            ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.1
                )
        )
        .shadow(color: Color.black.opacity(isLight ? 0.09 : 0.35), radius: 10, y: 5)
        .shadow(color: Color(red: 0.10, green: 0.56, blue: 0.96).opacity(isLight ? 0.08 : 0.18), radius: 8, y: 2)
    }

    private var recommendationSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(viewModel.t("Rekomendasi Hari Ini", "Today's Recommendation"))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(isLight ? inkPrimary : Color(red: 0.82, green: 0.90, blue: 1.0).opacity(0.92))

            HStack(alignment: .center, spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.07, green: 0.72, blue: 0.82),
                                    Color(red: 0.11, green: 0.42, blue: 0.86),
                                    Color(red: 0.10, green: 0.22, blue: 0.62)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 42, height: 42)
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .stroke(
                                    LinearGradient(
                                        colors: [Color.white.opacity(0.55), Color.white.opacity(0.10), Color.black.opacity(0.35)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ),
                                    lineWidth: 1.1
                                )
                        )
                        .shadow(color: Color(red: 0.10, green: 0.56, blue: 0.94).opacity(0.35), radius: 8, y: 3)

                    Image(systemName: "sparkles.rectangle.stack.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
                }

                VStack(alignment: .leading, spacing: 4) {
                    if let detected = viewModel.pendingTrashedApp {
                        Text(viewModel.t("Sisa \(detected.appName) terdeteksi", "\(detected.appName) leftovers detected"))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(inkPrimary)
                        Text(viewModel.t(
                            "\(detected.leftoverFiles.count) file sisa (\(ByteFormatting.string(from: detected.totalLeftoverBytes))) masih ada di ~/Library.",
                            "\(detected.leftoverFiles.count) leftover files (\(ByteFormatting.string(from: detected.totalLeftoverBytes))) remain in ~/Library."
                        ))
                        .font(.caption)
                        .foregroundStyle(inkSecondary)
                    } else if viewModel.isScanning {
                        Text(viewModel.t("Sedang memindai Mac...", "Scanning Mac..."))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(inkPrimary)
                        Text(viewModel.scanStatusText)
                            .font(.caption)
                            .foregroundStyle(inkSecondary)
                    } else if viewModel.isCleaning {
                        Text("\(viewModel.t("Membersihkan", "Cleaning")) \(viewModel.cleanProgressCount)/\(viewModel.cleanTotalCount)...")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(inkPrimary)
                    } else if viewModel.hasScannedOnce && viewModel.selectedSafeTrashItemsCount > 0 {
                        Text("\(ByteFormatting.string(from: viewModel.selectedSafeTrashBytes)) \(viewModel.t("siap dibersihkan", "ready to clean"))")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(inkPrimary)
                            .monospacedDigit()
                        Text(viewModel.t(
                            "\(viewModel.selectedSafeTrashItemsCount) item aman bisa langsung dipindahkan ke Trash.",
                            "\(viewModel.selectedSafeTrashItemsCount) safe items can be moved to Trash right away."
                        ))
                        .font(.caption)
                        .foregroundStyle(inkSecondary)
                    } else {
                        Text(viewModel.t("Waktunya merawat Mac kamu!", "Time to care for your Mac!"))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(inkPrimary)
                        Text(viewModel.t(
                            "Jalankan Deep Scan rutin untuk menjaga storage & performa tetap lega.",
                            "Run a regular Deep Scan to keep storage and performance healthy."
                        ))
                        .font(.caption)
                        .foregroundStyle(inkSecondary)
                    }

                    HStack {
                        Spacer()
                        if viewModel.pendingTrashedApp != nil {
                            glossy3DButton(
                                viewModel.t("Tinjau & Bersihkan", "Review & Clean"),
                                topColor: Color(red: 0.98, green: 0.64, blue: 0.20),
                                bottomColor: Color(red: 0.80, green: 0.38, blue: 0.10),
                                disabled: false
                            ) {
                                openMainApp()
                                viewModel.openTrashedAppCleanupSheet()
                            }
                        } else if viewModel.hasScannedOnce && viewModel.selectedSafeTrashItemsCount > 0 && !viewModel.isScanning {
                            glossy3DButton(
                                viewModel.t("Bersihkan Aman", "Safe Clean"),
                                topColor: Color(red: 0.16, green: 0.72, blue: 0.98),
                                bottomColor: Color(red: 0.09, green: 0.36, blue: 0.82),
                                disabled: false
                            ) {
                                viewModel.quickMoveToTrashFromMenuBar()
                            }
                        } else {
                            glossy3DButton(
                                viewModel.t("Jalankan Deep Scan", "Run Deep Scan"),
                                topColor: Color(red: 0.22, green: 0.44, blue: 0.84),
                                bottomColor: Color(red: 0.10, green: 0.22, blue: 0.52),
                                disabled: viewModel.isScanning || viewModel.isCleaning
                            ) {
                                viewModel.startDeepScan()
                            }
                        }
                    }
                }
            }
            .padding(12)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(.ultraThinMaterial)
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: isLight
                                    ? [Color.white.opacity(0.68), Color.white.opacity(0.46)]
                                    : [
                                        Color.white.opacity(0.13),
                                        Color(red: 0.08, green: 0.20, blue: 0.46).opacity(0.24),
                                        Color(red: 0.03, green: 0.08, blue: 0.22).opacity(0.42)
                                    ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: isLight
                                ? [Color.white.opacity(0.88), Color.white.opacity(0.35), Color.black.opacity(0.08)]
                                : [
                                    Color.white.opacity(0.38),
                                    Color(red: 0.52, green: 0.78, blue: 1.0).opacity(0.16),
                                    Color.black.opacity(0.38)
                                ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.1
                    )
            )
            .shadow(color: Color.black.opacity(isLight ? 0.09 : 0.34), radius: 10, y: 5)
            .shadow(color: Color.black.opacity(isLight ? 0.04 : 0.22), radius: 2, y: 1)

            if let loginMsg = viewModel.launchAtLoginMessage {
                Text(loginMsg)
                    .font(.caption2)
                    .foregroundStyle(.orange)
            }
            if let trashMsg = viewModel.trashMenuBarMessage {
                Text(trashMsg)
                    .font(.caption2)
                    .foregroundStyle(Color(red: 0.36, green: 0.94, blue: 0.78))
            }
        }
    }

    private var footerBar: some View {
        HStack {
            Button {
                viewModel.selectedSection = .uninstaller
                openMainApp()
            } label: {
                Image(systemName: "shippingbox.and.arrow.backward")
                    .font(.body)
                    .foregroundStyle(inkPrimary.opacity(0.86))
            }
            .buttonStyle(.borderless)
            .help(viewModel.t("Buka Uninstall Aplikasi", "Open App Uninstaller"))

            Spacer()

            Button(viewModel.t("Buka NataClean", "Open NataClean")) {
                openMainApp()
            }
            .buttonStyle(.borderless)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(inkPrimary)

            Spacer()

            Menu {
                Button {
                    viewModel.selectedSection = .performance
                    openMainApp()
                } label: {
                    Label(viewModel.t("Performa & Boost", "Performance & Boost"), systemImage: "bolt.fill")
                }

                Button {
                    viewModel.startQuickScan()
                } label: {
                    Label(viewModel.t("Scan Cepat (Harian)", "Quick Scan (Daily)"), systemImage: "bolt.badge.clock")
                }

                Button {
                    viewModel.quickEmptyTrash()
                } label: {
                    Label(
                        viewModel.isEmptyingTrashFromMenuBar
                            ? viewModel.t("Mengosongkan Trash...", "Emptying Trash...")
                            : viewModel.t("Kosongkan Trash", "Empty Trash"),
                        systemImage: "trash"
                    )
                }
                .disabled(viewModel.isEmptyingTrashFromMenuBar)

                Button {
                    viewModel.selectedSection = .uninstaller
                    openMainApp()
                } label: {
                    Label(viewModel.t("Uninstall Aplikasi", "App Uninstaller"), systemImage: "shippingbox.and.arrow.backward")
                }

                Button {
                    viewModel.selectedSection = .spaceLens
                    openMainApp()
                } label: {
                    Label("Space Lens", systemImage: "square.grid.2x2")
                }

                Button {
                    viewModel.selectedSection = .duplicates
                    openMainApp()
                } label: {
                    Label(viewModel.t("File Duplikat", "Duplicate Files"), systemImage: "doc.on.doc")
                }

                Button {
                    viewModel.selectedSection = .devArtifacts
                    openMainApp()
                } label: {
                    Label(viewModel.t("Dev & Proyek", "Dev & Projects"), systemImage: "hammer.circle")
                }

                Divider()

                Button {
                    viewModel.trashWatcherEnabled.toggle()
                } label: {
                    Label(
                        viewModel.trashWatcherEnabled
                            ? viewModel.t("Nonaktifkan Smart Trash Watcher", "Disable Smart Trash Watcher")
                            : viewModel.t("Aktifkan Smart Trash Watcher", "Enable Smart Trash Watcher"),
                        systemImage: viewModel.trashWatcherEnabled ? "checkmark.circle.fill" : "eye"
                    )
                }

                Button {
                    viewModel.toggleLaunchAtLogin()
                } label: {
                    Label(
                        viewModel.isLaunchAtLoginEnabled
                            ? viewModel.t("Nonaktifkan Jalankan saat Login", "Disable Launch at Login")
                            : viewModel.t("Jalankan saat Login", "Launch at Login"),
                        systemImage: viewModel.isLaunchAtLoginEnabled ? "checkmark.circle.fill" : "power"
                    )
                }

                Button {
                    viewModel.selectedSection = .settings
                    openMainApp()
                } label: {
                    Label(viewModel.t("Pengaturan...", "Settings..."), systemImage: "gearshape")
                }

                Button {
                    viewModel.selectedSection = .settings
                    openMainApp()
                    viewModel.checkForUpdates()
                } label: {
                    Label(viewModel.t("Periksa Pembaruan...", "Check for Updates..."), systemImage: "arrow.triangle.2.circlepath")
                }

                Divider()

                Button("NataClean v\(AppVersion.current)") {}
                    .disabled(true)

                Button(viewModel.t("Keluar NataClean", "Quit NataClean")) {
                    NSApp.terminate(nil)
                }
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.body)
                    .foregroundStyle(inkPrimary.opacity(0.86))
            }
            .menuStyle(.borderlessButton)
            .frame(width: 24)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            Capsule()
                .fill(isLight ? Color.white.opacity(0.56) : Color.white.opacity(0.08))
                .overlay(
                    Capsule()
                        .stroke(
                            LinearGradient(
                                colors: isLight
                                    ? [Color.white.opacity(0.85), Color.black.opacity(0.10)]
                                    : [Color.white.opacity(0.28), Color.black.opacity(0.32)],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 1
                        )
                )
        )
        .shadow(color: Color.black.opacity(isLight ? 0.10 : 0.25), radius: 6, y: 3)
    }

    private func glassCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(11)
            .frame(maxWidth: .infinity, minHeight: 92, alignment: .topLeading)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(.ultraThinMaterial)

                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: isLight
                                    ? [Color.white.opacity(0.68), Color.white.opacity(0.46)]
                                    : [
                                        Color.white.opacity(0.15),
                                        Color(red: 0.08, green: 0.22, blue: 0.50).opacity(0.18),
                                        Color(red: 0.02, green: 0.07, blue: 0.20).opacity(0.38)
                                    ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: isLight
                                ? [Color.white.opacity(0.88), Color.white.opacity(0.35), Color.black.opacity(0.08)]
                                : [
                                    Color.white.opacity(0.42),
                                    Color(red: 0.50, green: 0.78, blue: 1.0).opacity(0.16),
                                    Color.black.opacity(0.40)
                                ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.1
                    )
            )
            .shadow(color: Color.black.opacity(isLight ? 0.09 : 0.34), radius: 10, y: 6)
            .shadow(color: Color.black.opacity(isLight ? 0.05 : 0.24), radius: 2, y: 1)
    }

    private func mini3DIcon(_ systemName: String, accent: Color) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            accent.opacity(0.36),
                            Color(red: 0.06, green: 0.16, blue: 0.42).opacity(0.75)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 24, height: 24)
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .stroke(
                            LinearGradient(
                                colors: [Color.white.opacity(0.48), Color.black.opacity(0.32)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 0.9
                        )
                )
                .shadow(color: Color.black.opacity(0.30), radius: 3, y: 2)

            Image(systemName: systemName)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(
                    LinearGradient(
                        colors: [Color.white, accent.opacity(0.92)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
        }
    }

    private func miniGauge(fraction: Double, tint: Color) -> some View {
        let clamped = min(1.0, max(0.04, fraction))
        return GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.black.opacity(0.34))
                    .overlay(
                        Capsule()
                            .stroke(Color.white.opacity(0.10), lineWidth: 0.6)
                    )

                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [tint.opacity(0.95), tint.opacity(0.65)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: max(6, proxy.size.width * clamped))
                    .shadow(color: tint.opacity(0.45), radius: 4, y: 1)
            }
        }
        .frame(height: 5)
    }

    private func miniGlassButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(isLight ? palette.spatialBlue : Color(red: 0.56, green: 0.88, blue: 1.0))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: isLight
                                    ? [Color.white.opacity(0.82), Color.white.opacity(0.62)]
                                    : [Color.white.opacity(0.14), Color(red: 0.12, green: 0.34, blue: 0.68).opacity(0.28)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .overlay(
                            Capsule()
                                .stroke(
                                    LinearGradient(
                                        colors: isLight
                                            ? [Color.white.opacity(0.95), Color.black.opacity(0.08)]
                                            : [Color.white.opacity(0.34), Color.black.opacity(0.30)],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    ),
                                    lineWidth: 0.8
                                )
                        )
                )
                .shadow(color: Color.black.opacity(isLight ? 0.08 : 0.25), radius: 3, y: 1)
        }
        .buttonStyle(.plain)
    }

    private func glossy3DButton(
        _ title: String,
        topColor: Color,
        bottomColor: Color,
        disabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(disabled ? 0.55 : 1.0))
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [topColor.opacity(disabled ? 0.45 : 1.0), bottomColor.opacity(disabled ? 0.45 : 1.0)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .overlay(
                            Capsule()
                                .stroke(
                                    LinearGradient(
                                        colors: [Color.white.opacity(0.55), Color.black.opacity(0.30)],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    ),
                                    lineWidth: 1
                                )
                        )
                )
                .shadow(color: topColor.opacity(disabled ? 0.0 : 0.36), radius: 6, y: 3)
                .shadow(color: Color.black.opacity(0.35), radius: 2, y: 1)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }

    private func openMainApp() {
        WindowCoordinator.shared.reopenMainWindow()
    }
}

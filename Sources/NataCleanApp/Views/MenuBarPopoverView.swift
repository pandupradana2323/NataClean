import AppKit
import NataCleanCore
import SwiftUI

struct MenuBarPopoverView: View {
    @Bindable var viewModel: AppViewModel
    @Environment(\.openWindow) private var openWindow

    private var snap: SystemSnapshot {
        viewModel.systemSnapshot
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            headerSection
            telemetryGrid
            instantBoostBar
            recommendationSection
            footerBar
        }
        .padding(16)
        .frame(width: 382)
        .background(
            LinearGradient(
                colors: [
                    Color(red: 0.14, green: 0.08, blue: 0.34),
                    Color(red: 0.21, green: 0.10, blue: 0.42),
                    Color(red: 0.09, green: 0.11, blue: 0.27)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .preferredColorScheme(.dark)
        .onAppear {
            WindowCoordinator.shared.registerOpenWindow {
                openWindow(id: "main")
            }
            viewModel.refreshMonitorNow()
        }
    }

    private var headerSection: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text("Mac Health:")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white)
                    Text(snap.healthStatus.title)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(healthColor)
                }
                Text(snap.macModelName)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.68))
            }

            Spacer()

            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color.cyan.opacity(0.45), Color.clear],
                            center: .center,
                            startRadius: 2,
                            endRadius: 26
                        )
                    )
                    .frame(width: 48, height: 48)
                Image(systemName: "laptopcomputer")
                    .font(.system(size: 26, weight: .medium))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color.cyan, Color(red: 0.55, green: 0.85, blue: 1.0)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            }
        }
    }

    private var healthColor: Color {
        switch snap.healthStatus {
        case .good:
            return Color(red: 0.34, green: 0.90, blue: 0.92)
        case .attention:
            return Color.orange
        case .critical:
            return Color(red: 1.0, green: 0.42, blue: 0.46)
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
                HStack(spacing: 6) {
                    Image(systemName: "internaldrive.fill")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.75))
                    Text("Macintosh HD")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                }

                Text("Tersedia: \(ByteFormatting.string(from: snap.diskSpace.availableBytes))")
                    .font(.caption)
                    .foregroundStyle(storageStatusColor)
                    .monospacedDigit()

                Spacer(minLength: 2)

                HStack {
                    Spacer()
                    Button("Bebaskan") {
                        openMainApp()
                        if !viewModel.hasScannedOnce && !viewModel.isScanning {
                            viewModel.startDeepScan()
                        }
                    }
                    .buttonStyle(.plain)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color(red: 0.45, green: 0.78, blue: 1.0))
                }
            }
        }
    }

    private var storageStatusColor: Color {
        if snap.diskSpace.availableBytes < 15_000_000_000 {
            return Color(red: 1.0, green: 0.48, blue: 0.52)
        }
        if snap.diskSpace.availableBytes < 35_000_000_000 {
            return Color.orange
        }
        return .white.opacity(0.78)
    }

    private var memoryCard: some View {
        glassCard {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "memorychip")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.75))
                    Text("Memory")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                }

                Text("Tekanan: \(snap.memory.pressurePercent)%")
                    .font(.caption)
                    .foregroundStyle(memoryColor)
                    .monospacedDigit()

                if let msg = viewModel.memoryActionMessage {
                    Text(msg)
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(1)
                } else {
                    Text("\(ByteFormatting.string(from: snap.memory.usedBytes)) / \(ByteFormatting.string(from: snap.memory.totalBytes))")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.6))
                        .monospacedDigit()
                }

                HStack {
                    Spacer()
                    if viewModel.isPurgingMemory {
                        ProgressView()
                            .controlSize(.mini)
                    } else {
                        Button("Bebaskan") {
                            viewModel.freeUpMemory()
                        }
                        .buttonStyle(.plain)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color(red: 0.45, green: 0.78, blue: 1.0))
                    }
                }
            }
        }
    }

    private var memoryColor: Color {
        if snap.memory.pressurePercent >= 85 { return Color(red: 1.0, green: 0.48, blue: 0.52) }
        if snap.memory.pressurePercent >= 65 { return Color.orange }
        return Color(red: 0.45, green: 0.90, blue: 0.72)
    }

    private var batteryCard: some View {
        glassCard {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: snap.battery.isCharging ? "battery.100.bolt" : "battery.75")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.75))
                    Text("Battery")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                    Spacer()
                    if snap.battery.isPresent {
                        Text("\(snap.battery.percent)%")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .monospacedDigit()
                    }
                }

                Text(snap.battery.statusText)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(1)

                if let health = snap.battery.healthPercent {
                    Text("Kesehatan: \(health)%")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.55))
                        .monospacedDigit()
                }
            }
        }
    }

    private var cpuCard: some View {
        glassCard {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: "cpu")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.75))
                    Text("CPU")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                    Spacer()
                    Text(snap.cpu.thermalLevel.title)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(thermalColor)
                }

                Text("Beban: \(snap.cpu.loadPercent)%")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.78))
                    .monospacedDigit()

                HStack {
                    Text("\(snap.cpu.coreCount) Core")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.55))
                    Spacer()
                    Button("Proses") {
                        viewModel.selectedSection = .performance
                        openMainApp()
                    }
                    .buttonStyle(.plain)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color(red: 0.45, green: 0.78, blue: 1.0))
                }
            }
        }
    }

    private var thermalColor: Color {
        switch snap.cpu.thermalLevel {
        case .nominal:
            return Color(red: 0.45, green: 0.90, blue: 0.72)
        case .fair:
            return Color.yellow
        case .serious:
            return Color.orange
        case .critical:
            return Color(red: 1.0, green: 0.42, blue: 0.46)
        }
    }

    private var networkCard: some View {
        glassCard {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Image(systemName: snap.network.isConnected ? "wifi" : "wifi.slash")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.75))
                    Text("Wi-Fi")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("↑ \(SystemMonitorService.formatThroughput(bytesPerSec: snap.network.uploadBytesPerSec))")
                    Text("↓ \(SystemMonitorService.formatThroughput(bytesPerSec: snap.network.downloadBytesPerSec))")
                }
                .font(.caption)
                .foregroundStyle(.white.opacity(0.78))
                .monospacedDigit()

                if let speed = viewModel.speedTestResult {
                    Text(String(format: "↓%.0f / ↑%.0f Mbps", speed.downloadMbps, speed.uploadMbps))
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(Color(red: 0.34, green: 0.90, blue: 0.92))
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
                            Text("Menguji...")
                                .font(.caption2)
                                .foregroundStyle(.white.opacity(0.7))
                        }
                    } else {
                        Button("Tes Kecepatan") {
                            viewModel.runSpeedTest()
                        }
                        .buttonStyle(.plain)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color(red: 0.45, green: 0.78, blue: 1.0))
                    }
                }
            }
        }
    }

    private var connectedDevicesCard: some View {
        glassCard {
            VStack(alignment: .leading, spacing: 6) {
                Text("Perangkat Terhubung")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                if snap.connectedDevices.isEmpty {
                    Text("Tidak ada perangkat Bluetooth dengan info baterai.")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.6))
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(snap.connectedDevices.prefix(3)) { device in
                            HStack(spacing: 5) {
                                Image(systemName: "wave.3.right")
                                    .font(.caption2)
                                    .foregroundStyle(Color(red: 0.55, green: 0.80, blue: 1.0))
                                Text(device.name)
                                    .font(.caption)
                                    .foregroundStyle(.white.opacity(0.86))
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                Spacer(minLength: 4)
                                Text("\(device.batteryPercent)%")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.white.opacity(0.92))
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
        HStack(spacing: 10) {
            Image(systemName: viewModel.isBoosting ? "bolt.circle.fill" : "bolt.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color(red: 0.34, green: 0.90, blue: 0.92))

            VStack(alignment: .leading, spacing: 2) {
                Text("Instan Boost Performa")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)

                if viewModel.isBoosting {
                    Text(viewModel.boostStatusText.isEmpty ? "Menyegarkan sistem..." : viewModel.boostStatusText)
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.72))
                        .lineLimit(1)
                } else if let boost = viewModel.lastBoostResult {
                    if boost.wasCancelled {
                        Text("Dibatalkan oleh pengguna.")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                            .lineLimit(1)
                    } else {
                        Text(
                            boost.memoryFreedBytes > 0
                                ? "RAM +\(ByteFormatting.string(from: boost.memoryFreedBytes)) • Sistem segar"
                                : "RAM & DNS disegarkan (\(String(format: "%.1fs", boost.durationSeconds)))"
                        )
                        .font(.caption2)
                        .foregroundStyle(Color(red: 0.45, green: 0.90, blue: 0.72))
                        .lineLimit(1)
                    }
                } else {
                    Text("Segarkan RAM, DNS & QuickLook dalam 1 klik")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.68))
                        .lineLimit(1)
                }
            }

            Spacer()

            if viewModel.isBoosting {
                ProgressView()
                    .controlSize(.small)
            } else {
                Button("Boost") {
                    viewModel.runInstantBoost()
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.cyan.opacity(0.35))
                .controlSize(.small)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.cyan.opacity(0.28), lineWidth: 1)
        )
    }

    private var recommendationSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Rekomendasi Hari Ini")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white.opacity(0.88))

            HStack(alignment: .center, spacing: 12) {
                Image(systemName: "sparkles.rectangle.stack.fill")
                    .font(.system(size: 26))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color.pink, Color.cyan],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )

                VStack(alignment: .leading, spacing: 4) {
                    if viewModel.isScanning {
                        Text("Sedang memindai Mac...")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                        Text(viewModel.scanStatusText)
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.7))
                    } else if viewModel.isCleaning {
                        Text("Membersihkan \(viewModel.cleanProgressCount)/\(viewModel.cleanTotalCount)...")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                    } else if viewModel.hasScannedOnce && viewModel.selectedSafeTrashItemsCount > 0 {
                        Text("\(ByteFormatting.string(from: viewModel.selectedSafeTrashBytes)) siap dibersihkan")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .monospacedDigit()
                        Text("\(viewModel.selectedSafeTrashItemsCount) item aman bisa langsung dipindahkan ke Trash.")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.7))
                    } else {
                        Text("Waktunya merawat Mac kamu!")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                        Text("Jalankan Deep Scan rutin untuk menjaga storage & performa tetap lega.")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.7))
                    }

                    HStack {
                        Spacer()
                        if viewModel.hasScannedOnce && viewModel.selectedSafeTrashItemsCount > 0 && !viewModel.isScanning {
                            Button("Bersihkan Aman") {
                                viewModel.quickMoveToTrashFromMenuBar()
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(Color.white.opacity(0.24))
                            .controlSize(.small)
                        } else {
                            Button("Jalankan Deep Scan") {
                                viewModel.startDeepScan()
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(Color.white.opacity(0.24))
                            .controlSize(.small)
                            .disabled(viewModel.isScanning || viewModel.isCleaning)
                        }
                    }
                }
            }
            .padding(12)
            .background(Color.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.white.opacity(0.14), lineWidth: 1)
            )

            if let loginMsg = viewModel.launchAtLoginMessage {
                Text(loginMsg)
                    .font(.caption2)
                    .foregroundStyle(.orange)
            }
            if let trashMsg = viewModel.trashMenuBarMessage {
                Text(trashMsg)
                    .font(.caption2)
                    .foregroundStyle(Color(red: 0.45, green: 0.90, blue: 0.72))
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
                    .foregroundStyle(.white.opacity(0.8))
            }
            .buttonStyle(.borderless)
            .help("Buka Uninstall Aplikasi")

            Spacer()

            Button("Buka NataClean") {
                openMainApp()
            }
            .buttonStyle(.borderless)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)

            Spacer()

            Menu {
                Button {
                    viewModel.selectedSection = .performance
                    openMainApp()
                } label: {
                    Label("Performa & Boost", systemImage: "bolt.fill")
                }

                Button {
                    viewModel.startQuickScan()
                } label: {
                    Label("Scan Cepat (Harian)", systemImage: "bolt.badge.clock")
                }

                Button {
                    viewModel.quickEmptyTrash()
                } label: {
                    Label(
                        viewModel.isEmptyingTrashFromMenuBar ? "Mengosongkan Trash..." : "Kosongkan Trash",
                        systemImage: "trash"
                    )
                }
                .disabled(viewModel.isEmptyingTrashFromMenuBar)

                Button {
                    viewModel.selectedSection = .uninstaller
                    openMainApp()
                } label: {
                    Label("Uninstall Aplikasi", systemImage: "shippingbox.and.arrow.backward")
                }

                Divider()

                Button {
                    viewModel.toggleLaunchAtLogin()
                } label: {
                    Label(
                        viewModel.isLaunchAtLoginEnabled ? "Nonaktifkan Jalankan saat Login" : "Jalankan saat Login",
                        systemImage: viewModel.isLaunchAtLoginEnabled ? "checkmark.circle.fill" : "power"
                    )
                }

                Button {
                    viewModel.selectedSection = .settings
                    openMainApp()
                } label: {
                    Label("Pengaturan...", systemImage: "gearshape")
                }

                Divider()

                Button("NataClean v3.1.2") {}
                    .disabled(true)

                Button("Keluar NataClean") {
                    NSApp.terminate(nil)
                }
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.body)
                    .foregroundStyle(.white.opacity(0.8))
            }
            .menuStyle(.borderlessButton)
            .frame(width: 24)
        }
        .padding(.top, 2)
    }

    private func glassCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(11)
            .frame(maxWidth: .infinity, minHeight: 84, alignment: .topLeading)
            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.white.opacity(0.14), lineWidth: 1)
            )
    }

    private func openMainApp() {
        WindowCoordinator.shared.reopenMainWindow()
    }
}

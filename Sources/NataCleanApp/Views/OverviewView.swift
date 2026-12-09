import NataCleanCore
import SwiftUI

struct OverviewView: View {
    @Bindable var viewModel: AppViewModel

    private let columns = [
        GridItem(.flexible(), spacing: 14),
        GridItem(.flexible(), spacing: 14)
    ]

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    headerSection
                    diskSpaceCard

                    if viewModel.needsFullDiskAccess {
                        fullDiskAccessBanner
                    }

                    if !viewModel.visibleHealthReminders.isEmpty {
                        healthRemindersSection
                    }

                    sectionTitle("Sampah Harian", subtitle: "Cache aplikasi, log, tempat sampah, dan installer lama")
                    categoryGrid(JunkCategory.dailyCategories)

                    sectionTitle("Deep Clean", subtitle: "Cache browser, aplikasi berat, sampah developer, sisa aplikasi, file besar, dan sistem")
                    categoryGrid(JunkCategory.deepCleanCategories)
                }
                .padding(24)
            }

            if viewModel.hasScannedOnce {
                Divider()
                bottomActionBar
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var headerSection: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text("NataClean")
                    .font(.largeTitle.weight(.bold))
                Text("Bersihkan sampah harian dan lakukan Deep Clean MacBook secara aman.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if viewModel.isScanning {
                Button(role: .destructive) {
                    viewModel.cancelScan()
                } label: {
                    Label("Hentikan Scan", systemImage: "stop.fill")
                }
                .controlSize(.large)
            } else {
                Button {
                    viewModel.selectedSection = .performance
                    viewModel.runInstantBoost()
                } label: {
                    Label(viewModel.isBoosting ? "Boosting..." : "Boost Performa", systemImage: "bolt.fill")
                }
                .controlSize(.large)
                .disabled(viewModel.isBoosting)

                Button {
                    viewModel.startQuickScan()
                } label: {
                    Label("Scan Cepat", systemImage: "bolt.badge.clock")
                }
                .controlSize(.large)

                Button {
                    viewModel.startDeepScan()
                } label: {
                    Label("Deep Scan", systemImage: "sparkles")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
        }
    }

    private var diskSpaceCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Penyimpanan Mac (Macintosh HD)", systemImage: "internaldrive.fill")
                    .font(.headline)
                Spacer()
                if viewModel.isScanning {
                    HStack(spacing: 6) {
                        ProgressView()
                            .controlSize(.small)
                        Text(viewModel.scanStatusText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } else if let lastScan = viewModel.lastScanDate {
                    Text("Terakhir scan: \(lastScan.formatted(date: .omitted, time: .shortened))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            ProgressView(value: viewModel.diskSpace.usedFraction)
                .progressViewStyle(.linear)
                .tint(diskUsageColor)

            HStack {
                Text("Terpakai: \(ByteFormatting.string(from: viewModel.diskSpace.usedBytes))")
                Spacer()
                Text("Tersedia: \(ByteFormatting.string(from: viewModel.diskSpace.availableBytes))")
                    .fontWeight(.medium)
                Spacer()
                Text("Total: \(ByteFormatting.string(from: viewModel.diskSpace.totalBytes))")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .monospacedDigit()
        }
        .padding(16)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    private var diskUsageColor: Color {
        if viewModel.diskSpace.usedFraction > 0.88 { return .red }
        if viewModel.diskSpace.usedFraction > 0.75 { return .orange }
        return .accentColor
    }

    private var fullDiskAccessBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "lock.shield.fill")
                .font(.title2)
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text("Izin Full Disk Access Disarankan")
                    .font(.subheadline.weight(.semibold))
                Text("macOS membatasi akses ke ~/.Trash dan cache Safari tanpa Full Disk Access. Kategori lain tetap bisa dibersihkan.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Buka Pengaturan") {
                viewModel.openFullDiskAccessSettings()
            }
            .controlSize(.small)
        }
        .padding(14)
        .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.orange.opacity(0.3), lineWidth: 1)
        )
    }

    private var healthRemindersSection: some View {
        VStack(spacing: 10) {
            ForEach(viewModel.visibleHealthReminders) { reminder in
                let accent: Color = reminder.severity == .critical ? .red : .orange
                HStack(spacing: 12) {
                    Image(systemName: reminder.severity == .critical ? "exclamationmark.octagon.fill" : "bell.badge.fill")
                        .font(.title3)
                        .foregroundStyle(accent)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(reminder.title)
                            .font(.subheadline.weight(.semibold))
                        Text(reminder.subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Button(reminder.actionTitle) {
                        viewModel.performHealthReminderAction(reminder)
                    }
                    .controlSize(.small)
                    .buttonStyle(.borderedProminent)
                    .tint(accent)

                    Button {
                        viewModel.dismissHealthReminder(reminder)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.caption)
                    }
                    .buttonStyle(.borderless)
                    .help("Tutup pengingat")
                }
                .padding(12)
                .background(accent.opacity(0.09), in: RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(accent.opacity(0.28), lineWidth: 1)
                )
            }
        }
    }

    private func sectionTitle(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.title3.weight(.semibold))
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func categoryGrid(_ categories: [JunkCategory]) -> some View {
        LazyVGrid(columns: columns, spacing: 14) {
            ForEach(categories) { category in
                let res = viewModel.result(for: category)
                let scanned = viewModel.hasScanned(category)
                let selectedCount = viewModel.selectedItems(in: category).count

                Button {
                    viewModel.selectedSection = .category(category)
                } label: {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Image(systemName: category.systemImage)
                                .font(.title2)
                                .foregroundStyle(Color.accentColor)
                                .frame(width: 32, height: 32)
                                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))

                            if category.requiresManualReview {
                                pillBadge("Review Manual", color: .orange)
                            } else if category.requiresAdminPrivilege {
                                pillBadge("Admin", color: .blue)
                            }

                            Spacer()

                            if scanned {
                                if category == .systemDeepClean && res.totalBytes == 0 && !res.items.isEmpty {
                                    Text("\(res.items.count) snapshot")
                                        .font(.subheadline.weight(.semibold))
                                        .monospacedDigit()
                                } else {
                                    Text(ByteFormatting.string(from: res.totalBytes))
                                        .font(.title3.weight(.semibold))
                                        .monospacedDigit()
                                }
                            } else {
                                Text("—")
                                    .font(.title3)
                                    .foregroundStyle(.tertiary)
                            }
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text(category.title)
                                .font(.headline)
                                .foregroundStyle(.primary)
                            if res.permissionDenied {
                                Text("Perlu izin Full Disk Access")
                                    .font(.caption)
                                    .foregroundStyle(.orange)
                            } else if scanned {
                                Text("\(res.items.count) item (\(selectedCount) dipilih)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            } else {
                                Text(category.shortSubtitle)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func pillBadge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.15), in: Capsule())
            .foregroundStyle(color)
    }

    private var bottomActionBar: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Siap Dibersihkan: \(ByteFormatting.string(from: viewModel.selectedTotalBytes))")
                    .font(.headline)
                    .monospacedDigit()
                Text("\(viewModel.selectedItems.count) item dipilih dari total \(ByteFormatting.string(from: viewModel.totalFoundBytes)) ditemukan")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Picker("Mode:", selection: $viewModel.deletionMode) {
                ForEach(DeletionMode.allCases) { mode in
                    Text(mode.shortTitle).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .frame(width: 210)

            Button {
                viewModel.requestCleanConfirmation()
            } label: {
                Text("Bersihkan Sekarang")
                    .padding(.horizontal, 6)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(viewModel.selectedItems.isEmpty || viewModel.isScanning || viewModel.isCleaning)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
        .background(.bar)
    }
}

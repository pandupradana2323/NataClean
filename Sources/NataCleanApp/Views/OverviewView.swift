import NataCleanCore
import SwiftUI

struct OverviewView: View {
    @Bindable var viewModel: AppViewModel
    @Environment(\.colorScheme) private var colorScheme

    private var palette: SpatialPalette {
        SpatialPalette(colorScheme: colorScheme)
    }

    private var snap: SystemSnapshot {
        viewModel.systemSnapshot
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    topBentoRow

                    if viewModel.needsFullDiskAccess {
                        fullDiskAccessBanner
                    }

                    bottomBentoRow
                }
                .padding(20)
            }

            if viewModel.hasScannedOnce {
                bottomCleanActionStrip
            }
        }
        .background(Color.clear)
    }

    // MARK: - Top Row: Scan Hub + 4 Spatial Rings + Storage Hero

    private var topBentoRow: some View {
        HStack(alignment: .top, spacing: 14) {
            scanAndBoostCard
                .frame(maxWidth: .infinity, minHeight: 196, maxHeight: 196)

            fourSpatialRingsCard
                .frame(width: 242)
                .frame(minHeight: 196, maxHeight: 196)

            storageHeroCard
                .frame(maxWidth: .infinity, minHeight: 196, maxHeight: 196)
        }
    }

    private var scanAndBoostCard: some View {
        SpatialGlassCard(cornerRadius: 24, padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("NataClean Hub")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(palette.primaryInk)
                        Text(
                            viewModel.lastScanDate.map {
                                "\(viewModel.t("Scan terakhir", "Last scan")): \($0.formatted(date: .omitted, time: .shortened))"
                            } ?? viewModel.t("Siap memindai Mac kamu", "Ready to scan your Mac")
                        )
                        .font(.caption2)
                        .foregroundStyle(palette.secondaryInk)
                    }

                    Spacer()

                    if viewModel.isScanning {
                        Button(role: .destructive) {
                            viewModel.cancelScan()
                        } label: {
                            Label(viewModel.t("Hentikan", "Stop"), systemImage: "stop.fill")
                        }
                        .buttonStyle(SpatialPillButtonStyle(variant: .danger))
                    } else if viewModel.hasScannedOnce {
                        Text(ByteFormatting.string(from: viewModel.totalFoundBytes))
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(palette.spatialBlue)
                            .monospacedDigit()
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(palette.spatialBlue.opacity(0.14), in: Capsule())
                    }
                }

                if viewModel.isScanning {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            ProgressView()
                                .controlSize(.small)
                            Text(viewModel.scanStatusText)
                                .font(.caption)
                                .foregroundStyle(palette.secondaryInk)
                                .lineLimit(2)
                        }
                        ProgressView()
                            .progressViewStyle(.linear)
                            .tint(palette.spatialBlue)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .spatialGlassCard(cornerRadius: 16, isSubCard: true)
                } else {
                    HStack(spacing: 10) {
                        actionSquareTile(
                            title: viewModel.t("Scan Cepat", "Quick Scan"),
                            subtitle: viewModel.t("Harian", "Daily"),
                            icon: "bolt.badge.clock",
                            tint: palette.spatialBlue
                        ) {
                            viewModel.startQuickScan()
                        }

                        actionSquareTile(
                            title: "Deep Scan",
                            subtitle: viewModel.t("10 Kategori", "10 Categories"),
                            icon: "sparkles",
                            tint: palette.spatialCyan
                        ) {
                            viewModel.startDeepScan()
                        }

                        actionSquareTile(
                            title: viewModel.isBoosting ? "Boosting..." : "Boost",
                            subtitle: "\(snap.memory.pressurePercent)% RAM",
                            icon: "bolt.fill",
                            tint: palette.spatialGreen,
                            disabled: viewModel.isBoosting
                        ) {
                            viewModel.selectedSection = .performance
                            viewModel.runInstantBoost()
                        }
                    }
                }
            }
        }
    }

    private func actionSquareTile(
        title: String,
        subtitle: String,
        icon: String,
        tint: Color,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 7) {
                ZStack {
                    Circle()
                        .fill(tint.opacity(0.16))
                        .frame(width: 38, height: 38)
                    Image(systemName: icon)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(tint)
                }

                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.primaryInk)
                    .lineLimit(1)

                Text(subtitle)
                    .font(.system(size: 10))
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .spatialGlassCard(cornerRadius: 16, isSubCard: true)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.55 : 1.0)
    }

    // 4 Circular Green Gauges matching the reference image's device ring card
    private var fourSpatialRingsCard: some View {
        SpatialGlassCard(cornerRadius: 24, padding: 14) {
            VStack(spacing: 12) {
                HStack(spacing: 14) {
                    SpatialRingGauge(
                        fraction: viewModel.diskSpace.usedFraction,
                        icon: "internaldrive.fill",
                        tint: diskUsageColor,
                        size: 66,
                        lineWidth: 6.5,
                        title: "Disk",
                        valueText: "\(Int((viewModel.diskSpace.usedFraction * 100).rounded()))%"
                    )

                    SpatialRingGauge(
                        fraction: Double(snap.memory.pressurePercent) / 100.0,
                        icon: "memorychip",
                        tint: snap.memory.pressurePercent >= 85 ? palette.spatialOrange : palette.spatialGreen,
                        size: 66,
                        lineWidth: 6.5,
                        title: "RAM",
                        valueText: "\(snap.memory.pressurePercent)%"
                    )
                }

                HStack(spacing: 14) {
                    SpatialRingGauge(
                        fraction: Double(snap.cpu.loadPercent) / 100.0,
                        icon: "cpu",
                        tint: snap.cpu.loadPercent >= 85 ? palette.spatialOrange : palette.spatialGreen,
                        size: 66,
                        lineWidth: 6.5,
                        title: "CPU",
                        valueText: "\(snap.cpu.loadPercent)%"
                    )

                    SpatialRingGauge(
                        fraction: healthScoreFraction,
                        icon: "heart.fill",
                        tint: healthStatusColor,
                        size: 66,
                        lineWidth: 6.5,
                        title: viewModel.t("Sehat", "Health"),
                        valueText: snap.cpu.thermalLevel.title
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var healthScoreFraction: Double {
        switch snap.healthStatus {
        case .good: return 0.94
        case .attention: return 0.62
        case .critical: return 0.30
        }
    }

    private var healthStatusColor: Color {
        switch snap.healthStatus {
        case .good: return palette.spatialGreen
        case .attention: return palette.spatialOrange
        case .critical: return palette.spatialRed
        }
    }

    private var storageHeroCard: some View {
        SpatialGlassCard(cornerRadius: 24, padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Macintosh HD", systemImage: "internaldrive.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.primaryInk)
                    Spacer()
                    Button(viewModel.t("Peta Storage", "Space Lens")) {
                        viewModel.selectedSection = .spaceLens
                    }
                    .buttonStyle(SpatialPillButtonStyle(variant: .frosted))
                }

                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(ByteFormatting.string(from: viewModel.diskSpace.availableBytes))
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .foregroundStyle(palette.primaryInk)
                        .monospacedDigit()
                    Text(viewModel.t("tersedia", "available"))
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(palette.secondaryInk)
                }

                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(palette.subtleWellFill)
                        Capsule()
                            .fill(diskUsageColor)
                            .frame(width: max(8, proxy.size.width * min(1.0, max(0.0, viewModel.diskSpace.usedFraction))))
                    }
                }
                .frame(height: 8)

                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(viewModel.t("Terpakai", "Used"))
                            .font(.caption2)
                            .foregroundStyle(palette.secondaryInk)
                        Text(ByteFormatting.string(from: viewModel.diskSpace.usedBytes))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.primaryInk)
                            .monospacedDigit()
                    }
                    Spacer()
                    VStack(alignment: .center, spacing: 1) {
                        Text("Total")
                            .font(.caption2)
                            .foregroundStyle(palette.secondaryInk)
                        Text(ByteFormatting.string(from: viewModel.diskSpace.totalBytes))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.primaryInk)
                            .monospacedDigit()
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(viewModel.t("Sampah", "Junk Found"))
                            .font(.caption2)
                            .foregroundStyle(palette.secondaryInk)
                        Text(viewModel.hasScannedOnce ? ByteFormatting.string(from: viewModel.totalFoundBytes) : "—")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(viewModel.hasScannedOnce ? palette.spatialBlue : palette.tertiaryInk)
                            .monospacedDigit()
                    }
                }
            }
        }
    }

    private var diskUsageColor: Color {
        if viewModel.diskSpace.usedFraction > 0.88 { return palette.spatialRed }
        if viewModel.diskSpace.usedFraction > 0.75 { return palette.spatialOrange }
        return palette.spatialGreen
    }

    // MARK: - Full Disk Access Banner

    private var fullDiskAccessBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "lock.shield.fill")
                .font(.title2)
                .foregroundStyle(palette.spatialOrange)
            VStack(alignment: .leading, spacing: 2) {
                Text(viewModel.t("Izin Full Disk Access Disarankan", "Full Disk Access Recommended"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.primaryInk)
                Text(viewModel.t(
                    "macOS membatasi akses ke ~/.Trash dan cache Safari tanpa Full Disk Access. Kategori lain tetap bisa dibersihkan.",
                    "macOS restricts access to ~/.Trash and Safari caches without Full Disk Access. Other categories remain cleanable."
                ))
                .font(.caption)
                .foregroundStyle(palette.secondaryInk)
            }
            Spacer()
            Button(viewModel.t("Buka Pengaturan", "Open Settings")) {
                viewModel.openFullDiskAccessSettings()
            }
            .buttonStyle(SpatialPillButtonStyle(variant: .prominent, tint: palette.spatialOrange))
        }
        .padding(14)
        .background(palette.spatialOrange.opacity(0.13), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(palette.spatialOrange.opacity(0.35), lineWidth: 0.9)
        )
    }

    // MARK: - Bottom Asymmetric Bento Row

    private var bottomBentoRow: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 14) {
                remindersBentoCard
                quickTogglesBentoRow
            }
            .frame(width: 280)

            VStack(spacing: 14) {
                categoryGroupCard(
                    title: viewModel.t("Sampah Harian", "Daily Junk"),
                    subtitle: viewModel.t("Cache aplikasi, log, tempat sampah, dan installer lama", "App caches, logs, trash, and old installers"),
                    categories: JunkCategory.dailyCategories,
                    columnsCount: 2
                )

                categoryGroupCard(
                    title: "Deep Clean",
                    subtitle: viewModel.t("Browser, chat & media, developer, sisa aplikasi, file besar, & sistem", "Browsers, chat & media, dev, leftovers, large files, & system"),
                    categories: JunkCategory.deepCleanCategories,
                    columnsCount: 3
                )
            }
            .frame(maxWidth: .infinity)
        }
    }

    // Echoes the "Reminders" card with bold count at bottom-left
    private var remindersBentoCard: some View {
        SpatialGlassCard(cornerRadius: 24, padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(viewModel.t("Pengingat Kesehatan", "Health Reminders"))
                        .font(.headline.weight(.bold))
                        .foregroundStyle(palette.primaryInk)
                    Spacer()
                    if !viewModel.visibleHealthReminders.isEmpty {
                        Button {
                            if let first = viewModel.visibleHealthReminders.first {
                                viewModel.performHealthReminderAction(first)
                            }
                        } label: {
                            Text(viewModel.visibleHealthReminders.first?.actionTitle ?? "")
                                .font(.caption2.weight(.bold))
                        }
                        .buttonStyle(SpatialPillButtonStyle(variant: .prominent, tint: palette.spatialOrange))
                    }
                }

                if viewModel.visibleHealthReminders.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Label(
                            viewModel.t("Tidak ada peringatan aktif", "No active warnings"),
                            systemImage: "checkmark.circle.fill"
                        )
                        .font(.caption)
                        .foregroundStyle(palette.spatialGreen)

                        Text(viewModel.t("Storage, RAM, dan Trash berada dalam kondisi aman.", "Storage, RAM, and Trash are all looking good."))
                            .font(.caption2)
                            .foregroundStyle(palette.secondaryInk)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(viewModel.visibleHealthReminders.prefix(2)) { reminder in
                            HStack(spacing: 6) {
                                Circle()
                                    .stroke(reminder.severity == .critical ? palette.spatialRed : palette.spatialOrange, lineWidth: 1.5)
                                    .frame(width: 10, height: 10)
                                Text(reminder.title)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(palette.primaryInk)
                                    .lineLimit(1)
                                Spacer()
                                Button {
                                    viewModel.dismissHealthReminder(reminder)
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(palette.tertiaryInk)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                Spacer(minLength: 4)

                HStack(alignment: .bottom) {
                    Text("\(viewModel.visibleHealthReminders.count)")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(palette.primaryInk)
                        .monospacedDigit()
                    Spacer()
                    Text("\(viewModel.t("Dibebaskan", "Freed")): \(ByteFormatting.string(from: viewModel.totalFreedEver))")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(palette.secondaryInk)
                        .monospacedDigit()
                }
            }
            .frame(minHeight: 145)
        }
    }

    // Echoes the 2 square toggle cards ("Smart Light" & "Vacuum Cleaner")
    private var quickTogglesBentoRow: some View {
        HStack(spacing: 12) {
            SpatialGlassCard(cornerRadius: 22, padding: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Trash Watcher")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.primaryInk)
                        Spacer()
                        Image(systemName: "trash.slash.circle.fill")
                            .font(.subheadline)
                            .foregroundStyle(viewModel.trashWatcherEnabled ? palette.spatialGreen : palette.tertiaryInk)
                    }

                    Text(viewModel.t("Deteksi sisa app", "App leftovers"))
                        .font(.caption2)
                        .foregroundStyle(palette.secondaryInk)

                    Spacer(minLength: 4)

                    Toggle("", isOn: $viewModel.trashWatcherEnabled)
                        .labelsHidden()
                        .toggleStyle(SpatialSwitchToggleStyle(activeColor: palette.spatialGreen))
                }
                .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
            }

            SpatialGlassCard(cornerRadius: 22, padding: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(viewModel.t("Notifikasi", "Alerts"))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.primaryInk)
                        Spacer()
                        Image(systemName: "bell.fill")
                            .font(.subheadline)
                            .foregroundStyle(viewModel.healthRemindersEnabled ? palette.spatialGreen : palette.tertiaryInk)
                    }

                    Text(viewModel.t("Kesehatan Mac", "Mac health"))
                        .font(.caption2)
                        .foregroundStyle(palette.secondaryInk)

                    Spacer(minLength: 4)

                    Toggle("", isOn: $viewModel.healthRemindersEnabled)
                        .labelsHidden()
                        .toggleStyle(SpatialSwitchToggleStyle(activeColor: palette.spatialGreen))
                }
                .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
            }
        }
    }

    // MARK: - Category Bento Cards

    private func categoryGroupCard(
        title: String,
        subtitle: String,
        categories: [JunkCategory],
        columnsCount: Int
    ) -> some View {
        let gridColumns = Array(repeating: GridItem(.flexible(), spacing: 10), count: columnsCount)

        return SpatialGlassCard(cornerRadius: 24, padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.headline.weight(.bold))
                            .foregroundStyle(palette.primaryInk)
                        Text(subtitle)
                            .font(.caption2)
                            .foregroundStyle(palette.secondaryInk)
                            .lineLimit(1)
                    }
                    Spacer()
                }

                LazyVGrid(columns: gridColumns, spacing: 10) {
                    ForEach(categories) { category in
                        categorySubTile(category)
                    }
                }
            }
        }
    }

    private func categorySubTile(_ category: JunkCategory) -> some View {
        let res = viewModel.result(for: category)
        let scanned = viewModel.hasScanned(category)
        let selectedCount = viewModel.selectedItems(in: category).count

        return Button {
            viewModel.selectedSection = .category(category)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: category.systemImage)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.spatialBlue)
                        .frame(width: 28, height: 28)
                        .background(palette.spatialBlue.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                    Spacer()

                    if category.requiresManualReview {
                        pillBadge(viewModel.t("Manual", "Manual"), color: palette.spatialOrange)
                    } else if category.requiresAdminPrivilege {
                        pillBadge("Admin", color: palette.spatialBlue)
                    }
                }

                Text(category.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.primaryInk)
                    .lineLimit(1)

                HStack {
                    if res.permissionDenied {
                        Text(viewModel.t("Perlu FDA", "Needs FDA"))
                            .font(.caption2)
                            .foregroundStyle(palette.spatialOrange)
                    } else if scanned {
                        Text(viewModel.t("\(res.items.count) item (\(selectedCount))", "\(res.items.count) items (\(selectedCount))"))
                            .font(.caption2)
                            .foregroundStyle(palette.secondaryInk)
                            .lineLimit(1)
                    } else {
                        Text(category.shortSubtitle)
                            .font(.caption2)
                            .foregroundStyle(palette.secondaryInk)
                            .lineLimit(1)
                    }

                    Spacer()

                    if scanned {
                        if category == .systemDeepClean && res.totalBytes == 0 && !res.items.isEmpty {
                            Text("\(res.items.count) snap")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(palette.primaryInk)
                                .monospacedDigit()
                        } else {
                            Text(ByteFormatting.string(from: res.totalBytes))
                                .font(.caption.weight(.bold))
                                .foregroundStyle(palette.primaryInk)
                                .monospacedDigit()
                        }
                    } else {
                        Text("—")
                            .font(.caption)
                            .foregroundStyle(palette.tertiaryInk)
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .spatialGlassCard(cornerRadius: 16, isSubCard: true)
        }
        .buttonStyle(.plain)
    }

    private func pillBadge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 9.5, weight: .bold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.16), in: Capsule())
            .foregroundStyle(color)
    }

    // MARK: - Bottom Clean Strip (inside stage)

    private var bottomCleanActionStrip: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(viewModel.t("Siap Dibersihkan", "Ready to Clean")): \(ByteFormatting.string(from: viewModel.selectedTotalBytes))")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(palette.primaryInk)
                    .monospacedDigit()
                Text(viewModel.t(
                    "\(viewModel.selectedItems.count) item dipilih dari total \(ByteFormatting.string(from: viewModel.totalFoundBytes)) ditemukan",
                    "\(viewModel.selectedItems.count) items selected out of \(ByteFormatting.string(from: viewModel.totalFoundBytes)) found"
                ))
                .font(.caption2)
                .foregroundStyle(palette.secondaryInk)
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
                Label(viewModel.t("Bersihkan Sekarang", "Clean Now"), systemImage: "sparkles")
            }
            .buttonStyle(SpatialPillButtonStyle(variant: .prominent, tint: palette.spatialGreen))
            .disabled(viewModel.selectedItems.isEmpty || viewModel.isScanning || viewModel.isCleaning)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(palette.innerCardFill)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(palette.hairline)
                .frame(height: 0.8)
        }
    }
}

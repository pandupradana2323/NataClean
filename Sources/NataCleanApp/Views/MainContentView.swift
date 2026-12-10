import AppKit
import NataCleanCore
import SwiftUI

struct MainContentView: View {
    @Bindable var viewModel: AppViewModel
    @Environment(\.openWindow) private var openWindow

    private var colorScheme: ColorScheme {
        viewModel.appAppearance == .dark ? .dark : .light
    }

    private var palette: SpatialPalette {
        SpatialPalette(colorScheme: colorScheme)
    }

    private var shortUserName: String {
        let full = NSFullUserName().trimmingCharacters(in: .whitespacesAndNewlines)
        if let first = full.split(separator: " ").first, !first.isEmpty {
            return String(first)
        }
        return NSUserName()
    }

    private var isDailyCategorySelected: Bool {
        if case .category(let cat) = viewModel.selectedSection {
            return cat.group == .daily
        }
        return false
    }

    private var isDeepCleanCategorySelected: Bool {
        if case .category(let cat) = viewModel.selectedSection {
            return cat.group == .deepClean
        }
        return false
    }

    private var notificationBadgeCount: Int {
        viewModel.visibleHealthReminders.count + (viewModel.pendingTrashedApp != nil ? 1 : 0)
    }

    var body: some View {
        ZStack(alignment: .top) {
            VStack(spacing: 14) {
                topFloatingPillBar
                    .zIndex(20)

                HStack(alignment: .center, spacing: 14) {
                    leftFloatingRail

                    mainSpatialStage
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                bottomFloatingDockBar
            }
            .padding(20)

            if viewModel.isCommandPaletteOpen || !viewModel.globalSearchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                commandPaletteDropdown
                    .padding(.top, 82)
                    .zIndex(50)
            }
        }
        .background(Color.clear)
        .preferredColorScheme(colorScheme)
        .id(viewModel.appLanguage)
        .background(MainWindowBridge())
        .onAppear {
            WindowCoordinator.shared.registerOpenWindow {
                openWindow(id: "main")
            }
        }
        .sheet(isPresented: $viewModel.showingCleanConfirmation) {
            CleanConfirmationSheet(viewModel: viewModel)
                .preferredColorScheme(colorScheme)
        }
        .sheet(isPresented: $viewModel.showingUninstallConfirmation) {
            UninstallConfirmationSheet(viewModel: viewModel)
                .preferredColorScheme(colorScheme)
        }
        .sheet(isPresented: $viewModel.showingTrashedAppSheet) {
            TrashedAppLeftoverSheet(viewModel: viewModel)
                .preferredColorScheme(colorScheme)
        }
        .sheet(isPresented: $viewModel.showingCleanResultSheet) {
            if let result = viewModel.lastCleanResult {
                CleanResultSheet(result: result) {
                    viewModel.showingCleanResultSheet = false
                }
                .preferredColorScheme(colorScheme)
            }
        }
        .overlay {
            if viewModel.isCleaning {
                CleaningProgressOverlay(
                    current: viewModel.cleanProgressCount,
                    total: viewModel.cleanTotalCount,
                    itemName: viewModel.cleanCurrentItemName
                )
                .preferredColorScheme(colorScheme)
            }
        }
    }

    // MARK: - 1. Top Floating Pill Bar

    private var topFloatingPillBar: some View {
        HStack(spacing: 14) {
            SpatialTrafficLights(
                onClose: { WindowCoordinator.shared.mainWindow?.performClose(nil) },
                onMinimize: { WindowCoordinator.shared.mainWindow?.miniaturize(nil) },
                onZoom: { WindowCoordinator.shared.mainWindow?.zoom(nil) }
            )
            .padding(.leading, 4)

            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [palette.spatialBlue, palette.spatialCyan],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 34, height: 34)
                        .overlay(
                            Circle()
                                .strokeBorder(Color.white.opacity(0.65), lineWidth: 1)
                        )
                    Image(systemName: "sparkles")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(viewModel.t("Selamat datang, \(shortUserName)", "Welcome, \(shortUserName)"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.primaryInk)
                        .lineLimit(1)
                    Text(
                        viewModel.isScanning
                            ? viewModel.scanStatusText
                            : "\(viewModel.systemSnapshot.macModelName) • \(viewModel.systemSnapshot.healthStatus.title)"
                    )
                    .font(.caption2)
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            topCommandPill
                .frame(maxWidth: 340)

            Spacer(minLength: 8)

            appearanceSegmentedPill

            Button {
                viewModel.showingNotificationsPopover.toggle()
            } label: {
                ZStack(alignment: .topTrailing) {
                    Circle()
                        .fill(palette.innerCardFill)
                        .frame(width: 36, height: 36)
                        .overlay(
                            Circle()
                                .strokeBorder(palette.cardRimGradient, lineWidth: 0.9)
                        )
                        .overlay(
                            Image(systemName: notificationBadgeCount > 0 ? "bell.badge.fill" : "bell.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(notificationBadgeCount > 0 ? palette.spatialOrange : palette.primaryInk)
                        )

                    if notificationBadgeCount > 0 {
                        Text("\(notificationBadgeCount)")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 4.5)
                            .padding(.vertical, 1)
                            .background(palette.spatialRed, in: Capsule())
                            .offset(x: 3, y: -3)
                    }
                }
            }
            .buttonStyle(.plain)
            .help(viewModel.t("Pengingat & Smart Watcher", "Reminders & Smart Watcher"))
            .popover(isPresented: $viewModel.showingNotificationsPopover, arrowEdge: .bottom) {
                notificationsPopoverContent
                    .preferredColorScheme(colorScheme)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .frame(height: 54)
        .spatialGlassShell(cornerRadius: 27, isCapsule: true)
    }

    private var topCommandPill: some View {
        HStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color.cyan.opacity(0.95), Color.blue.opacity(0.85), Color.indigo.opacity(0.95)],
                            center: .topLeading,
                            startRadius: 1,
                            endRadius: 14
                        )
                    )
                    .frame(width: 22, height: 22)
                    .overlay(
                        Circle()
                            .strokeBorder(Color.white.opacity(0.5), lineWidth: 0.8)
                    )
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
            }

            TextField(
                viewModel.t("Cari fitur, kategori, atau aksi cepat...", "Search tools, categories, or quick actions..."),
                text: $viewModel.globalSearchText,
                onEditingChanged: { editing in
                    viewModel.isCommandPaletteOpen = editing
                }
            )
            .textFieldStyle(.plain)
            .font(.subheadline)
            .foregroundStyle(palette.primaryInk)
            .onSubmit {
                if let first = matchingQuickCommands.first {
                    runQuickCommand(first)
                }
            }

            if !viewModel.globalSearchText.isEmpty || viewModel.isCommandPaletteOpen {
                Button {
                    viewModel.globalSearchText = ""
                    viewModel.isCommandPaletteOpen = false
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(palette.tertiaryInk)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(palette.subtleWellFill, in: Capsule(style: .continuous))
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.8)
        )
    }

    private var appearanceSegmentedPill: some View {
        HStack(spacing: 3) {
            ForEach(AppAppearance.allCases) { mode in
                let isActive = viewModel.appAppearance == mode
                Button {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.82)) {
                        viewModel.appAppearance = mode
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: mode == .light ? "sun.max.fill" : "moon.fill")
                            .font(.system(size: 11, weight: .semibold))
                        Text(mode.title)
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(isActive ? palette.activePillInk : palette.secondaryInk)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(
                        isActive ? palette.activePillFill : Color.clear,
                        in: Capsule(style: .continuous)
                    )
                    .shadow(color: isActive ? palette.cardShadowColor : .clear, radius: 4, y: 1)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(palette.subtleWellFill, in: Capsule(style: .continuous))
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.8)
        )
    }

    // MARK: - Command Palette Dropdown

    private struct QuickCommandItem: Identifiable {
        let id: String
        let title: String
        let subtitle: String
        let icon: String
        let tint: Color
        let action: () -> Void
    }

    private var matchingQuickCommands: [QuickCommandItem] {
        let all: [QuickCommandItem] = [
            QuickCommandItem(
                id: "quick_scan",
                title: viewModel.t("Scan Cepat", "Quick Scan"),
                subtitle: viewModel.t("Pindai Sampah Harian", "Scan Daily Junk"),
                icon: "bolt.badge.clock",
                tint: palette.spatialBlue,
                action: { viewModel.startQuickScan() }
            ),
            QuickCommandItem(
                id: "deep_scan",
                title: "Deep Scan",
                subtitle: viewModel.t("Pindai semua 10 kategori Mac", "Scan all 10 Mac categories"),
                icon: "sparkles",
                tint: palette.spatialCyan,
                action: { viewModel.startDeepScan() }
            ),
            QuickCommandItem(
                id: "boost",
                title: viewModel.t("Boost Performa", "Performance Boost"),
                subtitle: viewModel.t("Bebaskan RAM, flush DNS & segarkan Mac", "Free RAM, flush DNS & refresh Mac"),
                icon: "bolt.fill",
                tint: palette.spatialGreen,
                action: {
                    viewModel.selectedSection = .performance
                    viewModel.runInstantBoost()
                }
            ),
            QuickCommandItem(
                id: "overview",
                title: viewModel.t("Ringkasan", "Overview"),
                subtitle: viewModel.t("Dashboard kesehatan & sampah Mac", "Mac health & cleanup dashboard"),
                icon: "house.fill",
                tint: palette.spatialBlue,
                action: { viewModel.selectedSection = .overview }
            ),
            QuickCommandItem(
                id: "uninstaller",
                title: viewModel.t("Uninstall Aplikasi", "App Uninstaller"),
                subtitle: viewModel.t("Hapus aplikasi beserta sisa Library", "Remove apps & Library leftovers"),
                icon: "shippingbox.fill",
                tint: palette.spatialOrange,
                action: { viewModel.selectedSection = .uninstaller }
            ),
            QuickCommandItem(
                id: "spacelens",
                title: "Space Lens",
                subtitle: viewModel.t("Peta visual pemakan storage", "Visual storage treemap"),
                icon: "chart.bar.doc.horizontal",
                tint: palette.spatialCyan,
                action: { viewModel.selectedSection = .spaceLens }
            ),
            QuickCommandItem(
                id: "duplicates",
                title: viewModel.t("File Duplikat", "Duplicate Files"),
                subtitle: viewModel.t("Temukan file kembar SHA-256", "Find identical SHA-256 files"),
                icon: "doc.on.doc.fill",
                tint: palette.spatialBlue,
                action: { viewModel.selectedSection = .duplicates }
            ),
            QuickCommandItem(
                id: "dev",
                title: viewModel.t("Dev & Proyek", "Dev & Projects"),
                subtitle: "node_modules, .build, iOS Backups, Docker",
                icon: "hammer.fill",
                tint: palette.spatialOrange,
                action: { viewModel.selectedSection = .devArtifacts }
            ),
            QuickCommandItem(
                id: "startup",
                title: viewModel.t("Item Startup", "Startup Items"),
                subtitle: "LaunchAgents",
                icon: "power",
                tint: palette.spatialGreen,
                action: { viewModel.selectedSection = .startupAgents }
            ),
            QuickCommandItem(
                id: "settings",
                title: viewModel.t("Pengaturan", "Settings"),
                subtitle: viewModel.t("Bahasa, tampilan, izin & update", "Language, appearance, permissions & updates"),
                icon: "gearshape.fill",
                tint: palette.secondaryInk,
                action: { viewModel.selectedSection = .settings }
            )
        ] + JunkCategory.allCases.map { cat in
            QuickCommandItem(
                id: "cat_\(cat.rawValue)",
                title: cat.title,
                subtitle: cat.shortSubtitle,
                icon: cat.systemImage,
                tint: palette.spatialBlue,
                action: { viewModel.selectedSection = .category(cat) }
            )
        }

        let query = viewModel.globalSearchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if query.isEmpty {
            return Array(all.prefix(7))
        }
        return Array(
            all.filter {
                $0.title.lowercased().contains(query) || $0.subtitle.lowercased().contains(query)
            }
            .prefix(8)
        )
    }

    private func runQuickCommand(_ item: QuickCommandItem) {
        item.action()
        viewModel.globalSearchText = ""
        viewModel.isCommandPaletteOpen = false
    }

    private var commandPaletteDropdown: some View {
        VStack(alignment: .leading, spacing: 6) {
            if matchingQuickCommands.isEmpty {
                Text(viewModel.t("Tidak ada perintah atau kategori yang cocok.", "No matching commands or categories."))
                    .font(.caption)
                    .foregroundStyle(palette.secondaryInk)
                    .padding(12)
            } else {
                ForEach(matchingQuickCommands) { item in
                    Button {
                        runQuickCommand(item)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: item.icon)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(item.tint)
                                .frame(width: 24, height: 24)
                                .background(item.tint.opacity(0.15), in: RoundedRectangle(cornerRadius: 7, style: .continuous))

                            VStack(alignment: .leading, spacing: 1) {
                                Text(item.title)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(palette.primaryInk)
                                Text(item.subtitle)
                                    .font(.caption2)
                                    .foregroundStyle(palette.secondaryInk)
                                    .lineLimit(1)
                            }

                            Spacer()

                            Image(systemName: "arrow.turn.down.left")
                                .font(.caption2)
                                .foregroundStyle(palette.tertiaryInk)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(palette.innerSubCardFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack {
                Spacer()
                Button(viewModel.t("Tutup", "Close")) {
                    viewModel.globalSearchText = ""
                    viewModel.isCommandPaletteOpen = false
                }
                .buttonStyle(.plain)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(palette.secondaryInk)
            }
            .padding(.top, 2)
        }
        .padding(12)
        .frame(width: 400)
        .spatialGlassShell(cornerRadius: 22)
    }

    private var notificationsPopoverContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(viewModel.t("Kesehatan & Pengingat", "Health & Reminders"), systemImage: "bell.badge.fill")
                    .font(.headline)
                Spacer()
                Text(viewModel.systemSnapshot.healthStatus.title)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(palette.spatialGreen.opacity(0.18), in: Capsule())
                    .foregroundStyle(palette.spatialGreen)
            }

            if let trashed = viewModel.pendingTrashedApp {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Smart Trash Watcher: \(trashed.appName)")
                        .font(.subheadline.weight(.semibold))
                    Text(viewModel.t(
                        "\(trashed.leftoverFiles.count) file sisa (\(ByteFormatting.string(from: trashed.totalLeftoverBytes))) terdeteksi.",
                        "\(trashed.leftoverFiles.count) leftover files (\(ByteFormatting.string(from: trashed.totalLeftoverBytes))) detected."
                    ))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    HStack {
                        Button(viewModel.t("Tinjau & Bersihkan", "Review & Clean")) {
                            viewModel.showingNotificationsPopover = false
                            viewModel.openTrashedAppCleanupSheet()
                        }
                        .buttonStyle(SpatialPillButtonStyle(variant: .prominent, tint: palette.spatialOrange))
                        Button(viewModel.t("Abaikan", "Dismiss")) {
                            viewModel.dismissPendingTrashedApp()
                        }
                        .buttonStyle(SpatialPillButtonStyle(variant: .frosted))
                    }
                }
                .padding(10)
                .background(palette.spatialOrange.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            if viewModel.visibleHealthReminders.isEmpty && viewModel.pendingTrashedApp == nil {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundStyle(palette.spatialGreen)
                    Text(viewModel.t("Semua indikator Mac dalam kondisi sehat.", "All Mac health indicators look great."))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 8)
            } else {
                ForEach(viewModel.visibleHealthReminders) { reminder in
                    let accent = reminder.severity == .critical ? palette.spatialRed : palette.spatialOrange
                    VStack(alignment: .leading, spacing: 6) {
                        Text(reminder.title)
                            .font(.subheadline.weight(.semibold))
                        Text(reminder.subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        HStack {
                            Button(reminder.actionTitle) {
                                viewModel.showingNotificationsPopover = false
                                viewModel.performHealthReminderAction(reminder)
                            }
                            .buttonStyle(SpatialPillButtonStyle(variant: .prominent, tint: accent))

                            Button(viewModel.t("Tutup", "Dismiss")) {
                                viewModel.dismissHealthReminder(reminder)
                            }
                            .buttonStyle(SpatialPillButtonStyle(variant: .frosted))
                        }
                    }
                    .padding(10)
                    .background(accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
        }
        .padding(16)
        .frame(width: 340)
    }

    // MARK: - 2. Left Floating Vertical Icon Rail

    private var leftFloatingRail: some View {
        VStack(spacing: 8) {
            railButton(
                section: .overview,
                icon: "house.fill",
                tooltip: viewModel.t("Ringkasan", "Overview")
            )
            railButton(
                section: .performance,
                icon: "bolt.fill",
                tooltip: viewModel.t("Performa & Boost", "Performance & Boost"),
                badgeDotColor: viewModel.isBoosting ? palette.spatialCyan : (viewModel.systemSnapshot.memory.pressurePercent >= 80 ? palette.spatialOrange : nil)
            )
            railButton(
                section: .uninstaller,
                icon: "shippingbox.fill",
                tooltip: viewModel.t("Uninstall Aplikasi", "App Uninstaller")
            )
            railButton(
                section: .spaceLens,
                icon: "chart.bar.doc.horizontal",
                tooltip: "Space Lens"
            )
            railButton(
                section: .duplicates,
                icon: "doc.on.doc.fill",
                tooltip: viewModel.t("File Duplikat", "Duplicate Files"),
                badgeDotColor: (viewModel.hasScannedDuplicates && !viewModel.duplicateGroups.isEmpty) ? palette.spatialOrange : nil
            )
            railButton(
                section: .devArtifacts,
                icon: "hammer.fill",
                tooltip: viewModel.t("Dev & Proyek", "Dev & Projects")
            )
            railButton(
                section: .startupAgents,
                icon: "power",
                tooltip: viewModel.t("Item Startup", "Startup Items")
            )

            Capsule()
                .fill(palette.hairline)
                .frame(width: 24, height: 1)
                .padding(.vertical, 2)

            railButton(
                section: .settings,
                icon: "gearshape.fill",
                tooltip: viewModel.t("Pengaturan", "Settings")
            )
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 8)
        .frame(width: 56)
        .spatialGlassShell(cornerRadius: 28, isCapsule: true)
    }

    private func railButton(
        section: SidebarSection,
        icon: String,
        tooltip: String,
        badgeDotColor: Color? = nil
    ) -> some View {
        let isActive = viewModel.selectedSection == section

        return Button {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                viewModel.selectedSection = section
            }
        } label: {
            ZStack(alignment: .topTrailing) {
                Circle()
                    .fill(isActive ? palette.activePillFill : Color.clear)
                    .frame(width: 40, height: 40)
                    .shadow(color: isActive ? palette.cardShadowColor : .clear, radius: 6, y: 2)
                    .overlay {
                        Image(systemName: icon)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(isActive ? palette.activePillInk : palette.secondaryInk)
                    }

                if let badgeDotColor {
                    Circle()
                        .fill(badgeDotColor)
                        .frame(width: 8, height: 8)
                        .overlay(Circle().stroke(Color.white, lineWidth: 1))
                        .offset(x: -2, y: 2)
                }
            }
        }
        .buttonStyle(.plain)
        .help(tooltip)
    }

    // MARK: - 3. Main Floating Spatial Glass Stage

    private var mainSpatialStage: some View {
        VStack(spacing: 0) {
            if let detected = viewModel.pendingTrashedApp {
                trashedAppBanner(detected)
                    .padding(.horizontal, 18)
                    .padding(.top, 14)
            }

            Group {
                switch viewModel.selectedSection {
                case .overview:
                    OverviewView(viewModel: viewModel)
                case .performance:
                    PerformanceBoostView(viewModel: viewModel)
                case .uninstaller:
                    UninstallerView(viewModel: viewModel)
                case .spaceLens:
                    SpaceLensView(viewModel: viewModel)
                case .duplicates:
                    DuplicateFinderView(viewModel: viewModel)
                case .devArtifacts:
                    DevArtifactsView(viewModel: viewModel)
                case .startupAgents:
                    StartupAgentsView(viewModel: viewModel)
                case .category(let category):
                    CategoryDetailView(viewModel: viewModel, category: category)
                case .exclusions:
                    ExclusionsView(viewModel: viewModel)
                case .history:
                    HistoryView(viewModel: viewModel)
                case .settings:
                    SettingsView(viewModel: viewModel)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .spatialGlassShell(cornerRadius: 30)
    }

    // MARK: - 4. Bottom Floating Pill Dock Bar

    private var bottomFloatingDockBar: some View {
        HStack(spacing: 8) {
            dockNavPill(
                title: viewModel.t("Ringkasan", "Overview"),
                isActive: viewModel.selectedSection == .overview
            ) {
                viewModel.selectedSection = .overview
            }

            dockNavPill(
                title: viewModel.t("Sampah Harian", "Daily Junk"),
                isActive: isDailyCategorySelected
            ) {
                if !isDailyCategorySelected {
                    viewModel.selectedSection = .category(.appCaches)
                }
            }

            dockNavPill(
                title: "Deep Clean",
                isActive: isDeepCleanCategorySelected
            ) {
                if !isDeepCleanCategorySelected {
                    viewModel.selectedSection = .category(.browserCaches)
                }
            }

            dockNavPill(
                title: viewModel.t("Pengecualian", "Exclusions"),
                badge: viewModel.excludedPaths.isEmpty ? nil : "\(viewModel.excludedPaths.count)",
                isActive: viewModel.selectedSection == .exclusions
            ) {
                viewModel.selectedSection = .exclusions
            }

            dockNavPill(
                title: viewModel.t("Riwayat", "History"),
                isActive: viewModel.selectedSection == .history
            ) {
                viewModel.selectedSection = .history
            }

            if !viewModel.selectedItems.isEmpty && viewModel.hasScannedOnce {
                Button {
                    viewModel.requestCleanConfirmation()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles")
                            .font(.caption.weight(.bold))
                        Text("\(viewModel.t("Bersihkan", "Clean")) • \(ByteFormatting.string(from: viewModel.selectedTotalBytes))")
                            .font(.caption.weight(.bold))
                            .monospacedDigit()
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(palette.spatialGreen, in: Capsule(style: .continuous))
                    .shadow(color: palette.spatialGreen.opacity(0.32), radius: 8, y: 2)
                }
                .buttonStyle(.plain)
                .disabled(viewModel.isScanning || viewModel.isCleaning)
            }

            Menu {
                Button {
                    viewModel.startQuickScan()
                } label: {
                    Label(viewModel.t("Scan Cepat", "Quick Scan"), systemImage: "bolt.badge.clock")
                }
                Button {
                    viewModel.startDeepScan()
                } label: {
                    Label("Deep Scan", systemImage: "sparkles")
                }
                Button {
                    viewModel.selectedSection = .performance
                    viewModel.runInstantBoost()
                } label: {
                    Label(viewModel.t("Boost Performa", "Performance Boost"), systemImage: "bolt.fill")
                }
                Divider()
                Button {
                    viewModel.selectedSection = .uninstaller
                    viewModel.scanInstalledApps()
                } label: {
                    Label(viewModel.t("Scan Aplikasi", "Rescan Apps"), systemImage: "shippingbox")
                }
            } label: {
                Circle()
                    .fill(palette.activePillFill)
                    .frame(width: 34, height: 34)
                    .shadow(color: palette.cardShadowColor, radius: 5, y: 2)
                    .overlay(
                        Image(systemName: "plus")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(palette.activePillInk)
                    )
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .frame(width: 34, height: 34)
            .help(viewModel.t("Aksi Cepat", "Quick Actions"))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .frame(height: 48)
        .spatialGlassShell(cornerRadius: 24, isCapsule: true)
    }

    private func dockNavPill(
        title: String,
        badge: String? = nil,
        isActive: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                action()
            }
        } label: {
            HStack(spacing: 5) {
                Text(title)
                    .font(.subheadline.weight(isActive ? .semibold : .medium))
                if let badge {
                    Text(badge)
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(
                            isActive ? Color.black.opacity(0.10) : palette.subtleWellFill,
                            in: Capsule()
                        )
                }
            }
            .foregroundStyle(isActive ? palette.activePillInk : palette.primaryInk.opacity(0.85))
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(
                isActive ? palette.activePillFill : Color.clear,
                in: Capsule(style: .continuous)
            )
            .shadow(color: isActive ? palette.cardShadowColor : .clear, radius: 5, y: 2)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Smart Trash Banner

    private func trashedAppBanner(_ detection: TrashedAppDetection) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "sparkles.rectangle.stack.fill")
                .font(.title3)
                .foregroundStyle(palette.spatialOrange)

            VStack(alignment: .leading, spacing: 2) {
                Text("Smart Trash Watcher: \(viewModel.t("\(detection.appName) baru dibuang ke Trash", "\(detection.appName) was just moved to Trash"))")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.primaryInk)
                Text(viewModel.t(
                    "Ditemukan \(detection.leftoverFiles.count) file sisa (\(ByteFormatting.string(from: detection.totalLeftoverBytes))) di ~/Library.",
                    "Found \(detection.leftoverFiles.count) leftover files (\(ByteFormatting.string(from: detection.totalLeftoverBytes))) in ~/Library."
                ))
                .font(.caption)
                .foregroundStyle(palette.secondaryInk)
            }

            Spacer()

            Button(viewModel.t("Abaikan", "Dismiss")) {
                viewModel.dismissPendingTrashedApp()
            }
            .buttonStyle(SpatialPillButtonStyle(variant: .frosted))

            Button(viewModel.t("Tinjau & Bersihkan", "Review & Clean")) {
                viewModel.openTrashedAppCleanupSheet()
            }
            .buttonStyle(SpatialPillButtonStyle(variant: .prominent, tint: palette.spatialOrange))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(palette.spatialOrange.opacity(0.14), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(palette.spatialOrange.opacity(0.36), lineWidth: 0.9)
        )
    }
}

// MARK: - Spatial Sheets & Overlays

private struct TrashedAppLeftoverSheet: View {
    @Bindable var viewModel: AppViewModel
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = SpatialPalette(colorScheme: colorScheme)

        VStack(alignment: .leading, spacing: 16) {
            if let detection = viewModel.pendingTrashedApp {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(palette.spatialOrange.opacity(0.16))
                            .frame(width: 48, height: 48)
                        Image(systemName: "shippingbox.and.arrow.backward.fill")
                            .font(.system(size: 22))
                            .foregroundStyle(palette.spatialOrange)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.tr("Bersihkan Sisa \(detection.appName)", "Clean Leftovers for \(detection.appName)"))
                            .font(.headline)
                            .foregroundStyle(palette.primaryInk)
                        Text(L10n.tr(
                            "\(detection.leftoverFiles.count) file sisa ditemukan (\(ByteFormatting.string(from: detection.totalLeftoverBytes)))",
                            "\(detection.leftoverFiles.count) leftover files found (\(ByteFormatting.string(from: detection.totalLeftoverBytes)))"
                        ))
                        .font(.subheadline)
                        .foregroundStyle(palette.secondaryInk)
                    }
                }

                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(detection.leftoverFiles) { file in
                            HStack(spacing: 10) {
                                Toggle("", isOn: Binding(
                                    get: { viewModel.selectedTrashedLeftoverIDs.contains(file.id) },
                                    set: { _ in viewModel.toggleTrashedLeftoverFile(file) }
                                ))
                                .toggleStyle(.checkbox)
                                .labelsHidden()

                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(file.name)
                                            .font(.body)
                                            .foregroundStyle(palette.primaryInk)
                                            .lineLimit(1)
                                        Text(file.kind.title)
                                            .font(.caption2.weight(.medium))
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 2)
                                            .background(palette.subtleWellFill, in: Capsule())
                                            .foregroundStyle(palette.secondaryInk)
                                    }
                                    Text(file.displayPath)
                                        .font(.caption)
                                        .foregroundStyle(palette.secondaryInk)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }

                                Spacer()

                                Text(ByteFormatting.string(from: file.sizeBytes))
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(palette.primaryInk)
                                    .monospacedDigit()

                                Button {
                                    viewModel.revealURLInFinder(file.url)
                                } label: {
                                    Image(systemName: "folder")
                                }
                                .buttonStyle(.borderless)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .spatialGlassCard(cornerRadius: 14, isSubCard: true)
                        }
                    }
                }
                .frame(height: 230)

                HStack {
                    Picker("Mode:", selection: $viewModel.deletionMode) {
                        ForEach(DeletionMode.allCases) { mode in
                            Text(mode.shortTitle).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 190)

                    Spacer()

                    Button(L10n.tr("Abaikan", "Dismiss"), role: .cancel) {
                        viewModel.dismissPendingTrashedApp()
                    }
                    .buttonStyle(SpatialPillButtonStyle(variant: .frosted))

                    Button(L10n.tr(
                        "Bersihkan Sisa (\(ByteFormatting.string(from: viewModel.selectedTrashedLeftoverBytes)))",
                        "Clean Leftovers (\(ByteFormatting.string(from: viewModel.selectedTrashedLeftoverBytes)))"
                    )) {
                        viewModel.cleanPendingTrashedAppLeftovers()
                    }
                    .buttonStyle(SpatialPillButtonStyle(variant: .prominent, tint: palette.spatialOrange))
                    .disabled(viewModel.selectedTrashedLeftoverFiles.isEmpty || viewModel.isCleaning)
                }
            }
        }
        .padding(24)
        .frame(width: 560)
        .spatialGlassShell(cornerRadius: 24, showShadow: false)
    }
}

private struct CleanConfirmationSheet: View {
    @Bindable var viewModel: AppViewModel
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = SpatialPalette(colorScheme: colorScheme)
        let isWarning = viewModel.hasPermanentItemsSelected || viewModel.hasAdminItemsSelected

        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill((isWarning ? palette.spatialOrange : palette.spatialBlue).opacity(0.16))
                        .frame(width: 48, height: 48)
                    Image(systemName: isWarning ? "exclamationmark.triangle.fill" : "trash.circle.fill")
                        .font(.system(size: 24))
                        .foregroundStyle(isWarning ? palette.spatialOrange : palette.spatialBlue)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.tr("Konfirmasi Pembersihan", "Confirm Cleanup"))
                        .font(.headline)
                        .foregroundStyle(palette.primaryInk)
                    Text(L10n.tr(
                        "\(viewModel.selectedItems.count) item (\(ByteFormatting.string(from: viewModel.selectedTotalBytes))) akan dibersihkan.",
                        "\(viewModel.selectedItems.count) items (\(ByteFormatting.string(from: viewModel.selectedTotalBytes))) will be cleaned."
                    ))
                    .font(.subheadline)
                    .foregroundStyle(palette.secondaryInk)
                }
            }

            SpatialGlassCard(cornerRadius: 16, padding: 14, isSubCard: true) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(L10n.tr("Mode Penghapusan:", "Deletion Mode:"))
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(palette.primaryInk)
                        Spacer()
                        Picker("", selection: $viewModel.deletionMode) {
                            ForEach(DeletionMode.allCases) { mode in
                                Text(mode.title).tag(mode)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 260)
                    }

                    if viewModel.hasManualReviewItemsSelected {
                        Label(
                            L10n.tr(
                                "Termasuk item Review Manual (File Besar / Sisa Aplikasi) — pastikan item yang dicentang memang ingin dihapus.",
                                "Includes Manual Review items (Large Files / App Leftovers) — double-check selected items before deleting."
                            ),
                            systemImage: "eye.trianglebadge.exclamationmark"
                        )
                        .font(.caption)
                        .foregroundStyle(palette.spatialOrange)
                    }

                    if viewModel.hasAdminItemsSelected {
                        Label(
                            L10n.tr(
                                "Termasuk item Sistem/Snapshot — macOS akan meminta password Admin atau Touch ID dan menghapusnya secara permanen.",
                                "Includes System/Snapshot items — macOS will prompt for Admin password or Touch ID and delete them permanently."
                            ),
                            systemImage: "lock.shield"
                        )
                        .font(.caption)
                        .foregroundStyle(palette.spatialOrange)
                    }

                    if viewModel.deletionMode == .moveToTrash {
                        let trashItemsCount = viewModel.selectedItems.filter { $0.requiresPermanentDelete && !$0.requiresAdminPrivilege }.count
                        if trashItemsCount > 0 {
                            Label(
                                L10n.tr(
                                    "\(trashItemsCount) item sudah berada di Tempat Sampah (~/.Trash) dan akan dihapus permanen.",
                                    "\(trashItemsCount) items are already in Trash (~/.Trash) and will be deleted permanently."
                                ),
                                systemImage: "info.circle.fill"
                            )
                            .font(.caption)
                            .foregroundStyle(palette.spatialOrange)
                        } else if !viewModel.hasAdminItemsSelected {
                            Label(
                                L10n.tr(
                                    "File akan dipindahkan ke Trash sehingga masih bisa dikembalikan jika diperlukan.",
                                    "Files will be moved to Trash so you can restore them later if needed."
                                ),
                                systemImage: "checkmark.shield"
                            )
                            .font(.caption)
                            .foregroundStyle(palette.secondaryInk)
                        }
                    } else {
                        Label(
                            L10n.tr(
                                "Perhatian: Hapus Permanen tidak melewati Trash dan tidak dapat dibatalkan.",
                                "Warning: Permanent deletion bypasses Trash and cannot be undone."
                            ),
                            systemImage: "exclamationmark.octagon.fill"
                        )
                        .font(.caption)
                        .foregroundStyle(palette.spatialRed)
                    }
                }
            }

            HStack {
                Spacer()
                Button(L10n.tr("Batal", "Cancel"), role: .cancel) {
                    viewModel.showingCleanConfirmation = false
                }
                .buttonStyle(SpatialPillButtonStyle(variant: .frosted))
                .keyboardShortcut(.cancelAction)

                Button(
                    viewModel.deletionMode == .permanent
                        ? L10n.tr("Hapus Permanen", "Delete Permanently")
                        : L10n.tr("Bersihkan Sekarang", "Clean Now")
                ) {
                    viewModel.performClean()
                }
                .buttonStyle(SpatialPillButtonStyle(
                    variant: .prominent,
                    tint: isWarning ? palette.spatialOrange : palette.spatialBlue
                ))
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 520)
        .spatialGlassShell(cornerRadius: 24, showShadow: false)
    }
}

private struct UninstallConfirmationSheet: View {
    @Bindable var viewModel: AppViewModel
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = SpatialPalette(colorScheme: colorScheme)
        let accent = viewModel.uninstallAsResetOnly ? palette.spatialOrange : palette.spatialRed

        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(accent.opacity(0.16))
                        .frame(width: 48, height: 48)
                    Image(systemName: viewModel.uninstallAsResetOnly ? "arrow.counterclockwise.circle.fill" : "shippingbox.and.arrow.backward.fill")
                        .font(.system(size: 24))
                        .foregroundStyle(accent)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(
                        viewModel.uninstallAsResetOnly
                            ? L10n.tr("Konfirmasi Reset Aplikasi", "Confirm App Reset")
                            : L10n.tr("Konfirmasi Uninstall Aplikasi", "Confirm App Uninstall")
                    )
                    .font(.headline)
                    .foregroundStyle(palette.primaryInk)
                    if let app = viewModel.selectedApp {
                        Text("\(app.name) • \(viewModel.selectedUninstallFiles.count) item (\(ByteFormatting.string(from: viewModel.selectedUninstallBytes)))")
                            .font(.subheadline)
                            .foregroundStyle(palette.secondaryInk)
                    }
                }
            }

            SpatialGlassCard(cornerRadius: 16, padding: 14, isSubCard: true) {
                VStack(alignment: .leading, spacing: 8) {
                    if viewModel.uninstallAsResetOnly {
                        Label(
                            L10n.tr(
                                "Hanya cache, preferences, dan folder data aplikasi yang dihapus. File .app utama tetap dipertahankan.",
                                "Only caches, preferences, and app data folders are removed. The main .app bundle stays intact."
                            ),
                            systemImage: "info.circle"
                        )
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                    } else {
                        Label(
                            L10n.tr(
                                "Aplikasi beserta file terkait yang dicentang akan dihapus. Jika aplikasi sedang berjalan, NataClean akan menutupnya terlebih dahulu.",
                                "The app and selected related files will be removed. If the app is running, NataClean will quit it first."
                            ),
                            systemImage: "exclamationmark.triangle"
                        )
                        .font(.caption)
                        .foregroundStyle(palette.spatialOrange)
                    }

                    if viewModel.deletionMode == .permanent {
                        Label(
                            L10n.tr(
                                "Mode Hapus Permanen aktif — file tidak melewati Trash.",
                                "Permanent Delete mode is active — files bypass Trash."
                            ),
                            systemImage: "exclamationmark.octagon.fill"
                        )
                        .font(.caption)
                        .foregroundStyle(palette.spatialRed)
                    }
                }
            }

            HStack {
                Spacer()
                Button(L10n.tr("Batal", "Cancel"), role: .cancel) {
                    viewModel.showingUninstallConfirmation = false
                }
                .buttonStyle(SpatialPillButtonStyle(variant: .frosted))
                .keyboardShortcut(.cancelAction)

                Button(
                    viewModel.uninstallAsResetOnly
                        ? L10n.tr("Reset Sekarang", "Reset Now")
                        : L10n.tr("Uninstall Sekarang", "Uninstall Now")
                ) {
                    viewModel.performUninstall()
                }
                .buttonStyle(SpatialPillButtonStyle(variant: .prominent, tint: accent))
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 480)
        .spatialGlassShell(cornerRadius: 24, showShadow: false)
    }
}

private struct CleanResultSheet: View {
    let result: CleanResult
    let onDismiss: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = SpatialPalette(colorScheme: colorScheme)
        let accent = result.failures.isEmpty ? palette.spatialGreen : palette.spatialOrange

        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(accent.opacity(0.16))
                        .frame(width: 48, height: 48)
                    Image(systemName: result.failures.isEmpty ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                        .font(.system(size: 24))
                        .foregroundStyle(accent)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.tr("Pembersihan Selesai", "Cleanup Complete"))
                        .font(.headline)
                        .foregroundStyle(palette.primaryInk)
                    if result.freedBytes > 0 && result.trashedBytes > 0 {
                        Text(L10n.tr(
                            "\(result.cleanedCount) item diproses • \(ByteFormatting.string(from: result.freedBytes)) dibebaskan, \(ByteFormatting.string(from: result.trashedBytes)) ke Trash",
                            "\(result.cleanedCount) items processed • \(ByteFormatting.string(from: result.freedBytes)) freed, \(ByteFormatting.string(from: result.trashedBytes)) to Trash"
                        ))
                        .font(.subheadline)
                        .foregroundStyle(palette.secondaryInk)
                    } else if result.trashedBytes > 0 {
                        Text(L10n.tr(
                            "\(result.cleanedCount) item dipindahkan ke Trash (\(ByteFormatting.string(from: result.trashedBytes))) • 0 B dibebaskan permanen",
                            "\(result.cleanedCount) items moved to Trash (\(ByteFormatting.string(from: result.trashedBytes))) • 0 B permanently freed"
                        ))
                        .font(.subheadline)
                        .foregroundStyle(palette.secondaryInk)
                    } else {
                        Text(L10n.tr(
                            "\(result.cleanedCount) item dibersihkan • \(ByteFormatting.string(from: result.freedBytes)) dibebaskan",
                            "\(result.cleanedCount) items cleaned • \(ByteFormatting.string(from: result.freedBytes)) freed"
                        ))
                        .font(.subheadline)
                        .foregroundStyle(palette.secondaryInk)
                    }
                }
            }

            if !result.failures.isEmpty {
                Text(L10n.tr(
                    "\(result.failures.count) item dilewati (sedang dipakai, dibatalkan, atau dilindungi):",
                    "\(result.failures.count) items skipped (in use, cancelled, or protected):"
                ))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(palette.primaryInk)

                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(result.failures) { failure in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(failure.itemName)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(palette.primaryInk)
                                Text(failure.reason)
                                    .font(.caption2)
                                    .foregroundStyle(palette.secondaryInk)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .spatialGlassCard(cornerRadius: 12, isSubCard: true)
                        }
                    }
                }
                .frame(maxHeight: 160)
            }

            HStack {
                Spacer()
                Button(L10n.tr("Tutup", "Close")) {
                    onDismiss()
                }
                .buttonStyle(SpatialPillButtonStyle(variant: .prominent, tint: palette.spatialBlue))
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 460)
        .spatialGlassShell(cornerRadius: 24, showShadow: false)
    }
}

private struct CleaningProgressOverlay: View {
    let current: Int
    let total: Int
    let itemName: String
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = SpatialPalette(colorScheme: colorScheme)

        ZStack {
            Color.black.opacity(0.22)
                .ignoresSafeArea()
            VStack(spacing: 12) {
                ProgressView(value: Double(current), total: Double(max(1, total)))
                    .progressViewStyle(.linear)
                    .tint(palette.spatialGreen)
                    .frame(width: 260)
                Text(L10n.tr("Memproses \(current) dari \(total)...", "Processing \(current) of \(total)..."))
                    .font(.headline)
                    .foregroundStyle(palette.primaryInk)
                Text(itemName)
                    .font(.caption)
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: 260)
            }
            .padding(24)
            .spatialGlassShell(cornerRadius: 22)
        }
    }
}

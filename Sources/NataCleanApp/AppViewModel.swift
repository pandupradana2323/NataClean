import AppKit
import Darwin
import Foundation
import NataCleanCore
import Observation
import ServiceManagement
import UserNotifications

enum SidebarSection: Hashable, Identifiable {
    case overview
    case performance
    case uninstaller
    case spaceLens
    case duplicates
    case devArtifacts
    case startupAgents
    case category(JunkCategory)
    case exclusions
    case history
    case settings

    var id: String {
        switch self {
        case .overview:
            return "overview"
        case .performance:
            return "performance"
        case .uninstaller:
            return "uninstaller"
        case .spaceLens:
            return "spaceLens"
        case .duplicates:
            return "duplicates"
        case .devArtifacts:
            return "devArtifacts"
        case .startupAgents:
            return "startupAgents"
        case .category(let cat):
            return "category_\(cat.rawValue)"
        case .exclusions:
            return "exclusions"
        case .history:
            return "history"
        case .settings:
            return "settings"
        }
    }
}

enum ItemSortOrder: String, CaseIterable, Identifiable {
    case largest = "Terbesar"
    case newest = "Terbaru"
    case name = "Nama"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .largest: return L10n.tr("Terbesar", "Largest")
        case .newest: return L10n.tr("Terbaru", "Newest")
        case .name: return L10n.tr("Nama", "Name")
        }
    }
}

enum ProcessSortTab: String, CaseIterable, Identifiable {
    case cpu = "CPU Tertinggi"
    case memory = "RAM Tertinggi"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cpu: return L10n.tr("CPU Tertinggi", "Highest CPU")
        case .memory: return L10n.tr("RAM Tertinggi", "Highest RAM")
        }
    }
}

struct HealthReminder: Identifiable, Hashable {
    enum Severity: Hashable {
        case warning
        case critical
    }

    enum ActionKind: Hashable {
        case deepScan
        case emptyTrash
        case boost
        case openSettings
    }

    let id: String
    let title: String
    let subtitle: String
    let severity: Severity
    let actionTitle: String
    let actionKind: ActionKind
}

@MainActor
@Observable
final class AppViewModel {
    var selectedSection: SidebarSection = .overview
    var isScanning = false
    var scanStatusText = ""
    var hasScannedOnce = false
    var scannedCategories: Set<JunkCategory> = []
    var lastScanDate: Date?
    var resultsByCategory: [JunkCategory: CategoryScanResult] = [:]
    var selectedItemIDs: Set<UUID> = []

    var appLanguage: AppLanguage {
        didSet {
            L10n.language = appLanguage
            store.saveAppLanguage(appLanguage)
            refreshHealthReminders(allowNotification: false)
        }
    }

    var appAppearance: AppAppearance {
        didSet {
            store.saveAppAppearance(appAppearance)
        }
    }

    var globalSearchText = ""
    var isCommandPaletteOpen = false
    var showingNotificationsPopover = false

    var deletionMode: DeletionMode {
        didSet {
            store.savePreferredDeletionMode(deletionMode)
        }
    }

    var installerAgeFilter: InstallerAgeFilter {
        didSet {
            store.saveInstallerAgeFilter(installerAgeFilter)
        }
    }

    var largeFileSizeFilter: LargeFileSizeFilter {
        didSet {
            store.saveLargeFileSizeFilter(largeFileSizeFilter)
        }
    }

    var quitOnWindowClose: Bool {
        didSet {
            store.saveQuitOnWindowClose(quitOnWindowClose)
        }
    }

    var healthRemindersEnabled: Bool {
        didSet {
            store.saveHealthRemindersEnabled(healthRemindersEnabled)
            if healthRemindersEnabled {
                requestNotificationAuthorizationIfNeeded()
                refreshHealthReminders(allowNotification: false)
            } else {
                healthReminders = []
            }
        }
    }

    var isCleaning = false
    var cleanProgressCount = 0
    var cleanTotalCount = 0
    var cleanCurrentItemName = ""
    var lastCleanResult: CleanResult?
    var showingCleanConfirmation = false
    var showingCleanResultSheet = false

    var isThinningSnapshots = false
    var snapshotStatusMessage: String?

    // App Uninstaller state
    var installedApps: [InstalledApp] = []
    var isScanningApps = false
    var hasScannedApps = false
    var selectedAppID: UUID?
    var selectedUninstallFileIDs: Set<UUID> = []
    var appSearchText = ""
    var showingUninstallConfirmation = false
    var uninstallAsResetOnly = false
    var isUninstalling = false

    // Live System Monitor & Menu Bar Widget state
    var systemSnapshot: SystemSnapshot = .initial
    var isRunningSpeedTest = false
    var speedTestResult: SpeedTestResult?
    var speedTestError: String?
    var isPurgingMemory = false
    var memoryActionMessage: String?
    var isLaunchAtLoginEnabled = false
    var launchAtLoginMessage: String?

    // Health Reminders
    var healthReminders: [HealthReminder] = []
    var dismissedReminderIDs: Set<String> = []
    private var lastNotificationSentDate: Date?

    // Instan Boost Performa & Top Processes
    var boostOptions = SystemBoostOptions()
    var isBoosting = false
    var boostStatusText = ""
    var lastBoostResult: SystemBoostResult?
    var lastBoostDate: Date?
    var lastBoostFreedMemoryBytes: Int64 = 0
    var topCPUProcesses: [ProcessUsageInfo] = []
    var topMemoryProcesses: [ProcessUsageInfo] = []
    var processSortTab: ProcessSortTab = .cpu
    var isLoadingProcesses = false
    var processActionMessage: String?

    // Startup Agents
    var startupAgents: [StartupAgentItem] = []
    var isScanningStartupAgents = false
    var hasScannedStartupAgents = false
    var startupAgentActionMessage: String?

    // Duplicate Finder
    var duplicateGroups: [DuplicateGroup] = []
    var selectedDuplicateFileIDs: Set<UUID> = []
    var duplicateMinSizeFilter: DuplicateMinSizeFilter {
        didSet {
            store.saveDuplicateMinSizeFilter(duplicateMinSizeFilter)
        }
    }
    var duplicateCustomDirectory: URL?
    var isScanningDuplicates = false
    var hasScannedDuplicates = false
    var duplicateScanStatus = ""
    var showingDuplicateDeleteConfirmation = false
    var duplicateSelectionNotice: String?

    // Space Lens
    var spaceLensCurrentURL: URL
    var spaceLensSnapshot: SpaceLensDirectorySnapshot?
    var isScanningSpaceLens = false
    var spaceLensStatus = ""
    var spaceLensError: String?
    var spaceLensPendingTrashEntry: SpaceLensEntry?
    var spaceLensShowTreemap = true

    // Smart Trash Watcher
    var trashWatcherEnabled: Bool {
        didSet {
            store.saveTrashWatcherEnabled(trashWatcherEnabled)
        }
    }
    var pendingTrashedApp: TrashedAppDetection?
    var selectedTrashedLeftoverIDs: Set<UUID> = []
    var showingTrashedAppSheet = false

    // Quick Trash from Menu Bar
    var isEmptyingTrashFromMenuBar = false
    var trashMenuBarMessage: String?

    // Dev & Proyek (Dormant Artifacts, iOS Backups, Docker)
    var projectArtifacts: [DevArtifactItem] = []
    var iosBackups: [DevArtifactItem] = []
    var iosBackupsPermissionDenied = false
    var iosBackupsError: String?
    var selectedDevArtifactIDs: Set<UUID> = []
    var dormantAgeFilter: DormantAgeFilter = .olderThan30Days
    var devArtifactsCustomDirectory: URL?
    var isScanningDevArtifacts = false
    var hasScannedDevArtifacts = false
    var devArtifactsScanStatus = ""
    var showingDevArtifactsConfirmation = false
    var dockerStatus: DockerDiskStatus?
    var isCheckingDocker = false
    var isPruningDocker = false
    var dockerActionMessage: String?
    var pendingDockerPrune: DockerPruneKind?

    // macOS Maintenance Toolkit & Sleep Assertions
    var runningMaintenanceAction: MaintenanceAction?
    var lastMaintenanceResult: MaintenanceActionResult?
    var pendingConfirmMaintenanceAction: MaintenanceAction?
    var sleepAssertions: [SleepAssertionInfo] = []
    var isLoadingSleepAssertions = false
    var showAllSleepAssertions = false

    // In-App Update Checker
    var isCheckingUpdates = false
    var updateCheckResult: UpdateCheckResult?
    var updateCheckError: String?
    var copiedUpdateCommand = false

    var diskSpace: DiskSpaceInfo = .empty
    var needsFullDiskAccess = false
    var excludedPaths: [String] = []
    var history: [CleanHistoryEntry] = []
    var totalFreedEver: Int64 = 0
    var isTotalFreedLegacyEstimate = false
    var searchText = ""
    var sortOrder: ItemSortOrder = .largest

    private let scanner = DiskScanner()
    private let cleaner = DiskCleaner()
    private let uninstallerService = AppUninstallerService()
    private let startupAgentsService = StartupAgentsService()
    private let duplicateFinderService = DuplicateFinderService()
    private let spaceLensService = SpaceLensService()
    private let devArtifactsService = DevArtifactsService()
    private let trashAppDetector = TrashAppDetector()
    private let monitorSampler = SystemMonitorSampler()
    private let store: ExclusionStore
    private let roots: ScanRoots
    private var scanTask: Task<Void, Never>?
    private var duplicateScanTask: Task<Void, Never>?
    private var spaceLensTask: Task<Void, Never>?
    private var devArtifactsTask: Task<Void, Never>?
    private var monitorTask: Task<Void, Never>?
    private var trashWatcherTask: Task<Void, Never>?

    init(store: ExclusionStore = ExclusionStore(), roots: ScanRoots = .live, startMonitoring: Bool = true) {
        self.store = store
        self.roots = roots
        let loadedLanguage = store.loadAppLanguage()
        L10n.language = loadedLanguage
        self.appLanguage = loadedLanguage
        self.appAppearance = store.loadAppAppearance()
        self.deletionMode = store.loadPreferredDeletionMode()
        self.installerAgeFilter = store.loadInstallerAgeFilter()
        self.largeFileSizeFilter = store.loadLargeFileSizeFilter()
        self.quitOnWindowClose = store.loadQuitOnWindowClose()
        self.healthRemindersEnabled = store.loadHealthRemindersEnabled()
        self.trashWatcherEnabled = store.loadTrashWatcherEnabled()
        self.lastScanDate = store.loadLastScanDate()
        self.duplicateMinSizeFilter = store.loadDuplicateMinSizeFilter()
        self.lastBoostDate = store.loadLastBoostDate()
        self.lastBoostFreedMemoryBytes = store.loadLastBoostFreedMemoryBytes()
        self.spaceLensCurrentURL = roots.homeDirectory
        self.excludedPaths = store.loadExcludedPaths()
        self.history = store.loadHistory()
        let freedSummary = store.loadTotalFreedSummary()
        self.totalFreedEver = freedSummary.totalFreedBytes
        self.isTotalFreedLegacyEstimate = freedSummary.isLegacyEstimate
        self.isLaunchAtLoginEnabled = SMAppService.mainApp.status == .enabled
        refreshDiskSpace()
        refreshHealthReminders(allowNotification: false)
        if startMonitoring {
            startMonitoringLoop()
            startTrashWatcherLoop()
        }
    }

    func t(_ id: String, _ en: String) -> String {
        L10n.tr(id, en, language: appLanguage)
    }

    func hasScanned(_ category: JunkCategory) -> Bool {
        scannedCategories.contains(category)
    }

    var allItems: [ScannedItem] {
        JunkCategory.allCases.flatMap { resultsByCategory[$0]?.items ?? [] }
    }

    var selectedItems: [ScannedItem] {
        allItems.filter { selectedItemIDs.contains($0.id) }
    }

    var selectedTotalBytes: Int64 {
        selectedItems.reduce(Int64(0)) { $0 + $1.sizeBytes }
    }

    var totalFoundBytes: Int64 {
        JunkCategory.allCases.reduce(Int64(0)) { $0 + (resultsByCategory[$1]?.totalBytes ?? 0) }
    }

    var hasPermanentItemsSelected: Bool {
        deletionMode == .permanent || selectedItems.contains(where: \.requiresPermanentDelete)
    }

    var hasAdminItemsSelected: Bool {
        selectedItems.contains(where: \.requiresAdminPrivilege)
    }

    var hasManualReviewItemsSelected: Bool {
        selectedItems.contains(where: { $0.category.requiresManualReview })
    }

    var selectedSafeMenuBarItems: [ScannedItem] {
        selectedItems.filter {
            !$0.requiresPermanentDelete && !$0.requiresAdminPrivilege && $0.category.defaultAutoSelect
        }
    }

    var selectedSafeTrashItemsCount: Int {
        selectedSafeMenuBarItems.count
    }

    var selectedSafeTrashBytes: Int64 {
        selectedSafeMenuBarItems.reduce(Int64(0)) { $0 + $1.sizeBytes }
    }

    var scannedTrashBytes: Int64 {
        result(for: .trash).totalBytes
    }

    var visibleHealthReminders: [HealthReminder] {
        healthReminders.filter { !dismissedReminderIDs.contains($0.id) }
    }

    var totalDuplicateWastedBytes: Int64 {
        duplicateGroups.reduce(Int64(0)) { $0 + $1.wastedBytes }
    }

    var selectedDuplicateFiles: [DuplicateFileEntry] {
        duplicateGroups.flatMap(\.files).filter { selectedDuplicateFileIDs.contains($0.id) }
    }

    var selectedDuplicateBytes: Int64 {
        selectedDuplicateFiles.reduce(Int64(0)) { $0 + $1.sizeBytes }
    }

    var filteredInstalledApps: [InstalledApp] {
        let query = appSearchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return installedApps }
        return installedApps.filter {
            $0.name.lowercased().contains(query) ||
            ($0.bundleIdentifier?.lowercased().contains(query) ?? false)
        }
    }

    var selectedApp: InstalledApp? {
        if let id = selectedAppID, let match = installedApps.first(where: { $0.id == id }) {
            return match
        }
        return filteredInstalledApps.first
    }

    var selectedUninstallFiles: [AppRelatedFile] {
        guard let app = selectedApp else { return [] }
        return app.relatedFiles.filter { file in
            if uninstallAsResetOnly && file.kind == .appBundle {
                return false
            }
            return selectedUninstallFileIDs.contains(file.id)
        }
    }

    var selectedUninstallBytes: Int64 {
        selectedUninstallFiles.reduce(Int64(0)) { $0 + $1.sizeBytes }
    }

    var totalInstalledAppsBytes: Int64 {
        installedApps.reduce(Int64(0)) { $0 + $1.totalSizeBytes }
    }

    func result(for category: JunkCategory) -> CategoryScanResult {
        resultsByCategory[category] ?? .empty(category)
    }

    func selectedItems(in category: JunkCategory) -> [ScannedItem] {
        result(for: category).items.filter { selectedItemIDs.contains($0.id) }
    }

    func selectedBytes(in category: JunkCategory) -> Int64 {
        selectedItems(in: category).reduce(Int64(0)) { $0 + $1.sizeBytes }
    }

    func refreshDiskSpace() {
        diskSpace = DiskSpaceService.currentDiskSpace()
        needsFullDiskAccess = DiskSpaceService.needsFullDiskAccessHint(roots: roots)
    }

    private func refreshTotalFreedSummary() {
        let summary = store.loadTotalFreedSummary()
        totalFreedEver = summary.totalFreedBytes
        isTotalFreedLegacyEstimate = summary.isLegacyEstimate
    }

    // MARK: - Live Monitoring

    func startMonitoringLoop() {
        monitorTask?.cancel()
        let sampler = self.monitorSampler
        monitorTask = Task {
            let initial = await sampler.sample(forceSlowRefresh: true)
            await MainActor.run {
                self.systemSnapshot = initial
                self.diskSpace = initial.diskSpace
                self.refreshHealthReminders(allowNotification: false)
            }

            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2.5))
                if Task.isCancelled { break }
                let next = await sampler.sample(forceSlowRefresh: false)
                await MainActor.run {
                    self.systemSnapshot = next
                    self.diskSpace = next.diskSpace
                    self.refreshHealthReminders(allowNotification: true)
                }
            }
        }
    }

    func refreshMonitorNow() {
        let sampler = self.monitorSampler
        Task {
            let snap = await sampler.sample(forceSlowRefresh: true)
            await MainActor.run {
                self.systemSnapshot = snap
                self.diskSpace = snap.diskSpace
                self.refreshHealthReminders(allowNotification: false)
            }
        }
    }

    func runSpeedTest() {
        guard !isRunningSpeedTest else { return }
        isRunningSpeedTest = true
        speedTestError = nil
        Task {
            let outcome = await SystemMonitorService.runSpeedTest()
            await MainActor.run {
                self.isRunningSpeedTest = false
                switch outcome {
                case .success(let res):
                    self.speedTestResult = res
                    self.speedTestError = nil
                case .failure(let err):
                    self.speedTestError = err.localizedDescription
                }
            }
        }
    }

    func freeUpMemory() {
        guard !isPurgingMemory && !isBoosting else { return }
        isPurgingMemory = true
        memoryActionMessage = nil
        Task {
            let outcome = await PrivilegedSystemCleaner.purgeMemory()
            let snap = await self.monitorSampler.sample(forceSlowRefresh: false)
            await MainActor.run {
                self.isPurgingMemory = false
                self.systemSnapshot = snap
                switch outcome {
                case .success:
                    self.memoryActionMessage = self.t("Memori cache dibebaskan.", "Cache memory freed.")
                case .failure(let error):
                    self.memoryActionMessage = error.localizedDescription
                }
                self.refreshHealthReminders(allowNotification: false)
            }
        }
    }

    func toggleLaunchAtLogin() {
        launchAtLoginMessage = nil
        do {
            if isLaunchAtLoginEnabled {
                try SMAppService.mainApp.unregister()
                isLaunchAtLoginEnabled = false
            } else {
                try SMAppService.mainApp.register()
                isLaunchAtLoginEnabled = SMAppService.mainApp.status == .enabled
                if !isLaunchAtLoginEnabled {
                    isLaunchAtLoginEnabled = true
                }
            }
        } catch {
            isLaunchAtLoginEnabled = SMAppService.mainApp.status == .enabled
            launchAtLoginMessage = t(
                "Gagal mengubah Login Item (pastikan NataClean terpasang di /Applications): \(error.localizedDescription)",
                "Failed to update Login Item (ensure NataClean is installed in /Applications): \(error.localizedDescription)"
            )
        }
    }

    // MARK: - Instan Boost Performa & Top Processes

    func runInstantBoost(useCustomOptions: Bool = false) {
        guard !isBoosting && !isPurgingMemory else { return }
        let opts = useCustomOptions ? boostOptions : SystemBoostOptions()
        isBoosting = true
        boostStatusText = t("Mempersiapkan Boost Performa...", "Preparing Performance Boost...")
        let sampler = self.monitorSampler

        Task {
            let result = await SystemBoostService.runBoost(options: opts, sampler: sampler) { status in
                Task { @MainActor in
                    self.boostStatusText = status
                }
            }
            let freshSnap = await sampler.sample(forceSlowRefresh: false)
            let procs = await SystemBoostService.fetchTopProcesses(limit: 12)

            await MainActor.run {
                self.isBoosting = false
                self.boostStatusText = ""
                self.lastBoostResult = result
                self.systemSnapshot = freshSnap
                self.diskSpace = freshSnap.diskSpace
                self.topCPUProcesses = procs.byCPU
                self.topMemoryProcesses = procs.byMemory
                if !result.wasCancelled {
                    self.lastBoostDate = result.timestamp
                    self.lastBoostFreedMemoryBytes = result.memoryFreedBytes
                    self.store.saveLastBoostDate(result.timestamp)
                    self.store.saveLastBoostFreedMemoryBytes(result.memoryFreedBytes)
                    self.memoryActionMessage = result.memoryFreedBytes > 0
                        ? "Boost: +\(ByteFormatting.string(from: result.memoryFreedBytes))"
                        : self.t("Sistem disegarkan.", "System refreshed.")
                }
                self.refreshHealthReminders(allowNotification: false)
            }
        }
    }

    func refreshTopProcesses() {
        guard !isLoadingProcesses else { return }
        isLoadingProcesses = true
        Task {
            let procs = await SystemBoostService.fetchTopProcesses(limit: 12)
            await MainActor.run {
                self.topCPUProcesses = procs.byCPU
                self.topMemoryProcesses = procs.byMemory
                self.isLoadingProcesses = false
            }
        }
    }

    func terminateProcess(_ process: ProcessUsageInfo, force: Bool) {
        guard !process.isProtectedSystemProcess else {
            processActionMessage = t(
                "Proses sistem \(process.name) dilindungi.",
                "System process \(process.name) is protected."
            )
            return
        }
        processActionMessage = nil

        var handledByAppKit = false
        if let runningApp = NSRunningApplication(processIdentifier: process.pid) {
            handledByAppKit = force ? runningApp.forceTerminate() : runningApp.terminate()
        }

        if !handledByAppKit {
            let signal = force ? SIGKILL : SIGTERM
            if kill(process.pid, signal) != 0 {
                processActionMessage = t(
                    "Tidak dapat menutup \(process.name) (PID \(process.pid)).",
                    "Unable to quit \(process.name) (PID \(process.pid))."
                )
            } else {
                processActionMessage = t(
                    "\(process.name) diminta berhenti.",
                    "\(process.name) was asked to quit."
                )
            }
        } else {
            processActionMessage = t("\(process.name) ditutup.", "\(process.name) closed.")
        }

        Task {
            try? await Task.sleep(for: .milliseconds(600))
            await MainActor.run {
                self.refreshTopProcesses()
                self.refreshSleepAssertions()
            }
        }
    }

    // MARK: - macOS Maintenance Toolkit & Sleep Assertions

    func runMaintenanceAction(_ action: MaintenanceAction) {
        guard runningMaintenanceAction == nil else { return }
        pendingConfirmMaintenanceAction = nil
        runningMaintenanceAction = action
        lastMaintenanceResult = nil

        Task {
            let result = await MaintenanceService.runAction(action)
            await MainActor.run {
                self.runningMaintenanceAction = nil
                self.lastMaintenanceResult = result
            }
        }
    }

    func refreshSleepAssertions() {
        guard !isLoadingSleepAssertions else { return }
        isLoadingSleepAssertions = true
        Task {
            let items = await MaintenanceService.fetchSleepAssertions()
            await MainActor.run {
                self.sleepAssertions = items
                self.isLoadingSleepAssertions = false
            }
        }
    }

    func terminateSleepAssertionProcess(_ assertion: SleepAssertionInfo, force: Bool) {
        let process = ProcessUsageInfo(
            pid: assertion.pid,
            name: assertion.processName,
            executablePath: assertion.processName,
            cpuPercent: 0,
            memoryBytes: 0,
            isProtectedSystemProcess: assertion.isProtectedSystemProcess
        )
        terminateProcess(process, force: force)
    }

    // MARK: - Health Reminders & Local Notifications

    func dismissHealthReminder(_ reminder: HealthReminder) {
        dismissedReminderIDs.insert(reminder.id)
    }

    func performHealthReminderAction(_ reminder: HealthReminder) {
        switch reminder.actionKind {
        case .deepScan:
            selectedSection = .overview
            startDeepScan()
        case .emptyTrash:
            selectedSection = .category(.trash)
        case .boost:
            selectedSection = .performance
            runInstantBoost()
        case .openSettings:
            selectedSection = .settings
        }
    }

    private func refreshHealthReminders(allowNotification: Bool) {
        guard healthRemindersEnabled else {
            healthReminders = []
            return
        }

        var reminders: [HealthReminder] = []

        if diskSpace.totalBytes > 0 && diskSpace.availableBytes < 15_000_000_000 {
            reminders.append(
                HealthReminder(
                    id: "low_disk",
                    title: t(
                        "Ruang Storage Hampir Penuh (\(ByteFormatting.string(from: diskSpace.availableBytes)) tersisa)",
                        "Storage Almost Full (\(ByteFormatting.string(from: diskSpace.availableBytes)) left)"
                    ),
                    subtitle: t(
                        "Jalankan Deep Scan atau cek Space Lens untuk membebaskan ruang disk.",
                        "Run Deep Scan or check Space Lens to free up disk space."
                    ),
                    severity: diskSpace.availableBytes < 10_000_000_000 ? .critical : .warning,
                    actionTitle: "Deep Scan",
                    actionKind: .deepScan
                )
            )
        }

        if systemSnapshot.memory.totalBytes > 0 && systemSnapshot.memory.pressurePercent >= 85 {
            reminders.append(
                HealthReminder(
                    id: "high_memory",
                    title: t(
                        "Tekanan RAM Tinggi (\(systemSnapshot.memory.pressurePercent)%)",
                        "High RAM Pressure (\(systemSnapshot.memory.pressurePercent)%)"
                    ),
                    subtitle: t(
                        "Gunakan Instan Boost Performa untuk membebaskan cache memori yang tidak aktif.",
                        "Use Instant Performance Boost to free inactive memory cache."
                    ),
                    severity: systemSnapshot.memory.pressurePercent >= 90 ? .critical : .warning,
                    actionTitle: t("Boost Sekarang", "Boost Now"),
                    actionKind: .boost
                )
            )
        }

        if hasScanned(.trash) && scannedTrashBytes > 2_000_000_000 {
            reminders.append(
                HealthReminder(
                    id: "large_trash",
                    title: t(
                        "Tempat Sampah Menumpuk (\(ByteFormatting.string(from: scannedTrashBytes)))",
                        "Trash Is Filling Up (\(ByteFormatting.string(from: scannedTrashBytes)))"
                    ),
                    subtitle: t(
                        "Kosongkan Tempat Sampah agar ruang penyimpanan kembali lega.",
                        "Empty Trash to reclaim storage space."
                    ),
                    severity: .warning,
                    actionTitle: t("Lihat Trash", "View Trash"),
                    actionKind: .emptyTrash
                )
            )
        }

        let sevenDaysAgo = Date().addingTimeInterval(-7 * 24 * 3600)
        if lastScanDate == nil || (lastScanDate ?? .distantPast) < sevenDaysAgo {
            reminders.append(
                HealthReminder(
                    id: "stale_scan",
                    title: lastScanDate == nil
                        ? t("Belum Pernah Scan Sampah", "No Junk Scan Run Yet")
                        : t("Sudah Lebih dari 7 Hari Sejak Scan Terakhir", "Over 7 Days Since Last Scan"),
                    subtitle: t(
                        "Pemindaian rutin membantu mencegah penumpukan cache dan installer lama.",
                        "Regular scans help prevent cache buildup and stale installers."
                    ),
                    severity: .warning,
                    actionTitle: t("Scan Sekarang", "Scan Now"),
                    actionKind: .deepScan
                )
            )
        }

        healthReminders = reminders

        if allowNotification, let top = reminders.first(where: { $0.id == "low_disk" || $0.id == "high_memory" }) {
            sendThrottledNotificationIfAllowed(for: top)
        }
    }

    private func isRunningInsideAppBundle() -> Bool {
        Bundle.main.bundleURL.pathExtension == "app" && Bundle.main.bundleIdentifier != nil
    }

    private func requestNotificationAuthorizationIfNeeded() {
        guard isRunningInsideAppBundle() else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    private func sendThrottledNotificationIfAllowed(for reminder: HealthReminder) {
        guard healthRemindersEnabled, isRunningInsideAppBundle() else { return }
        let now = Date()
        if let last = lastNotificationSentDate, now.timeIntervalSince(last) < 21_600 {
            return
        }
        lastNotificationSentDate = now

        let title = reminder.title
        let body = reminder.subtitle
        let identifier = "nataclean.health.\(reminder.id)"
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            let authorized = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
            guard authorized else { return }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
            let request = UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
            UNUserNotificationCenter.current().add(request)
        }
    }

    // MARK: - Smart Trash Watcher

    func startTrashWatcherLoop() {
        trashWatcherTask?.cancel()
        let detector = self.trashAppDetector
        let currentRoots = self.roots

        trashWatcherTask = Task {
            await detector.seedExistingTrash(roots: currentRoots)

            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                if Task.isCancelled { break }
                let enabled = await MainActor.run { self.trashWatcherEnabled }
                guard enabled else { continue }

                let detections = await detector.checkForNewlyTrashedApps(roots: currentRoots)
                if let latest = detections.last {
                    await MainActor.run {
                        self.pendingTrashedApp = latest
                        self.selectedTrashedLeftoverIDs = Set(latest.leftoverFiles.map(\.id))
                        self.sendTrashedAppNotificationIfAllowed(for: latest)
                    }
                }
            }
        }
    }

    private func sendTrashedAppNotificationIfAllowed(for detection: TrashedAppDetection) {
        guard trashWatcherEnabled, isRunningInsideAppBundle() else { return }
        requestNotificationAuthorizationIfNeeded()

        let appName = detection.appName
        let count = detection.leftoverFiles.count
        let sizeText = ByteFormatting.string(from: detection.totalLeftoverBytes)
        let identifier = "nataclean.trashwatcher.\(detection.id.uuidString)"

        UNUserNotificationCenter.current().getNotificationSettings { settings in
            let authorized = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
            guard authorized else { return }
            let content = UNMutableNotificationContent()
            content.title = "Sisa Aplikasi Terdeteksi: \(appName)"
            content.body = "Ditemukan \(count) file sisa (\(sizeText)) di ~/Library. Buka NataClean untuk membersihkannya."
            content.sound = .default
            let request = UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
            UNUserNotificationCenter.current().add(request)
        }
    }

    func openTrashedAppCleanupSheet() {
        guard pendingTrashedApp != nil else { return }
        showingTrashedAppSheet = true
    }

    func dismissPendingTrashedApp() {
        pendingTrashedApp = nil
        selectedTrashedLeftoverIDs.removeAll()
        showingTrashedAppSheet = false
    }

    func toggleTrashedLeftoverFile(_ file: AppRelatedFile) {
        if selectedTrashedLeftoverIDs.contains(file.id) {
            selectedTrashedLeftoverIDs.remove(file.id)
        } else {
            selectedTrashedLeftoverIDs.insert(file.id)
        }
    }

    var selectedTrashedLeftoverFiles: [AppRelatedFile] {
        guard let pending = pendingTrashedApp else { return [] }
        return pending.leftoverFiles.filter { selectedTrashedLeftoverIDs.contains($0.id) }
    }

    var selectedTrashedLeftoverBytes: Int64 {
        selectedTrashedLeftoverFiles.reduce(Int64(0)) { $0 + $1.sizeBytes }
    }

    func cleanPendingTrashedAppLeftovers() {
        guard let pending = pendingTrashedApp else { return }
        let files = selectedTrashedLeftoverFiles
        guard !files.isEmpty, !isCleaning else { return }

        showingTrashedAppSheet = false
        isCleaning = true
        cleanProgressCount = 0
        cleanTotalCount = files.count
        cleanCurrentItemName = files.first?.name ?? pending.appName

        let dummyApp = InstalledApp(
            name: pending.appName,
            bundleIdentifier: pending.bundleIdentifier,
            version: nil,
            bundleURL: pending.trashedAppURL,
            bundleSizeBytes: 0,
            modifiedDate: nil,
            relatedFiles: pending.leftoverFiles,
            totalSizeBytes: pending.totalLeftoverBytes
        )
        let modeToUse = deletionMode
        let currentRoots = roots
        let currentExclusions = Set(excludedPaths)
        let service = self.uninstallerService

        Task {
            let result = await service.uninstall(
                app: dummyApp,
                selectedFiles: files,
                mode: modeToUse,
                roots: currentRoots,
                excludedPaths: currentExclusions
            ) { current, total, name in
                Task { @MainActor in
                    self.cleanProgressCount = current
                    self.cleanTotalCount = total
                    self.cleanCurrentItemName = name
                }
            }

            await MainActor.run {
                if result.cleanedCount > 0 {
                    let entry = CleanHistoryEntry(
                        timestamp: result.timestamp,
                        cleanedCount: result.cleanedCount,
                        freedBytes: result.freedBytes,
                        trashedBytes: result.trashedBytes,
                        mode: result.mode,
                        categories: [.appLeftovers]
                    )
                    self.history = self.store.appendHistory(entry)
                    self.refreshTotalFreedSummary()
                }

                self.lastCleanResult = result
                self.isCleaning = false
                self.pendingTrashedApp = nil
                self.selectedTrashedLeftoverIDs.removeAll()
                self.showingCleanResultSheet = true
                self.refreshDiskSpace()
                self.refreshMonitorNow()
            }
        }
    }

    // MARK: - Junk Scanner & Cleaner

    func startScan() {
        startDeepScan()
    }

    func startQuickScan() {
        runScan(categories: JunkCategory.dailyCategories)
    }

    func startDeepScan() {
        runScan(categories: JunkCategory.allCases)
    }

    private func runScan(categories: [JunkCategory]) {
        guard !isScanning && !isCleaning else { return }
        scanTask?.cancel()
        isScanning = true
        scanStatusText = "Mempersiapkan pemindaian..."
        refreshDiskSpace()

        let currentExclusions = Set(excludedPaths)
        let currentAgeFilter = installerAgeFilter
        let currentLargeFileFilter = largeFileSizeFilter
        let currentMode = deletionMode
        let currentRoots = roots
        let scanner = self.scanner

        scanTask = Task {
            let results = await scanner.scan(
                categories: categories,
                roots: currentRoots,
                excludedPaths: currentExclusions,
                installerAgeFilter: currentAgeFilter,
                largeFileSizeFilter: currentLargeFileFilter
            ) { [weak self] status in
                Task { @MainActor in
                    self?.scanStatusText = status
                }
            }

            guard !Task.isCancelled else {
                await MainActor.run {
                    self.isScanning = false
                    self.scanStatusText = ""
                }
                return
            }

            await MainActor.run {
                for (category, res) in results {
                    if let existing = self.resultsByCategory[category] {
                        let oldIDs = Set(existing.items.map(\.id))
                        self.selectedItemIDs.subtract(oldIDs)
                    }
                    self.resultsByCategory[category] = res
                    self.scannedCategories.insert(category)
                }
                self.applyDefaultSelections(results: results, mode: currentMode)
                let now = Date()
                self.hasScannedOnce = true
                self.lastScanDate = now
                self.store.saveLastScanDate(now)
                self.isScanning = false
                self.scanStatusText = ""
                if let trashResult = results[.trash], trashResult.permissionDenied {
                    self.needsFullDiskAccess = true
                }
                self.refreshHealthReminders(allowNotification: false)
            }
        }
    }

    func rescanCategory(_ category: JunkCategory) {
        guard !isScanning && !isCleaning else { return }
        isScanning = true
        scanStatusText = "Memindai \(category.title)..."

        let currentExclusions = Set(excludedPaths)
        let currentAgeFilter = installerAgeFilter
        let currentLargeFileFilter = largeFileSizeFilter
        let currentMode = deletionMode
        let currentRoots = roots
        let scanner = self.scanner

        scanTask = Task {
            let updated = await scanner.scan(
                category: category,
                roots: currentRoots,
                excludedPaths: currentExclusions,
                installerAgeFilter: currentAgeFilter,
                largeFileSizeFilter: currentLargeFileFilter
            )

            guard !Task.isCancelled else {
                await MainActor.run {
                    self.isScanning = false
                    self.scanStatusText = ""
                }
                return
            }

            await MainActor.run {
                let oldIDs = Set(self.result(for: category).items.map(\.id))
                self.selectedItemIDs.subtract(oldIDs)
                self.resultsByCategory[category] = updated
                self.scannedCategories.insert(category)
                if category.defaultAutoSelect && !(category == .trash && currentMode == .moveToTrash) {
                    for item in updated.items {
                        self.selectedItemIDs.insert(item.id)
                    }
                }
                let now = Date()
                self.hasScannedOnce = true
                self.lastScanDate = now
                self.store.saveLastScanDate(now)
                self.isScanning = false
                self.scanStatusText = ""
                self.refreshHealthReminders(allowNotification: false)
            }
        }
    }

    func rescanInstallersOnly() {
        rescanCategory(.oldInstallers)
    }

    func cancelScan() {
        scanTask?.cancel()
        scanTask = nil
        isScanning = false
        scanStatusText = ""
    }

    private func applyDefaultSelections(results: [JunkCategory: CategoryScanResult], mode: DeletionMode) {
        for (category, res) in results {
            guard category.defaultAutoSelect else { continue }
            if category == .trash && mode == .moveToTrash {
                continue
            }
            for item in res.items {
                selectedItemIDs.insert(item.id)
            }
        }
    }

    func toggleSelection(for item: ScannedItem) {
        if selectedItemIDs.contains(item.id) {
            selectedItemIDs.remove(item.id)
        } else {
            selectedItemIDs.insert(item.id)
        }
    }

    func isSelected(_ item: ScannedItem) -> Bool {
        selectedItemIDs.contains(item.id)
    }

    func selectAll(in category: JunkCategory) {
        for item in result(for: category).items {
            selectedItemIDs.insert(item.id)
        }
    }

    func deselectAll(in category: JunkCategory) {
        for item in result(for: category).items {
            selectedItemIDs.remove(item.id)
        }
    }

    func requestCleanConfirmation() {
        guard !selectedItems.isEmpty && !isCleaning && !isScanning else { return }
        showingCleanConfirmation = true
    }

    func performClean(overrideItems: [ScannedItem]? = nil, overrideMode: DeletionMode? = nil) {
        let itemsToClean = overrideItems ?? selectedItems
        let modeToUse = overrideMode ?? deletionMode
        guard !itemsToClean.isEmpty, !isCleaning, !isScanning else { return }

        showingCleanConfirmation = false
        isCleaning = true
        cleanProgressCount = 0
        cleanTotalCount = itemsToClean.count
        cleanCurrentItemName = itemsToClean.first?.name ?? ""

        let currentExclusions = Set(excludedPaths)
        let currentRoots = roots
        let cleaner = self.cleaner

        Task {
            let result = await cleaner.clean(
                items: itemsToClean,
                mode: modeToUse,
                roots: currentRoots,
                excludedPaths: currentExclusions
            ) { current, total, name in
                Task { @MainActor in
                    self.cleanProgressCount = current
                    self.cleanTotalCount = total
                    self.cleanCurrentItemName = name
                }
            }

            await MainActor.run {
                let failedPaths = Set(result.failures.map(\.path))
                let attemptedIDs = Set(itemsToClean.map(\.id))
                let succeededItems = itemsToClean.filter { !failedPaths.contains($0.displayPath) }
                let succeededIDs = Set(succeededItems.map(\.id))

                for category in JunkCategory.allCases {
                    if let existing = self.resultsByCategory[category] {
                        let remaining = existing.items.filter { !succeededIDs.contains($0.id) }
                        let remainingTotal = remaining.reduce(Int64(0)) { $0 + $1.sizeBytes }
                        self.resultsByCategory[category] = CategoryScanResult(
                            category: category,
                            items: remaining,
                            totalBytes: remainingTotal,
                            permissionDenied: existing.permissionDenied,
                            errorMessage: existing.errorMessage
                        )
                    }
                }
                self.selectedItemIDs.subtract(attemptedIDs)

                if result.cleanedCount > 0 {
                    let affectedCategories = Array(Set(succeededItems.map(\.category))).sorted { $0.rawValue < $1.rawValue }
                    let entry = CleanHistoryEntry(
                        timestamp: result.timestamp,
                        cleanedCount: result.cleanedCount,
                        freedBytes: result.freedBytes,
                        trashedBytes: result.trashedBytes,
                        mode: result.mode,
                        categories: affectedCategories
                    )
                    self.history = self.store.appendHistory(entry)
                    self.refreshTotalFreedSummary()
                }

                self.lastCleanResult = result
                self.isCleaning = false
                self.showingCleanResultSheet = true
                self.refreshDiskSpace()
                self.refreshMonitorNow()
                self.refreshHealthReminders(allowNotification: false)
            }
        }
    }

    func quickMoveToTrashFromMenuBar() {
        let safeItems = selectedSafeMenuBarItems
        guard !safeItems.isEmpty else { return }
        performClean(overrideItems: safeItems, overrideMode: .moveToTrash)
    }

    func quickEmptyTrash() {
        guard !isEmptyingTrashFromMenuBar && !isCleaning && !isScanning else { return }
        isEmptyingTrashFromMenuBar = true
        trashMenuBarMessage = nil

        let currentRoots = roots
        let currentExclusions = Set(excludedPaths)
        let scanner = self.scanner
        let cleaner = self.cleaner

        Task {
            let trashScan = await scanner.scan(
                category: .trash,
                roots: currentRoots,
                excludedPaths: currentExclusions
            )
            if trashScan.permissionDenied {
                await MainActor.run {
                    self.isEmptyingTrashFromMenuBar = false
                    self.needsFullDiskAccess = true
                    self.trashMenuBarMessage = "Perlu Full Disk Access untuk mengakses ~/.Trash."
                }
                return
            }
            if trashScan.items.isEmpty {
                await MainActor.run {
                    self.resultsByCategory[.trash] = trashScan
                    self.scannedCategories.insert(.trash)
                    self.isEmptyingTrashFromMenuBar = false
                    self.trashMenuBarMessage = "Tempat Sampah sudah kosong."
                }
                return
            }

            let cleanRes = await cleaner.clean(
                items: trashScan.items,
                mode: .permanent,
                roots: currentRoots,
                excludedPaths: currentExclusions
            )

            await MainActor.run {
                let failedPaths = Set(cleanRes.failures.map(\.path))
                let remaining = trashScan.items.filter { failedPaths.contains($0.displayPath) }
                let remainingBytes = remaining.reduce(Int64(0)) { $0 + $1.sizeBytes }
                self.resultsByCategory[.trash] = CategoryScanResult(
                    category: .trash,
                    items: remaining,
                    totalBytes: remainingBytes,
                    permissionDenied: false,
                    errorMessage: nil
                )
                self.scannedCategories.insert(.trash)
                if cleanRes.cleanedCount > 0 {
                    let entry = CleanHistoryEntry(
                        timestamp: cleanRes.timestamp,
                        cleanedCount: cleanRes.cleanedCount,
                        freedBytes: cleanRes.freedBytes,
                        trashedBytes: cleanRes.trashedBytes,
                        mode: .permanent,
                        categories: [.trash]
                    )
                    self.history = self.store.appendHistory(entry)
                    self.refreshTotalFreedSummary()
                }
                self.isEmptyingTrashFromMenuBar = false
                self.trashMenuBarMessage = cleanRes.cleanedCount > 0
                    ? "Trash dikosongkan (\(ByteFormatting.string(from: cleanRes.freedBytes)))."
                    : "Tidak ada item Trash yang dihapus."
                self.refreshDiskSpace()
                self.refreshMonitorNow()
                self.refreshHealthReminders(allowNotification: false)
            }
        }
    }

    func thinTimeMachineSnapshots() {
        guard !isThinningSnapshots && !isCleaning && !isScanning else { return }
        isThinningSnapshots = true
        snapshotStatusMessage = "Menunggu otorisasi Administrator..."

        Task {
            let outcome = await PrivilegedSystemCleaner.thinLocalSnapshots(targetBytes: 10_000_000_000)
            await MainActor.run {
                self.isThinningSnapshots = false
                switch outcome {
                case .success(let output):
                    self.snapshotStatusMessage = output.isEmpty
                        ? "Snapshot lokal berhasil ditipiskan."
                        : "Snapshot lokal ditipiskan: \(output)"
                    self.refreshDiskSpace()
                    self.refreshMonitorNow()
                    self.rescanCategory(.systemDeepClean)
                case .failure(let error):
                    self.snapshotStatusMessage = error.localizedDescription
                }
            }
        }
    }

    // MARK: - App Uninstaller

    func scanInstalledApps() {
        guard !isScanningApps && !isUninstalling else { return }
        isScanningApps = true
        let service = self.uninstallerService
        let currentRoots = roots

        Task {
            let apps = await service.scanInstalledApps(roots: currentRoots)
            await MainActor.run {
                self.installedApps = apps
                self.hasScannedApps = true
                self.isScanningApps = false
                if let current = self.selectedAppID,
                   let matched = apps.first(where: { $0.id == current }) {
                    self.selectApp(matched)
                } else if let first = apps.first {
                    self.selectApp(first)
                } else {
                    self.selectedAppID = nil
                    self.selectedUninstallFileIDs = []
                }
            }
        }
    }

    func selectApp(_ app: InstalledApp) {
        selectedAppID = app.id
        selectedUninstallFileIDs = Set(app.relatedFiles.map(\.id))
    }

    func toggleUninstallFile(_ file: AppRelatedFile) {
        if selectedUninstallFileIDs.contains(file.id) {
            selectedUninstallFileIDs.remove(file.id)
        } else {
            selectedUninstallFileIDs.insert(file.id)
        }
    }

    func isUninstallFileSelected(_ file: AppRelatedFile) -> Bool {
        selectedUninstallFileIDs.contains(file.id)
    }

    func uninstallExclusionReason(for file: AppRelatedFile) -> String? {
        let validation = PathSafetyGuard.validateAppUninstallFile(
            url: file.url,
            kind: file.kind,
            roots: roots,
            excludedPaths: Set(excludedPaths)
        )
        if case .failure(let safetyError) = validation {
            return safetyError.localizedDescription
        }
        return nil
    }

    func requestUninstall(resetOnly: Bool) {
        guard selectedApp != nil && !isUninstalling && !isScanningApps else { return }
        uninstallAsResetOnly = resetOnly
        guard !selectedUninstallFiles.isEmpty else { return }
        showingUninstallConfirmation = true
    }

    func performUninstall() {
        guard let app = selectedApp else { return }
        let filesToRemove = selectedUninstallFiles
        guard !filesToRemove.isEmpty, !isUninstalling else { return }

        showingUninstallConfirmation = false
        isUninstalling = true
        isCleaning = true
        cleanProgressCount = 0
        cleanTotalCount = filesToRemove.count
        cleanCurrentItemName = filesToRemove.first?.name ?? app.name

        if let bundleID = app.bundleIdentifier {
            let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            for runningApp in running {
                runningApp.terminate()
            }
        }

        let modeToUse = deletionMode
        let currentRoots = roots
        let currentExclusions = Set(excludedPaths)
        let service = self.uninstallerService
        let wasResetOnly = uninstallAsResetOnly

        Task {
            let result = await service.uninstall(
                app: app,
                selectedFiles: filesToRemove,
                mode: modeToUse,
                roots: currentRoots,
                excludedPaths: currentExclusions
            ) { current, total, name in
                Task { @MainActor in
                    self.cleanProgressCount = current
                    self.cleanTotalCount = total
                    self.cleanCurrentItemName = name
                }
            }

            await MainActor.run {
                if result.cleanedCount > 0 {
                    let entry = CleanHistoryEntry(
                        timestamp: result.timestamp,
                        cleanedCount: result.cleanedCount,
                        freedBytes: result.freedBytes,
                        trashedBytes: result.trashedBytes,
                        mode: result.mode,
                        categories: [.appLeftovers]
                    )
                    self.history = self.store.appendHistory(entry)
                    self.refreshTotalFreedSummary()
                }

                self.lastCleanResult = result
                self.isUninstalling = false
                self.isCleaning = false
                self.showingCleanResultSheet = true
                self.refreshDiskSpace()
                self.refreshMonitorNow()

                let removedAppBundle = !wasResetOnly &&
                    filesToRemove.contains(where: { $0.kind == .appBundle }) &&
                    !result.failures.contains(where: { $0.itemName == app.bundleURL.lastPathComponent })

                if removedAppBundle {
                    self.installedApps.removeAll { $0.id == app.id }
                    if let next = self.filteredInstalledApps.first {
                        self.selectApp(next)
                    } else {
                        self.selectedAppID = nil
                        self.selectedUninstallFileIDs = []
                    }
                } else {
                    self.scanInstalledApps()
                }
            }
        }
    }

    // MARK: - Startup Agents

    func scanStartupAgents() {
        guard !isScanningStartupAgents else { return }
        isScanningStartupAgents = true
        startupAgentActionMessage = nil
        let service = self.startupAgentsService
        let currentRoots = roots

        Task {
            let agents = await service.scanAgents(roots: currentRoots)
            await MainActor.run {
                self.startupAgents = agents
                self.hasScannedStartupAgents = true
                self.isScanningStartupAgents = false
            }
        }
    }

    func toggleStartupAgent(_ agent: StartupAgentItem) {
        startupAgentActionMessage = nil
        let targetState = !agent.isEnabled
        let service = self.startupAgentsService
        let currentRoots = roots

        Task {
            let result = await service.setAgentEnabled(agent, enabled: targetState)
            let updatedAgents = await service.scanAgents(roots: currentRoots)
            await MainActor.run {
                self.startupAgents = updatedAgents
                switch result {
                case .success:
                    self.startupAgentActionMessage = "\(agent.displayName) berhasil \(targetState ? "diaktifkan" : "dinonaktifkan")."
                case .failure(let error):
                    self.startupAgentActionMessage = error.localizedDescription
                }
            }
        }
    }

    // MARK: - Duplicate Finder

    func setDuplicateCustomDirectory(_ url: URL?) {
        duplicateCustomDirectory = url
        duplicateGroups = []
        selectedDuplicateFileIDs.removeAll()
        hasScannedDuplicates = false
        duplicateSelectionNotice = nil
        if url != nil {
            scanDuplicates()
        }
    }

    func cancelDuplicateScan() {
        duplicateScanTask?.cancel()
        duplicateScanTask = nil
        isScanningDuplicates = false
        duplicateScanStatus = ""
    }

    func scanDuplicates() {
        guard !isScanningDuplicates && !isCleaning else { return }
        duplicateScanTask?.cancel()
        isScanningDuplicates = true
        duplicateScanStatus = "Memulai pemindaian file duplikat..."
        duplicateSelectionNotice = nil

        let service = self.duplicateFinderService
        let currentRoots = roots
        let currentExclusions = Set(excludedPaths)
        let minSize = duplicateMinSizeFilter.rawValue
        let customDirs = duplicateCustomDirectory.map { [$0] }

        duplicateScanTask = Task {
            let groups = await service.scanDuplicates(
                roots: currentRoots,
                excludedPaths: currentExclusions,
                minSizeBytes: minSize,
                customDirectories: customDirs
            ) { status in
                Task { @MainActor in
                    self.duplicateScanStatus = status
                }
            }

            guard !Task.isCancelled else {
                await MainActor.run {
                    self.isScanningDuplicates = false
                    self.duplicateScanStatus = ""
                }
                return
            }

            await MainActor.run {
                self.duplicateGroups = groups
                self.selectedDuplicateFileIDs = DuplicateFinderService.smartSelectedDuplicateIDs(groups: groups)
                self.hasScannedDuplicates = true
                self.isScanningDuplicates = false
                self.duplicateScanStatus = ""
            }
        }
    }

    func selectSmartDuplicates(keepNewest: Bool = false) {
        duplicateSelectionNotice = nil
        selectedDuplicateFileIDs = DuplicateFinderService.smartSelectedDuplicateIDs(
            groups: duplicateGroups,
            keepNewest: keepNewest
        )
    }

    func clearDuplicateSelection() {
        duplicateSelectionNotice = nil
        selectedDuplicateFileIDs.removeAll()
    }

    func toggleDuplicateFile(_ file: DuplicateFileEntry, in group: DuplicateGroup) {
        duplicateSelectionNotice = nil
        if selectedDuplicateFileIDs.contains(file.id) {
            selectedDuplicateFileIDs.remove(file.id)
        } else {
            let selectedOthersCount = group.files.filter { $0.id != file.id && selectedDuplicateFileIDs.contains($0.id) }.count
            if selectedOthersCount >= group.files.count - 1 {
                duplicateSelectionNotice = "Minimal 1 salinan dalam setiap grup harus dipertahankan."
                return
            }
            selectedDuplicateFileIDs.insert(file.id)
        }
    }

    func performDuplicateDelete() {
        let chosenIDs = selectedDuplicateFileIDs
        guard !chosenIDs.isEmpty, !isCleaning, !isScanningDuplicates else { return }

        showingDuplicateDeleteConfirmation = false
        isCleaning = true
        cleanProgressCount = 0
        cleanTotalCount = chosenIDs.count
        cleanCurrentItemName = "Menghapus file duplikat..."

        let currentGroups = duplicateGroups
        let modeToUse = deletionMode
        let currentRoots = roots
        let currentExclusions = Set(excludedPaths)
        let customDirs = duplicateCustomDirectory.map { [$0] }
        let service = self.duplicateFinderService

        Task {
            let result = await service.removeDuplicates(
                selectedIDs: chosenIDs,
                groups: currentGroups,
                mode: modeToUse,
                roots: currentRoots,
                excludedPaths: currentExclusions,
                customDirectories: customDirs
            ) { current, total, name in
                Task { @MainActor in
                    self.cleanProgressCount = current
                    self.cleanTotalCount = total
                    self.cleanCurrentItemName = name
                }
            }

            await MainActor.run {
                let failedPaths = Set(result.failures.map(\.path))
                let deletedIDs = Set(
                    currentGroups
                        .flatMap(\.files)
                        .filter { chosenIDs.contains($0.id) && !failedPaths.contains($0.displayPath) }
                        .map(\.id)
                )

                var updatedGroups: [DuplicateGroup] = []
                for group in currentGroups {
                    let remaining = group.files.filter { !deletedIDs.contains($0.id) }
                    if remaining.count >= 2 {
                        updatedGroups.append(
                            DuplicateGroup(id: group.id, fileSizeBytes: group.fileSizeBytes, files: remaining)
                        )
                    }
                }
                self.duplicateGroups = updatedGroups
                self.selectedDuplicateFileIDs.subtract(chosenIDs)

                if result.cleanedCount > 0 {
                    let entry = CleanHistoryEntry(
                        timestamp: result.timestamp,
                        cleanedCount: result.cleanedCount,
                        freedBytes: result.freedBytes,
                        trashedBytes: result.trashedBytes,
                        mode: result.mode,
                        categories: [.largeFiles]
                    )
                    self.history = self.store.appendHistory(entry)
                    self.refreshTotalFreedSummary()
                }

                self.lastCleanResult = result
                self.isCleaning = false
                self.showingCleanResultSheet = true
                self.refreshDiskSpace()
                self.refreshMonitorNow()
            }
        }
    }

    // MARK: - Space Lens

    func scanSpaceLens(at url: URL? = nil) {
        let target = url ?? spaceLensCurrentURL
        spaceLensCurrentURL = target
        spaceLensTask?.cancel()
        isScanningSpaceLens = true
        spaceLensStatus = "Menghitung ukuran folder..."
        spaceLensError = nil

        let service = self.spaceLensService
        let currentRoots = roots
        let currentExclusions = Set(excludedPaths)

        spaceLensTask = Task {
            let snapshot = await service.scanDirectory(
                at: target,
                roots: currentRoots,
                excludedPaths: currentExclusions
            ) { status in
                Task { @MainActor in
                    self.spaceLensStatus = status
                }
            }
            guard !Task.isCancelled else {
                await MainActor.run {
                    self.isScanningSpaceLens = false
                    self.spaceLensStatus = ""
                }
                return
            }
            await MainActor.run {
                self.spaceLensSnapshot = snapshot
                self.isScanningSpaceLens = false
                self.spaceLensStatus = ""
            }
        }
    }

    func spaceLensGoUp() {
        let homeCanonical = PathSafetyGuard.canonicalPath(roots.homeDirectory)
        let currentCanonical = PathSafetyGuard.canonicalPath(spaceLensCurrentURL)
        guard currentCanonical != homeCanonical && currentCanonical != "/" else { return }
        let parent = spaceLensCurrentURL.deletingLastPathComponent()
        scanSpaceLens(at: parent)
    }

    func spaceLensBreadcrumbs() -> [URL] {
        let homeCanonical = PathSafetyGuard.canonicalPath(roots.homeDirectory)
        let currentCanonical = PathSafetyGuard.canonicalPath(spaceLensCurrentURL)
        if currentCanonical == homeCanonical || currentCanonical.hasPrefix(homeCanonical + "/") {
            var crumbs: [URL] = [roots.homeDirectory]
            if currentCanonical.hasPrefix(homeCanonical + "/") {
                let rel = String(currentCanonical.dropFirst(homeCanonical.count + 1))
                var cursor = roots.homeDirectory
                for part in rel.split(separator: "/").map(String.init) {
                    cursor = cursor.appendingPathComponent(part, isDirectory: true)
                    crumbs.append(cursor)
                }
            }
            return crumbs
        }

        var crumbs: [URL] = [URL(fileURLWithPath: "/", isDirectory: true)]
        var cursor = URL(fileURLWithPath: "/", isDirectory: true)
        for part in currentCanonical.split(separator: "/").map(String.init) {
            cursor = cursor.appendingPathComponent(part, isDirectory: true)
            crumbs.append(cursor)
        }
        return crumbs
    }

    func confirmTrashSpaceLensEntry(_ entry: SpaceLensEntry) {
        spaceLensPendingTrashEntry = nil
        spaceLensError = nil
        let service = self.spaceLensService
        let currentRoots = roots
        let currentExclusions = Set(excludedPaths)

        Task {
            let outcome = await service.moveToTrash(
                entry: entry,
                roots: currentRoots,
                excludedPaths: currentExclusions
            )
            await MainActor.run {
                switch outcome {
                case .success(let trashed):
                    let historyEntry = CleanHistoryEntry(
                        timestamp: Date(),
                        cleanedCount: 1,
                        freedBytes: 0,
                        trashedBytes: trashed,
                        mode: .moveToTrash,
                        categories: [.largeFiles]
                    )
                    self.history = self.store.appendHistory(historyEntry)
                    self.totalFreedEver = self.store.loadTotalFreedBytesEver()
                    self.refreshDiskSpace()
                    self.refreshMonitorNow()
                    self.scanSpaceLens(at: self.spaceLensCurrentURL)
                case .failure(let error):
                    self.spaceLensError = error.localizedDescription
                }
            }
        }
    }

    // MARK: - Exclusions & History

    func exclude(item: ScannedItem) {
        guard case .filesystem = item.kind else { return }
        excludedPaths = store.addExcludedPath(item.url.path)
        selectedItemIDs.remove(item.id)
        if let existing = resultsByCategory[item.category] {
            let remaining = existing.items.filter { $0.id != item.id }
            let remainingTotal = remaining.reduce(Int64(0)) { $0 + $1.sizeBytes }
            resultsByCategory[item.category] = CategoryScanResult(
                category: item.category,
                items: remaining,
                totalBytes: remainingTotal,
                permissionDenied: existing.permissionDenied,
                errorMessage: existing.errorMessage
            )
        }
    }

    func addExclusion(url: URL) {
        excludedPaths = store.addExcludedPath(url.path)
    }

    func removeExclusion(path: String) {
        excludedPaths = store.removeExcludedPath(path)
    }

    func clearHistory() {
        store.clearHistory()
        history = []
    }

    func revealInFinder(_ item: ScannedItem) {
        guard case .filesystem = item.kind else { return }
        NSWorkspace.shared.activateFileViewerSelecting([item.url])
    }

    func revealURLInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func openFullDiskAccessSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Dev & Proyek (Dormant Artifacts, iOS Backups, Docker)

    var allDevArtifacts: [DevArtifactItem] {
        projectArtifacts + iosBackups
    }

    var selectedDevArtifacts: [DevArtifactItem] {
        allDevArtifacts.filter { selectedDevArtifactIDs.contains($0.id) }
    }

    var selectedDevArtifactBytes: Int64 {
        selectedDevArtifacts.reduce(Int64(0)) { $0 + $1.sizeBytes }
    }

    var totalDevArtifactsBytes: Int64 {
        allDevArtifacts.reduce(Int64(0)) { $0 + $1.sizeBytes }
    }

    var allowedDevArtifactProjectRoots: [URL] {
        if let custom = devArtifactsCustomDirectory {
            return [custom]
        }
        return DevArtifactsService.defaultProjectRoots(roots: roots)
    }

    func chooseDevArtifactsFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.message = t(
            "Pilih folder proyek untuk memindai artefak build (node_modules, .venv, target, .build).",
            "Choose a project folder to scan build artifacts (node_modules, .venv, target, .build)."
        )
        if panel.runModal() == .OK, let url = panel.url {
            devArtifactsCustomDirectory = url
            scanDevArtifacts()
        }
    }

    func resetDevArtifactsFolder() {
        devArtifactsCustomDirectory = nil
        scanDevArtifacts()
    }

    func scanDevArtifacts() {
        guard !isScanningDevArtifacts && !isCleaning else { return }
        devArtifactsTask?.cancel()
        isScanningDevArtifacts = true
        devArtifactsScanStatus = t("Memindai artefak proyek & backup iOS...", "Scanning project artifacts & iOS backups...")

        let service = self.devArtifactsService
        let currentRoots = roots
        let currentExclusions = Set(excludedPaths)
        let targetDirs = allowedDevArtifactProjectRoots
        let minDays = dormantAgeFilter.rawValue

        devArtifactsTask = Task {
            async let projectsTask = service.scanProjectArtifacts(
                directories: targetDirs,
                minDormantDays: minDays,
                roots: currentRoots,
                excludedPaths: currentExclusions
            ) { status in
                Task { @MainActor in
                    self.devArtifactsScanStatus = status
                }
            }
            async let backupsTask = service.scanIOSBackups(
                roots: currentRoots,
                excludedPaths: currentExclusions
            )
            async let dockerTask = service.checkDockerDiskUsage()

            let (projects, backupsRes, docker) = await (projectsTask, backupsTask, dockerTask)

            guard !Task.isCancelled else {
                await MainActor.run {
                    self.isScanningDevArtifacts = false
                    self.devArtifactsScanStatus = ""
                }
                return
            }

            await MainActor.run {
                self.projectArtifacts = projects
                self.iosBackups = backupsRes.items
                self.iosBackupsPermissionDenied = backupsRes.permissionDenied
                self.iosBackupsError = backupsRes.errorMessage
                self.dockerStatus = docker
                self.selectedDevArtifactIDs.removeAll()
                self.hasScannedDevArtifacts = true
                self.isScanningDevArtifacts = false
                self.devArtifactsScanStatus = ""
            }
        }
    }

    func cancelDevArtifactsScan() {
        devArtifactsTask?.cancel()
        devArtifactsTask = nil
        isScanningDevArtifacts = false
        devArtifactsScanStatus = ""
    }

    func toggleDevArtifact(_ item: DevArtifactItem) {
        if selectedDevArtifactIDs.contains(item.id) {
            selectedDevArtifactIDs.remove(item.id)
        } else {
            selectedDevArtifactIDs.insert(item.id)
        }
    }

    func selectAllProjectArtifacts() {
        for item in projectArtifacts {
            selectedDevArtifactIDs.insert(item.id)
        }
    }

    func clearDevArtifactSelection() {
        selectedDevArtifactIDs.removeAll()
    }

    func excludeDevArtifact(_ item: DevArtifactItem) {
        excludedPaths = store.addExcludedPath(item.url.path)
        selectedDevArtifactIDs.remove(item.id)
        projectArtifacts.removeAll { $0.id == item.id }
        iosBackups.removeAll { $0.id == item.id }
    }

    func performDevArtifactClean() {
        let itemsToClean = selectedDevArtifacts
        guard !itemsToClean.isEmpty, !isCleaning, !isScanningDevArtifacts else { return }

        showingDevArtifactsConfirmation = false
        isCleaning = true
        cleanProgressCount = 0
        cleanTotalCount = itemsToClean.count
        cleanCurrentItemName = itemsToClean.first?.projectName ?? ""

        let service = self.devArtifactsService
        let allowedRoots = allowedDevArtifactProjectRoots
        let modeToUse = deletionMode
        let currentRoots = roots
        let currentExclusions = Set(excludedPaths)

        Task {
            let result = await service.removeArtifacts(
                itemsToClean,
                allowedProjectRoots: allowedRoots,
                mode: modeToUse,
                roots: currentRoots,
                excludedPaths: currentExclusions,
                onProgress: { current, total, name in
                    Task { @MainActor in
                        self.cleanProgressCount = current
                        self.cleanTotalCount = total
                        self.cleanCurrentItemName = name
                    }
                }
            )

            await MainActor.run {
                let failedPaths = Set(result.failures.map(\.path))
                let succeededIDs = Set(
                    itemsToClean
                        .filter { !failedPaths.contains($0.displayPath) }
                        .map(\.id)
                )
                self.projectArtifacts.removeAll { succeededIDs.contains($0.id) }
                self.iosBackups.removeAll { succeededIDs.contains($0.id) }
                self.selectedDevArtifactIDs.subtract(succeededIDs)

                if result.cleanedCount > 0 {
                    let entry = CleanHistoryEntry(
                        timestamp: result.timestamp,
                        cleanedCount: result.cleanedCount,
                        freedBytes: result.freedBytes,
                        trashedBytes: result.trashedBytes,
                        mode: result.mode,
                        categories: [.developerCaches]
                    )
                    self.history = self.store.appendHistory(entry)
                    self.refreshTotalFreedSummary()
                }

                self.lastCleanResult = result
                self.isCleaning = false
                self.showingCleanResultSheet = true
                self.refreshDiskSpace()
                self.refreshMonitorNow()
            }
        }
    }

    func refreshDockerStatus() {
        guard !isCheckingDocker else { return }
        isCheckingDocker = true
        let service = self.devArtifactsService
        Task {
            let status = await service.checkDockerDiskUsage()
            await MainActor.run {
                self.dockerStatus = status
                self.isCheckingDocker = false
            }
        }
    }

    func pruneDocker(_ kind: DockerPruneKind) {
        guard !isPruningDocker else { return }
        isPruningDocker = true
        dockerActionMessage = nil
        let service = self.devArtifactsService
        Task {
            let outcome = await service.pruneDocker(kind)
            let updatedStatus = await service.checkDockerDiskUsage()
            await MainActor.run {
                self.isPruningDocker = false
                self.dockerStatus = updatedStatus
                switch outcome {
                case .success(let message):
                    self.dockerActionMessage = message
                case .failure(let error):
                    self.dockerActionMessage = error.localizedDescription
                }
                self.refreshDiskSpace()
            }
        }
    }

    // MARK: - In-App Update Checker

    func checkForUpdates() {
        guard !isCheckingUpdates else { return }
        isCheckingUpdates = true
        updateCheckError = nil
        copiedUpdateCommand = false

        Task {
            let outcome = await UpdateCheckerService.checkLatestRelease()
            await MainActor.run {
                self.isCheckingUpdates = false
                switch outcome {
                case .success(let result):
                    self.updateCheckResult = result
                    self.updateCheckError = nil
                case .failure(let error):
                    self.updateCheckError = error.localizedDescription
                }
            }
        }
    }

    func openUpdateReleasePage() {
        guard let url = updateCheckResult?.releaseURL else { return }
        NSWorkspace.shared.open(url)
    }

    func downloadLatestDMG() {
        guard let url = updateCheckResult?.dmgDownloadURL ?? updateCheckResult?.releaseURL else { return }
        NSWorkspace.shared.open(url)
    }

    func copyNpxUpdateCommand() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString("npx nataclean", forType: .string)
        copiedUpdateCommand = true
    }
}

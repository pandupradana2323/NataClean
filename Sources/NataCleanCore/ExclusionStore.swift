import Foundation

public struct FreedBytesSummary: Sendable, Equatable {
    public let totalFreedBytes: Int64
    public let isLegacyEstimate: Bool

    public init(totalFreedBytes: Int64, isLegacyEstimate: Bool) {
        self.totalFreedBytes = totalFreedBytes
        self.isLegacyEstimate = isLegacyEstimate
    }
}

public final class ExclusionStore: @unchecked Sendable {
    private enum Keys {
        static let excludedPaths = "nataclean.excludedPaths"
        static let history = "nataclean.history"
        static let totalFreedBytesEver = "nataclean.totalFreedBytesEver"
        static let freedBytesAccountingVersion = "nataclean.freedBytesAccountingVersion"
        static let hasLegacyFreedEstimate = "nataclean.hasLegacyFreedEstimate"
        static let preferredDeletionMode = "nataclean.preferredDeletionMode"
        static let installerAgeFilter = "nataclean.installerAgeFilter"
        static let largeFileSizeFilter = "nataclean.largeFileSizeFilter"
        static let quitOnWindowClose = "nataclean.quitOnWindowClose"
        static let healthRemindersEnabled = "nataclean.healthRemindersEnabled"
        static let lastScanTimestamp = "nataclean.lastScanTimestamp"
        static let duplicateMinSizeFilter = "nataclean.duplicateMinSizeFilter"
        static let lastBoostTimestamp = "nataclean.lastBoostTimestamp"
        static let lastBoostFreedMemoryBytes = "nataclean.lastBoostFreedMemoryBytes"
        static let trashWatcherEnabled = "nataclean.trashWatcherEnabled"
        static let appLanguage = "nataclean.appLanguage"
        static let appAppearance = "nataclean.appAppearance"
    }

    private let defaults: UserDefaults
    private let lock = NSLock()
    private let maxHistoryEntries = 100

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func loadExcludedPaths() -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return defaults.stringArray(forKey: Keys.excludedPaths) ?? []
    }

    public func saveExcludedPaths(_ paths: [String]) {
        lock.lock()
        defer { lock.unlock() }
        let normalized = Array(Set(paths.map { PathSafetyGuard.normalizeExclusionPath($0) })).sorted()
        defaults.set(normalized, forKey: Keys.excludedPaths)
    }

    public func addExcludedPath(_ path: String) -> [String] {
        var current = loadExcludedPaths()
        let normalized = PathSafetyGuard.normalizeExclusionPath(path)
        if !current.contains(normalized) {
            current.append(normalized)
        }
        saveExcludedPaths(current)
        return loadExcludedPaths()
    }

    public func removeExcludedPath(_ path: String) -> [String] {
        let normalized = PathSafetyGuard.normalizeExclusionPath(path)
        let updated = loadExcludedPaths().filter { $0 != normalized && $0 != path }
        saveExcludedPaths(updated)
        return updated
    }

    public func loadHistory() -> [CleanHistoryEntry] {
        lock.lock()
        defer { lock.unlock() }
        guard let data = defaults.data(forKey: Keys.history) else { return [] }
        return (try? JSONDecoder().decode([CleanHistoryEntry].self, from: data)) ?? []
    }

    public func appendHistory(_ entry: CleanHistoryEntry) -> [CleanHistoryEntry] {
        lock.lock()
        defer { lock.unlock() }
        _ = evaluateLegacyEstimateIfNeededLocked()
        var current: [CleanHistoryEntry] = []
        if let data = defaults.data(forKey: Keys.history),
           let decoded = try? JSONDecoder().decode([CleanHistoryEntry].self, from: data) {
            current = decoded
        }
        current.insert(entry, at: 0)
        if current.count > maxHistoryEntries {
            current = Array(current.prefix(maxHistoryEntries))
        }
        if let encoded = try? JSONEncoder().encode(current) {
            defaults.set(encoded, forKey: Keys.history)
        }
        let previousTotal = (defaults.object(forKey: Keys.totalFreedBytesEver) as? NSNumber)?.int64Value ?? 0
        defaults.set(previousTotal + max(0, entry.freedBytes), forKey: Keys.totalFreedBytesEver)
        return current
    }

    public func clearHistory() {
        lock.lock()
        defer { lock.unlock() }
        _ = evaluateLegacyEstimateIfNeededLocked()
        defaults.removeObject(forKey: Keys.history)
    }

    public func loadTotalFreedBytesEver() -> Int64 {
        loadTotalFreedSummary().totalFreedBytes
    }

    public func loadTotalFreedSummary() -> FreedBytesSummary {
        lock.lock()
        defer { lock.unlock() }
        let total = (defaults.object(forKey: Keys.totalFreedBytesEver) as? NSNumber)?.int64Value ?? 0
        let isLegacy = evaluateLegacyEstimateIfNeededLocked()
        return FreedBytesSummary(totalFreedBytes: total, isLegacyEstimate: isLegacy)
    }

    private func evaluateLegacyEstimateIfNeededLocked() -> Bool {
        let version = defaults.integer(forKey: Keys.freedBytesAccountingVersion)
        if version >= 2 {
            return defaults.bool(forKey: Keys.hasLegacyFreedEstimate)
        }

        let total = (defaults.object(forKey: Keys.totalFreedBytesEver) as? NSNumber)?.int64Value ?? 0
        var entries: [CleanHistoryEntry] = []
        if let data = defaults.data(forKey: Keys.history),
           let decoded = try? JSONDecoder().decode([CleanHistoryEntry].self, from: data) {
            entries = decoded
        }

        let isLegacy: Bool
        if total <= 0 {
            isLegacy = false
        } else if entries.contains(where: { $0.mode == .moveToTrash && $0.freedBytes > 0 && $0.trashedBytes == 0 }) {
            isLegacy = true
        } else if entries.count >= maxHistoryEntries {
            isLegacy = true
        } else {
            let historyFreedSum = entries.reduce(Int64(0)) { $0 + max(0, $1.freedBytes) }
            isLegacy = historyFreedSum != total
        }

        defaults.set(2, forKey: Keys.freedBytesAccountingVersion)
        defaults.set(isLegacy, forKey: Keys.hasLegacyFreedEstimate)
        return isLegacy
    }

    public func loadPreferredDeletionMode() -> DeletionMode {
        lock.lock()
        defer { lock.unlock() }
        guard let raw = defaults.string(forKey: Keys.preferredDeletionMode),
              let mode = DeletionMode(rawValue: raw) else {
            return .moveToTrash
        }
        return mode
    }

    public func savePreferredDeletionMode(_ mode: DeletionMode) {
        lock.lock()
        defer { lock.unlock() }
        defaults.set(mode.rawValue, forKey: Keys.preferredDeletionMode)
    }

    public func loadInstallerAgeFilter() -> InstallerAgeFilter {
        lock.lock()
        defer { lock.unlock() }
        guard defaults.object(forKey: Keys.installerAgeFilter) != nil else {
            return .olderThan7Days
        }
        let raw = defaults.integer(forKey: Keys.installerAgeFilter)
        return InstallerAgeFilter(rawValue: raw) ?? .olderThan7Days
    }

    public func saveInstallerAgeFilter(_ filter: InstallerAgeFilter) {
        lock.lock()
        defer { lock.unlock() }
        defaults.set(filter.rawValue, forKey: Keys.installerAgeFilter)
    }

    public func loadLargeFileSizeFilter() -> LargeFileSizeFilter {
        lock.lock()
        defer { lock.unlock() }
        guard defaults.object(forKey: Keys.largeFileSizeFilter) != nil else {
            return .over100MB
        }
        let raw = (defaults.object(forKey: Keys.largeFileSizeFilter) as? NSNumber)?.int64Value ?? 0
        return LargeFileSizeFilter(rawValue: raw) ?? .over100MB
    }

    public func saveLargeFileSizeFilter(_ filter: LargeFileSizeFilter) {
        lock.lock()
        defer { lock.unlock() }
        defaults.set(NSNumber(value: filter.rawValue), forKey: Keys.largeFileSizeFilter)
    }

    public func loadQuitOnWindowClose() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return defaults.bool(forKey: Keys.quitOnWindowClose)
    }

    public func saveQuitOnWindowClose(_ enabled: Bool) {
        lock.lock()
        defer { lock.unlock() }
        defaults.set(enabled, forKey: Keys.quitOnWindowClose)
    }

    public func loadHealthRemindersEnabled() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard defaults.object(forKey: Keys.healthRemindersEnabled) != nil else {
            return true
        }
        return defaults.bool(forKey: Keys.healthRemindersEnabled)
    }

    public func saveHealthRemindersEnabled(_ enabled: Bool) {
        lock.lock()
        defer { lock.unlock() }
        defaults.set(enabled, forKey: Keys.healthRemindersEnabled)
    }

    public func loadLastScanDate() -> Date? {
        lock.lock()
        defer { lock.unlock() }
        guard let timestamp = defaults.object(forKey: Keys.lastScanTimestamp) as? Double else {
            return nil
        }
        return Date(timeIntervalSince1970: timestamp)
    }

    public func saveLastScanDate(_ date: Date?) {
        lock.lock()
        defer { lock.unlock() }
        if let date {
            defaults.set(date.timeIntervalSince1970, forKey: Keys.lastScanTimestamp)
        } else {
            defaults.removeObject(forKey: Keys.lastScanTimestamp)
        }
    }

    public func loadDuplicateMinSizeFilter() -> DuplicateMinSizeFilter {
        lock.lock()
        defer { lock.unlock() }
        guard defaults.object(forKey: Keys.duplicateMinSizeFilter) != nil else {
            return .over1MB
        }
        let raw = (defaults.object(forKey: Keys.duplicateMinSizeFilter) as? NSNumber)?.int64Value ?? 0
        return DuplicateMinSizeFilter(rawValue: raw) ?? .over1MB
    }

    public func saveDuplicateMinSizeFilter(_ filter: DuplicateMinSizeFilter) {
        lock.lock()
        defer { lock.unlock() }
        defaults.set(NSNumber(value: filter.rawValue), forKey: Keys.duplicateMinSizeFilter)
    }

    public func loadLastBoostDate() -> Date? {
        lock.lock()
        defer { lock.unlock() }
        guard let timestamp = defaults.object(forKey: Keys.lastBoostTimestamp) as? Double else {
            return nil
        }
        return Date(timeIntervalSince1970: timestamp)
    }

    public func saveLastBoostDate(_ date: Date?) {
        lock.lock()
        defer { lock.unlock() }
        if let date {
            defaults.set(date.timeIntervalSince1970, forKey: Keys.lastBoostTimestamp)
        } else {
            defaults.removeObject(forKey: Keys.lastBoostTimestamp)
        }
    }

    public func loadLastBoostFreedMemoryBytes() -> Int64 {
        lock.lock()
        defer { lock.unlock() }
        if let num = defaults.object(forKey: Keys.lastBoostFreedMemoryBytes) as? NSNumber {
            return num.int64Value
        }
        return 0
    }

    public func saveLastBoostFreedMemoryBytes(_ bytes: Int64) {
        lock.lock()
        defer { lock.unlock() }
        defaults.set(NSNumber(value: max(0, bytes)), forKey: Keys.lastBoostFreedMemoryBytes)
    }

    public func loadTrashWatcherEnabled() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard defaults.object(forKey: Keys.trashWatcherEnabled) != nil else {
            return true
        }
        return defaults.bool(forKey: Keys.trashWatcherEnabled)
    }

    public func saveTrashWatcherEnabled(_ enabled: Bool) {
        lock.lock()
        defer { lock.unlock() }
        defaults.set(enabled, forKey: Keys.trashWatcherEnabled)
    }

    public func loadAppLanguage() -> AppLanguage {
        lock.lock()
        defer { lock.unlock() }
        guard let raw = defaults.string(forKey: Keys.appLanguage),
              let language = AppLanguage(rawValue: raw) else {
            return .indonesian
        }
        return language
    }

    public func saveAppLanguage(_ language: AppLanguage) {
        lock.lock()
        defer { lock.unlock() }
        defaults.set(language.rawValue, forKey: Keys.appLanguage)
    }

    public func loadAppAppearance() -> AppAppearance {
        lock.lock()
        defer { lock.unlock() }
        guard let raw = defaults.string(forKey: Keys.appAppearance),
              let appearance = AppAppearance(rawValue: raw) else {
            return .light
        }
        return appearance
    }

    public func saveAppAppearance(_ appearance: AppAppearance) {
        lock.lock()
        defer { lock.unlock() }
        defaults.set(appearance.rawValue, forKey: Keys.appAppearance)
    }
}

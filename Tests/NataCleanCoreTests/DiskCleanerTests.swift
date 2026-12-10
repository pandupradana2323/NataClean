import Foundation
import Testing
@testable import NataCleanCore

@Suite("DiskCleaner & Store Tests")
struct DiskCleanerTests {
    private func makeSandbox() throws -> (tempHome: URL, roots: ScanRoots, suiteName: String, defaults: UserDefaults) {
        let tempHome = FileManager.default.temporaryDirectory
            .appendingPathComponent("NataCleanCleanerTests-\(UUID().uuidString)", isDirectory: true)
        let roots = ScanRoots(homeDirectory: tempHome)
        let fm = FileManager.default
        for dir in [roots.appCaches, roots.userLogs, roots.crashReporter, roots.trash, roots.downloads] {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        let suiteName = "com.nataclean.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        return (tempHome, roots, suiteName, defaults)
    }

    @Test("Permanent clean deletes valid items and blocks unsafe items")
    func permanentCleanDeletesValidItemsAndBlocksUnsafeItems() async throws {
        let (tempHome, roots, suiteName, defaults) = try makeSandbox()
        defer {
            try? FileManager.default.removeItem(at: tempHome)
            defaults.removePersistentDomain(forName: suiteName)
        }

        let fm = FileManager.default

        let validCache = roots.appCaches.appendingPathComponent("com.demo.removable", isDirectory: true)
        try fm.createDirectory(at: validCache, withIntermediateDirectories: true)
        try Data(repeating: 0x01, count: 4096).write(to: validCache.appendingPathComponent("data.bin"))

        let excludedCache = roots.appCaches.appendingPathComponent("com.demo.excluded", isDirectory: true)
        try fm.createDirectory(at: excludedCache, withIntermediateDirectories: true)

        let unsafeOutsideFile = tempHome.appendingPathComponent("important.txt")
        try Data("keep".utf8).write(to: unsafeOutsideFile)

        let items = [
            ScannedItem(
                url: validCache,
                name: validCache.lastPathComponent,
                displayPath: roots.displayPath(for: validCache),
                category: .appCaches,
                sizeBytes: 4096,
                modifiedDate: Date(),
                isDirectory: true,
                requiresPermanentDelete: false
            ),
            ScannedItem(
                url: excludedCache,
                name: excludedCache.lastPathComponent,
                displayPath: roots.displayPath(for: excludedCache),
                category: .appCaches,
                sizeBytes: 1024,
                modifiedDate: Date(),
                isDirectory: true,
                requiresPermanentDelete: false
            ),
            ScannedItem(
                url: unsafeOutsideFile,
                name: unsafeOutsideFile.lastPathComponent,
                displayPath: roots.displayPath(for: unsafeOutsideFile),
                category: .appCaches,
                sizeBytes: 4,
                modifiedDate: Date(),
                isDirectory: false,
                requiresPermanentDelete: false
            )
        ]

        let cleaner = DiskCleaner()
        let result = await cleaner.clean(
            items: items,
            mode: .permanent,
            roots: roots,
            excludedPaths: [excludedCache.path]
        )

        #expect(result.cleanedCount == 1)
        #expect(result.freedBytes == 4096)
        #expect(result.failures.count == 2)
        #expect(!fm.fileExists(atPath: validCache.path))
        #expect(fm.fileExists(atPath: excludedCache.path))
        #expect(fm.fileExists(atPath: unsafeOutsideFile.path))
    }

    @Test("ExclusionStore persists preferences, exclusions, and history")
    func exclusionStorePersistence() throws {
        let (tempHome, _, suiteName, defaults) = try makeSandbox()
        defer {
            try? FileManager.default.removeItem(at: tempHome)
            defaults.removePersistentDomain(forName: suiteName)
        }

        let store = ExclusionStore(defaults: defaults)

        #expect(store.loadPreferredDeletionMode() == .moveToTrash)
        #expect(store.loadInstallerAgeFilter() == .olderThan7Days)

        store.savePreferredDeletionMode(.permanent)
        store.saveInstallerAgeFilter(.olderThan30Days)
        let added = store.addExcludedPath("/tmp/example-cache")
        #expect(added.contains(PathSafetyGuard.normalizeExclusionPath("/tmp/example-cache")))

        let entry = CleanHistoryEntry(
            cleanedCount: 3,
            freedBytes: 10_240,
            mode: .moveToTrash,
            categories: [.appCaches, .userLogs]
        )
        let history = store.appendHistory(entry)
        #expect(history.count == 1)
        #expect(store.loadTotalFreedBytesEver() == 10_240)

        let reloadedStore = ExclusionStore(defaults: defaults)
        #expect(reloadedStore.loadPreferredDeletionMode() == .permanent)
        #expect(reloadedStore.loadInstallerAgeFilter() == .olderThan30Days)
        #expect(reloadedStore.loadHistory().count == 1)

        _ = reloadedStore.removeExcludedPath("/tmp/example-cache")
        #expect(reloadedStore.loadExcludedPaths().isEmpty)
    }

    @Test("ExclusionStore defaults appAppearance to light and persists changes")
    func appAppearancePersistence() throws {
        let (tempHome, _, suiteName, defaults) = try makeSandbox()
        defer {
            try? FileManager.default.removeItem(at: tempHome)
            defaults.removePersistentDomain(forName: suiteName)
        }

        let store = ExclusionStore(defaults: defaults)
        #expect(store.loadAppAppearance() == .light)

        store.saveAppAppearance(.dark)
        #expect(ExclusionStore(defaults: defaults).loadAppAppearance() == .dark)

        store.saveAppAppearance(.light)
        #expect(ExclusionStore(defaults: defaults).loadAppAppearance() == .light)
    }
}

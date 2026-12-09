import Foundation
import Testing
@testable import NataCleanCore

@Suite("Poin 1 Storage Tools & Smart Watcher Tests")
struct Poin1EnhancementsTests {
    private func makeSandbox() throws -> (tempHome: URL, roots: ScanRoots, suiteName: String, defaults: UserDefaults) {
        let tempHome = FileManager.default.temporaryDirectory
            .appendingPathComponent("NataCleanPoin1Tests-\(UUID().uuidString)", isDirectory: true)
        let roots = ScanRoots(homeDirectory: tempHome)
        let fm = FileManager.default
        for dir in [
            roots.trash,
            roots.downloads,
            roots.documents,
            roots.desktop,
            roots.movies,
            roots.applicationSupport,
            roots.appCaches,
            roots.preferences,
            roots.savedAppState,
            roots.userLogs,
            roots.httpStorages,
            roots.library.appendingPathComponent("Containers", isDirectory: true),
            roots.library.appendingPathComponent("WebKit", isDirectory: true),
            roots.library.appendingPathComponent("LaunchAgents", isDirectory: true)
        ] {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        let suiteName = "com.nataclean.poin1.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        return (tempHome, roots, suiteName, defaults)
    }

    private func makeMockTrashedApp(
        in trashDir: URL,
        folderName: String,
        bundleID: String,
        displayName: String
    ) throws -> URL {
        let fm = FileManager.default
        let appURL = trashDir.appendingPathComponent("\(folderName).app", isDirectory: true)
        let contentsDir = appURL.appendingPathComponent("Contents", isDirectory: true)
        try fm.createDirectory(at: contentsDir, withIntermediateDirectories: true)
        let plist: [String: Any] = [
            "CFBundleIdentifier": bundleID,
            "CFBundleDisplayName": displayName,
            "CFBundleShortVersionString": "1.0.0"
        ]
        let plistData = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try plistData.write(to: contentsDir.appendingPathComponent("Info.plist"))
        return appURL
    }

    @Test("SpaceLensTreemapLayout computes valid non-empty tiles covering canvas area")
    func treemapLayoutBoundsAndArea() {
        let entries = [
            SpaceLensEntry(url: URL(fileURLWithPath: "/tmp/A"), name: "A", displayPath: "~/A", sizeBytes: 500_000, isDirectory: true, canDeleteSafely: true),
            SpaceLensEntry(url: URL(fileURLWithPath: "/tmp/B"), name: "B", displayPath: "~/B", sizeBytes: 300_000, isDirectory: true, canDeleteSafely: true),
            SpaceLensEntry(url: URL(fileURLWithPath: "/tmp/C"), name: "C", displayPath: "~/C", sizeBytes: 150_000, isDirectory: false, canDeleteSafely: true),
            SpaceLensEntry(url: URL(fileURLWithPath: "/tmp/D"), name: "D", displayPath: "~/D", sizeBytes: 50_000, isDirectory: false, canDeleteSafely: true)
        ]

        let width = 800.0
        let height = 210.0
        let tiles = SpaceLensTreemapLayout.computeTiles(entries: entries, width: width, height: height)

        #expect(tiles.count == 4)
        var totalArea = 0.0
        for tile in tiles {
            #expect(tile.width > 0)
            #expect(tile.height > 0)
            #expect(tile.x >= -0.001)
            #expect(tile.y >= -0.001)
            #expect(tile.x + tile.width <= width + 0.001)
            #expect(tile.y + tile.height <= height + 0.001)
            totalArea += tile.width * tile.height
        }
        #expect(abs(totalArea - (width * height)) < 1.0)
    }

    @Test("DuplicateFinder supports custom directories and >100KB threshold safely")
    func duplicateFinderCustomDirectoryAndThreshold() async throws {
        let (tempHome, roots, suiteName, defaults) = try makeSandbox()
        defer {
            try? FileManager.default.removeItem(at: tempHome)
            defaults.removePersistentDomain(forName: suiteName)
        }

        let fm = FileManager.default
        let customDir = tempHome.appendingPathComponent("Projects/Assets", isDirectory: true)
        try fm.createDirectory(at: customDir, withIntermediateDirectories: true)

        let payloadA = Data(repeating: 0x41, count: 150_000)
        var payloadDiff = Data(repeating: 0x41, count: 150_000)
        payloadDiff[75_000] = 0x42

        let dup1 = customDir.appendingPathComponent("photo_orig.bin")
        let dup2 = customDir.appendingPathComponent("photo_copy.bin")
        let uniqueSameSize = customDir.appendingPathComponent("other_150k.bin")
        try payloadA.write(to: dup1)
        try payloadA.write(to: dup2)
        try payloadDiff.write(to: uniqueSameSize)

        try fm.setAttributes([.modificationDate: Date().addingTimeInterval(-3600)], ofItemAtPath: dup1.path)
        try fm.setAttributes([.modificationDate: Date()], ofItemAtPath: dup2.path)

        let service = DuplicateFinderService()
        let groups = await service.scanDuplicates(
            roots: roots,
            excludedPaths: [],
            minSizeBytes: DuplicateMinSizeFilter.over100KB.rawValue,
            customDirectories: [customDir]
        )

        #expect(groups.count == 1)
        let group = try #require(groups.first)
        #expect(group.files.count == 2)

        let selectedNewestDeletion = DuplicateFinderService.smartSelectedDuplicateIDs(groups: groups, keepNewest: false)
        let cleanResult = await service.removeDuplicates(
            selectedIDs: selectedNewestDeletion,
            groups: groups,
            mode: .permanent,
            roots: roots,
            excludedPaths: [],
            customDirectories: [customDir]
        )

        #expect(cleanResult.cleanedCount == 1)
        #expect(cleanResult.failures.isEmpty)
        #expect(fm.fileExists(atPath: dup1.path))
        #expect(!fm.fileExists(atPath: dup2.path))
        #expect(fm.fileExists(atPath: uniqueSameSize.path))
    }

    @Test("TrashAppDetector seeds existing trash and detects newly trashed apps with leftovers once")
    func smartTrashWatcherDetectsNewTrashedApp() async throws {
        let (tempHome, roots, suiteName, defaults) = try makeSandbox()
        defer {
            try? FileManager.default.removeItem(at: tempHome)
            defaults.removePersistentDomain(forName: suiteName)
        }
        let fm = FileManager.default

        // Pre-existing app in Trash before watcher starts
        _ = try makeMockTrashedApp(in: roots.trash, folderName: "OldApp", bundleID: "com.demo.old", displayName: "OldApp")
        let oldCache = roots.appCaches.appendingPathComponent("com.demo.old", isDirectory: true)
        try fm.createDirectory(at: oldCache, withIntermediateDirectories: true)
        try Data("old".utf8).write(to: oldCache.appendingPathComponent("c.bin"))

        let detector = TrashAppDetector()
        await detector.seedExistingTrash(roots: roots)

        let initialDetections = await detector.checkForNewlyTrashedApps(roots: roots)
        #expect(initialDetections.isEmpty)

        // Now user trashes FreshApp.app while leftovers remain in ~/Library
        _ = try makeMockTrashedApp(in: roots.trash, folderName: "FreshApp", bundleID: "com.demo.fresh", displayName: "FreshApp")
        let freshCache = roots.appCaches.appendingPathComponent("com.demo.fresh", isDirectory: true)
        let freshPref = roots.preferences.appendingPathComponent("com.demo.fresh.plist")
        try fm.createDirectory(at: freshCache, withIntermediateDirectories: true)
        try Data(repeating: 0x11, count: 4096).write(to: freshCache.appendingPathComponent("cache.db"))
        try Data("plist".utf8).write(to: freshPref)

        let detections = await detector.checkForNewlyTrashedApps(roots: roots)
        #expect(detections.count == 1)
        let detected = try #require(detections.first)
        #expect(detected.appName == "FreshApp")
        #expect(detected.bundleIdentifier == "com.demo.fresh")
        #expect(detected.leftoverFiles.count == 2)
        #expect(detected.totalLeftoverBytes > 0)

        // Second poll does not duplicate notification for the same trashed app
        let repeatDetections = await detector.checkForNewlyTrashedApps(roots: roots)
        #expect(repeatDetections.isEmpty)

        // Verify ExclusionStore persistence for trashWatcherEnabled
        let store = ExclusionStore(defaults: defaults)
        #expect(store.loadTrashWatcherEnabled() == true)
        store.saveTrashWatcherEnabled(false)
        #expect(store.loadTrashWatcherEnabled() == false)
    }
}

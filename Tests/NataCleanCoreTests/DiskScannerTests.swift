import Foundation
import Testing
@testable import NataCleanCore

@Suite("DiskScanner Tests")
struct DiskScannerTests {
    private func makeSandbox() throws -> (tempHome: URL, roots: ScanRoots) {
        let tempHome = FileManager.default.temporaryDirectory
            .appendingPathComponent("NataCleanScannerTests-\(UUID().uuidString)", isDirectory: true)
        let roots = ScanRoots(homeDirectory: tempHome)
        let fm = FileManager.default
        for dir in [roots.appCaches, roots.userLogs, roots.crashReporter, roots.trash, roots.downloads] {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return (tempHome, roots)
    }

    @Test("Scan respects protected caches, exclusions, symlinks, and installer filters")
    func scanRespectsFilters() async throws {
        let (tempHome, roots) = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: tempHome) }

        let fm = FileManager.default

        // 1. Caches: one normal, one protected, one excluded, one symlink
        let normalCache = roots.appCaches.appendingPathComponent("com.demo.player", isDirectory: true)
        try fm.createDirectory(at: normalCache, withIntermediateDirectories: true)
        try Data(repeating: 0xAA, count: 4096).write(to: normalCache.appendingPathComponent("cache.bin"))

        let excludedCache = roots.appCaches.appendingPathComponent("com.demo.excluded", isDirectory: true)
        try fm.createDirectory(at: excludedCache, withIntermediateDirectories: true)
        try Data(repeating: 0xBB, count: 2048).write(to: excludedCache.appendingPathComponent("keep.bin"))

        let protectedCache = roots.appCaches.appendingPathComponent("com.apple.bird", isDirectory: true)
        try fm.createDirectory(at: protectedCache, withIntermediateDirectories: true)
        try Data(repeating: 0xCC, count: 2048).write(to: protectedCache.appendingPathComponent("db.bin"))

        let cacheSymlink = roots.appCaches.appendingPathComponent("link-cache")
        try fm.createSymbolicLink(at: cacheSymlink, withDestinationURL: roots.downloads)

        // 2. Logs: one in Logs, one in CrashReporter
        let logFile = roots.userLogs.appendingPathComponent("demo.log")
        try Data(repeating: 0x11, count: 1024).write(to: logFile)
        let crashFile = roots.crashReporter.appendingPathComponent("demo.ips")
        try Data(repeating: 0x22, count: 512).write(to: crashFile)

        // 3. Trash: one item
        let trashItem = roots.trash.appendingPathComponent("old-note.txt")
        try Data("bye".utf8).write(to: trashItem)

        // 4. Downloads: old .dmg, recent .pkg, old .pdf (ignored)
        let oldDmg = roots.downloads.appendingPathComponent("OldApp.dmg")
        try Data(repeating: 0x33, count: 8192).write(to: oldDmg)
        let fifteenDaysAgo = Date().addingTimeInterval(-15 * 24 * 3600)
        try fm.setAttributes([.modificationDate: fifteenDaysAgo], ofItemAtPath: oldDmg.path)

        let recentPkg = roots.downloads.appendingPathComponent("RecentTool.pkg")
        try Data(repeating: 0x44, count: 4096).write(to: recentPkg)

        let oldPdf = roots.downloads.appendingPathComponent("Manual.pdf")
        try Data(repeating: 0x55, count: 4096).write(to: oldPdf)
        try fm.setAttributes([.modificationDate: fifteenDaysAgo], ofItemAtPath: oldPdf.path)

        let scanner = DiskScanner()
        let results = await scanner.scanAll(
            roots: roots,
            excludedPaths: [excludedCache.path],
            installerAgeFilter: .olderThan7Days
        )

        let cacheItems = results[.appCaches]?.items ?? []
        #expect(cacheItems.map(\.name) == ["com.demo.player"])
        #expect((cacheItems.first?.sizeBytes ?? 0) > 0)

        let logItems = results[.userLogs]?.items ?? []
        #expect(Set(logItems.map(\.name)) == ["demo.log", "demo.ips"])

        let trashItems = results[.trash]?.items ?? []
        #expect(trashItems.map(\.name) == ["old-note.txt"])
        #expect(trashItems.first?.requiresPermanentDelete == true)

        let installerItems7d = results[.oldInstallers]?.items ?? []
        #expect(installerItems7d.map(\.name) == ["OldApp.dmg"])

        let allInstallersResult = await scanner.scan(
            category: .oldInstallers,
            roots: roots,
            excludedPaths: [],
            installerAgeFilter: .all
        )
        #expect(Set(allInstallersResult.items.map(\.name)) == ["OldApp.dmg", "RecentTool.pkg"])
    }
}

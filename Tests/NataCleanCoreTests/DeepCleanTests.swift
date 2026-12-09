import Foundation
import Testing
@testable import NataCleanCore

@Suite("Deep Clean Tests")
struct DeepCleanTests {
    private func makeSandbox() throws -> (tempHome: URL, roots: ScanRoots) {
        let tempHome = FileManager.default.temporaryDirectory
            .appendingPathComponent("NataCleanDeepTests-\(UUID().uuidString)", isDirectory: true)
        let roots = ScanRoots(homeDirectory: tempHome)
        let fm = FileManager.default
        for dir in [
            roots.appCaches,
            roots.userLogs,
            roots.crashReporter,
            roots.trash,
            roots.downloads,
            roots.applicationSupport,
            roots.savedAppState,
            roots.httpStorages,
            roots.preferences,
            roots.desktop,
            roots.documents,
            roots.movies,
            roots.systemCaches,
            roots.systemLogs,
            roots.applicationsDirs[0]
        ] {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return (tempHome, roots)
    }

    private func errorOf(_ result: Result<Void, SafetyError>) -> SafetyError? {
        if case .failure(let error) = result { return error }
        return nil
    }

    private func isSuccess(_ result: Result<Void, SafetyError>) -> Bool {
        if case .success = result { return true }
        return false
    }

    @Test("PathSafetyGuard protects sensitive browser data and allows cache dirs")
    func browserSafetyGuard() throws {
        let (tempHome, roots) = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: tempHome) }

        let chromeDefault = roots.applicationSupport.appendingPathComponent("Google/Chrome/Default", isDirectory: true)
        let cacheDir = chromeDefault.appendingPathComponent("Cache", isDirectory: true)
        let cookiesFile = chromeDefault.appendingPathComponent("Cookies")
        let loginData = chromeDefault.appendingPathComponent("Login Data")
        let bookmarks = chromeDefault.appendingPathComponent("Bookmarks")

        try FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
        try Data("c".utf8).write(to: cookiesFile)
        try Data("l".utf8).write(to: loginData)
        try Data("b".utf8).write(to: bookmarks)

        #expect(isSuccess(PathSafetyGuard.validateDeletion(itemURL: cacheDir, category: .browserCaches, roots: roots, excludedPaths: [])))
        #expect(errorOf(PathSafetyGuard.validateDeletion(itemURL: cookiesFile, category: .browserCaches, roots: roots, excludedPaths: [])) == .sensitiveBrowserDataProtected)
        #expect(errorOf(PathSafetyGuard.validateDeletion(itemURL: loginData, category: .browserCaches, roots: roots, excludedPaths: [])) == .sensitiveBrowserDataProtected)
        #expect(errorOf(PathSafetyGuard.validateDeletion(itemURL: bookmarks, category: .browserCaches, roots: roots, excludedPaths: [])) == .sensitiveBrowserDataProtected)
    }

    @Test("PathSafetyGuard validates chat, developer, leftover, large file, and system categories")
    func deepCleanCategorySafetyGuards() throws {
        let (tempHome, roots) = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: tempHome) }

        let fm = FileManager.default

        // Chat & Media
        let discordCache = roots.applicationSupport.appendingPathComponent("discord/Cache", isDirectory: true)
        let discordStorage = roots.applicationSupport.appendingPathComponent("discord/Local Storage", isDirectory: true)
        try fm.createDirectory(at: discordCache, withIntermediateDirectories: true)
        try fm.createDirectory(at: discordStorage, withIntermediateDirectories: true)
        #expect(isSuccess(PathSafetyGuard.validateDeletion(itemURL: discordCache, category: .chatAndMediaCaches, roots: roots, excludedPaths: [])))
        #expect(errorOf(PathSafetyGuard.validateDeletion(itemURL: discordStorage, category: .chatAndMediaCaches, roots: roots, excludedPaths: [])) == .outsideAllowedRoot)

        // Developer (DerivedData child OK, DerivedData root & Archives rejected)
        let derivedRoot = roots.library.appendingPathComponent("Developer/Xcode/DerivedData", isDirectory: true)
        let derivedApp = derivedRoot.appendingPathComponent("MyApp-abc", isDirectory: true)
        let archivesApp = roots.library.appendingPathComponent("Developer/Xcode/Archives/MyApp.xcarchive", isDirectory: true)
        let homebrew = roots.appCaches.appendingPathComponent("Homebrew", isDirectory: true)
        try fm.createDirectory(at: derivedApp, withIntermediateDirectories: true)
        try fm.createDirectory(at: archivesApp, withIntermediateDirectories: true)
        try fm.createDirectory(at: homebrew, withIntermediateDirectories: true)

        #expect(isSuccess(PathSafetyGuard.validateDeletion(itemURL: derivedApp, category: .developerCaches, roots: roots, excludedPaths: [])))
        #expect(isSuccess(PathSafetyGuard.validateDeletion(itemURL: homebrew, category: .developerCaches, roots: roots, excludedPaths: [])))
        #expect(errorOf(PathSafetyGuard.validateDeletion(itemURL: derivedRoot, category: .developerCaches, roots: roots, excludedPaths: [])) == .rootDirectoryProtected)
        #expect(errorOf(PathSafetyGuard.validateDeletion(itemURL: archivesApp, category: .developerCaches, roots: roots, excludedPaths: [])) == .outsideAllowedRoot)

        // App Leftovers
        let thirdPartyLeftover = roots.applicationSupport.appendingPathComponent("DeletedOldApp", isDirectory: true)
        let appleLeftover = roots.applicationSupport.appendingPathComponent("com.apple.Safari", isDirectory: true)
        try fm.createDirectory(at: thirdPartyLeftover, withIntermediateDirectories: true)
        try fm.createDirectory(at: appleLeftover, withIntermediateDirectories: true)
        #expect(isSuccess(PathSafetyGuard.validateDeletion(itemURL: thirdPartyLeftover, category: .appLeftovers, roots: roots, excludedPaths: [])))
        #expect(errorOf(PathSafetyGuard.validateDeletion(itemURL: appleLeftover, category: .appLeftovers, roots: roots, excludedPaths: [])) == .protectedApplicationOrSystemEntry)

        // Large Files (regular file OK, directory rejected)
        let largeMovie = roots.documents.appendingPathComponent("video.mov")
        let docsSubdir = roots.documents.appendingPathComponent("WorkFolder", isDirectory: true)
        try Data("video".utf8).write(to: largeMovie)
        try fm.createDirectory(at: docsSubdir, withIntermediateDirectories: true)
        #expect(isSuccess(PathSafetyGuard.validateDeletion(itemURL: largeMovie, category: .largeFiles, roots: roots, excludedPaths: [])))
        #expect(errorOf(PathSafetyGuard.validateDeletion(itemURL: docsSubdir, category: .largeFiles, roots: roots, excludedPaths: [])) == .directoryNotAllowedForLargeFile)

        // System Deep Clean
        let sysThirdParty = roots.systemCaches.appendingPathComponent("com.vendor.updater", isDirectory: true)
        let sysApple = roots.systemCaches.appendingPathComponent("com.apple.bird", isDirectory: true)
        try fm.createDirectory(at: sysThirdParty, withIntermediateDirectories: true)
        try fm.createDirectory(at: sysApple, withIntermediateDirectories: true)
        #expect(isSuccess(PathSafetyGuard.validateDeletion(itemURL: sysThirdParty, category: .systemDeepClean, roots: roots, excludedPaths: [])))
        #expect(errorOf(PathSafetyGuard.validateDeletion(itemURL: sysApple, category: .systemDeepClean, roots: roots, excludedPaths: [])) == .protectedApplicationOrSystemEntry)
        #expect(errorOf(PathSafetyGuard.validateDeletion(itemURL: roots.systemCaches, category: .systemDeepClean, roots: roots, excludedPaths: [])) == .rootDirectoryProtected)

        // Snapshot identifier validation
        #expect(PathSafetyGuard.isValidSnapshotDateString("2026-12-09-090108"))
        #expect(!PathSafetyGuard.isValidSnapshotDateString("2026-12-09; rm -rf /"))
        #expect(!PathSafetyGuard.isValidSnapshotDateString("invalid"))
    }

    @Test("Browser and AppCaches scans do not double count dedicated caches")
    func browserScanAndNoDoubleCounting() async throws {
        let (tempHome, roots) = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: tempHome) }
        let fm = FileManager.default

        let chromeCache = roots.applicationSupport.appendingPathComponent("Google/Chrome/Default/Cache", isDirectory: true)
        try fm.createDirectory(at: chromeCache, withIntermediateDirectories: true)
        try Data(repeating: 0xAA, count: 4096).write(to: chromeCache.appendingPathComponent("data_0"))

        let bookmarks = roots.applicationSupport.appendingPathComponent("Google/Chrome/Default/Bookmarks")
        try Data(repeating: 0xBB, count: 4096).write(to: bookmarks)

        let googleLibraryCache = roots.appCaches.appendingPathComponent("Google/Chrome", isDirectory: true)
        try fm.createDirectory(at: googleLibraryCache, withIntermediateDirectories: true)
        try Data(repeating: 0xCC, count: 4096).write(to: googleLibraryCache.appendingPathComponent("blob"))

        let regularAppCache = roots.appCaches.appendingPathComponent("com.example.notes", isDirectory: true)
        try fm.createDirectory(at: regularAppCache, withIntermediateDirectories: true)
        try Data(repeating: 0xDD, count: 4096).write(to: regularAppCache.appendingPathComponent("note.cache"))

        let scanner = DiskScanner()
        let browserResult = await scanner.scan(category: .browserCaches, roots: roots)
        let appCacheResult = await scanner.scan(category: .appCaches, roots: roots)

        #expect(browserResult.items.count == 2)
        #expect(!browserResult.items.contains(where: { $0.url.lastPathComponent == "Bookmarks" }))
        #expect(appCacheResult.items.map(\.name) == ["com.example.notes"])
    }

    @Test("Developer, App Leftovers, Large Files, and System Deep Clean scanners")
    func deepCleanScannersWorkInSandbox() throws {
        let (tempHome, roots) = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: tempHome) }
        let fm = FileManager.default

        // Developer caches
        let derivedProject = roots.library.appendingPathComponent("Developer/Xcode/DerivedData/DemoApp-xyz", isDirectory: true)
        let archives = roots.library.appendingPathComponent("Developer/Xcode/Archives/DemoApp.xcarchive", isDirectory: true)
        let npmCache = roots.homeDirectory.appendingPathComponent(".npm/_cacache", isDirectory: true)
        try fm.createDirectory(at: derivedProject, withIntermediateDirectories: true)
        try fm.createDirectory(at: archives, withIntermediateDirectories: true)
        try fm.createDirectory(at: npmCache, withIntermediateDirectories: true)
        try Data(repeating: 0x11, count: 4096).write(to: derivedProject.appendingPathComponent("build.o"))
        try Data(repeating: 0x22, count: 4096).write(to: archives.appendingPathComponent("app.dSYM"))
        try Data(repeating: 0x33, count: 4096).write(to: npmCache.appendingPathComponent("index"))

        let devResult = DeepCleanScanners.scanDeveloperCaches(roots: roots, excludedPaths: [], fileManager: fm)
        #expect(devResult.items.count == 2)
        #expect(!devResult.items.contains(where: { $0.displayPath.contains("Archives") }))

        // App leftovers: install KeepApp.app, leave DeletedApp in Application Support
        let keepAppContents = roots.applicationsDirs[0].appendingPathComponent("KeepApp.app/Contents", isDirectory: true)
        try fm.createDirectory(at: keepAppContents, withIntermediateDirectories: true)
        let plistDict: [String: Any] = [
            "CFBundleIdentifier": "com.vendor.keepapp",
            "CFBundleName": "KeepApp"
        ]
        let plistData = try PropertyListSerialization.data(fromPropertyList: plistDict, format: .xml, options: 0)
        try plistData.write(to: keepAppContents.appendingPathComponent("Info.plist"))

        let keepSupport = roots.applicationSupport.appendingPathComponent("KeepApp", isDirectory: true)
        let deletedSupport = roots.applicationSupport.appendingPathComponent("DeletedApp", isDirectory: true)
        let appleSupport = roots.applicationSupport.appendingPathComponent("com.apple.Finder", isDirectory: true)
        for dir in [keepSupport, deletedSupport, appleSupport] {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            try Data(repeating: 0x44, count: 4096).write(to: dir.appendingPathComponent("state.db"))
        }

        let leftoversResult = DeepCleanScanners.scanAppLeftovers(roots: roots, excludedPaths: [], fileManager: fm)
        #expect(leftoversResult.items.map(\.name) == ["DeletedApp (Application Support)"])

        // Large files
        let bigFile = roots.documents.appendingPathComponent("dataset.bin")
        let smallFile = roots.documents.appendingPathComponent("readme.txt")
        let appPackage = roots.documents.appendingPathComponent("Mock.app", isDirectory: true)
        try Data(repeating: 0x55, count: 8192).write(to: bigFile)
        try Data(repeating: 0x66, count: 512).write(to: smallFile)
        try fm.createDirectory(at: appPackage, withIntermediateDirectories: true)
        try Data(repeating: 0x77, count: 8192).write(to: appPackage.appendingPathComponent("bigInsideBundle.bin"))

        let largeResult = DeepCleanScanners.scanLargeFiles(roots: roots, excludedPaths: [], minSizeBytes: 6000, fileManager: fm)
        #expect(largeResult.items.map(\.name) == ["dataset.bin"])

        // System Deep Clean & Snapshot parsing
        let sysCache = roots.systemCaches.appendingPathComponent("com.thirdparty.daemon", isDirectory: true)
        let sysApple = roots.systemCaches.appendingPathComponent("com.apple.iconservices", isDirectory: true)
        try fm.createDirectory(at: sysCache, withIntermediateDirectories: true)
        try fm.createDirectory(at: sysApple, withIntermediateDirectories: true)
        try Data(repeating: 0x88, count: 4096).write(to: sysCache.appendingPathComponent("cache.db"))
        try Data(repeating: 0x99, count: 4096).write(to: sysApple.appendingPathComponent("store"))

        let mockTmutilOutput = """
        Snapshots for disk /:
        com.apple.TimeMachine.2026-12-08-140500.local
        com.apple.TimeMachine.2026-12-09-090108
        """
        let sysResult = DeepCleanScanners.scanSystemDeepClean(
            roots: roots,
            excludedPaths: [],
            snapshotProvider: { mockTmutilOutput },
            fileManager: fm
        )
        #expect(sysResult.items.count == 3)
        #expect(sysResult.items.allSatisfy { $0.requiresAdminPrivilege })
        #expect(sysResult.items.contains(where: { $0.kind == .timeMachineSnapshot(dateString: "2026-12-08-140500") }))
        #expect(sysResult.items.contains(where: { $0.kind == .timeMachineSnapshot(dateString: "2026-12-09-090108") }))
    }

    @Test("PrivilegedSystemCleaner builds safely escaped commands and rejects unsafe items")
    func privilegedCommandBuilder() throws {
        let (tempHome, roots) = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: tempHome) }
        let fm = FileManager.default

        let quotedDir = roots.systemCaches.appendingPathComponent("com.vendor.my 'app'", isDirectory: true)
        let appleDir = roots.systemCaches.appendingPathComponent("com.apple.protected", isDirectory: true)
        try fm.createDirectory(at: quotedDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: appleDir, withIntermediateDirectories: true)

        let items = [
            ScannedItem(
                url: quotedDir,
                name: quotedDir.lastPathComponent,
                displayPath: quotedDir.path,
                category: .systemDeepClean,
                sizeBytes: 1024,
                modifiedDate: nil,
                isDirectory: true,
                requiresPermanentDelete: true,
                kind: .filesystem,
                requiresAdminPrivilege: true
            ),
            ScannedItem(
                url: appleDir,
                name: appleDir.lastPathComponent,
                displayPath: appleDir.path,
                category: .systemDeepClean,
                sizeBytes: 1024,
                modifiedDate: nil,
                isDirectory: true,
                requiresPermanentDelete: true,
                kind: .filesystem,
                requiresAdminPrivilege: true
            ),
            ScannedItem(
                url: URL(fileURLWithPath: "/"),
                name: "Valid Snap",
                displayPath: "com.apple.TimeMachine.2026-12-09-090108",
                category: .systemDeepClean,
                sizeBytes: 0,
                modifiedDate: nil,
                isDirectory: false,
                requiresPermanentDelete: true,
                kind: .timeMachineSnapshot(dateString: "2026-12-09-090108"),
                requiresAdminPrivilege: true
            ),
            ScannedItem(
                url: URL(fileURLWithPath: "/"),
                name: "Bad Snap",
                displayPath: "bad",
                category: .systemDeepClean,
                sizeBytes: 0,
                modifiedDate: nil,
                isDirectory: false,
                requiresPermanentDelete: true,
                kind: .timeMachineSnapshot(dateString: "2026-12-09; echo pwn"),
                requiresAdminPrivilege: true
            )
        ]

        let batch = PrivilegedSystemCleaner.buildShellCommand(items: items, roots: roots, excludedPaths: [])
        #expect(batch.validItems.count == 2)
        #expect(batch.failures.count == 2)
        let cmd = try #require(batch.command)
        #expect(cmd.contains("/bin/rm -rf -- "))
        #expect(cmd.contains("'\\''app'\\''"))
        #expect(cmd.contains("/usr/bin/tmutil deletelocalsnapshots '2026-12-09-090108'"))
    }
}

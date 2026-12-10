import Foundation
import Testing
@testable import NataCleanCore

private final class LockedCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0

    func increment() {
        lock.lock()
        value += 1
        lock.unlock()
    }

    func get() -> Int {
        lock.lock()
        defer { lock.unlock() }
        return value
    }
}

@Suite("Audit v3.1.2 Regression Tests")
struct AuditFixesTests {
    private func makeSandbox() throws -> (tempHome: URL, roots: ScanRoots, suiteName: String, defaults: UserDefaults) {
        let tempHome = FileManager.default.temporaryDirectory
            .appendingPathComponent("NataCleanAuditTests-\(UUID().uuidString)", isDirectory: true)
        let roots = ScanRoots(homeDirectory: tempHome)
        let fm = FileManager.default
        for dir in [
            roots.applicationsDirs[0],
            roots.applicationSupport,
            roots.appCaches,
            roots.preferences,
            roots.savedAppState,
            roots.userLogs,
            roots.httpStorages,
            roots.trash,
            roots.downloads,
            roots.desktop,
            roots.documents,
            roots.movies,
            roots.library.appendingPathComponent("Containers", isDirectory: true),
            roots.library.appendingPathComponent("WebKit", isDirectory: true),
            roots.library.appendingPathComponent("LaunchAgents", isDirectory: true)
        ] {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        let suiteName = "com.nataclean.audittests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        return (tempHome, roots, suiteName, defaults)
    }

    private func makeMockApp(
        in appsDir: URL,
        folderName: String,
        bundleID: String,
        displayName: String
    ) throws -> URL {
        let fm = FileManager.default
        let appURL = appsDir.appendingPathComponent("\(folderName).app", isDirectory: true)
        let contentsDir = appURL.appendingPathComponent("Contents", isDirectory: true)
        try fm.createDirectory(at: contentsDir, withIntermediateDirectories: true)
        let plist: [String: Any] = [
            "CFBundleIdentifier": bundleID,
            "CFBundleDisplayName": displayName,
            "CFBundleShortVersionString": "1.0.0"
        ]
        let plistData = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try plistData.write(to: contentsDir.appendingPathComponent("Info.plist"))
        try Data(repeating: 0xAA, count: 4096).write(to: contentsDir.appendingPathComponent("binary"))
        return appURL
    }

    // MARK: - P1: Exclusions enforced on Uninstall, Reset, and Admin fallback

    @Test("P1: Excluded file inside Application Support protects parent folder on Reset and Uninstall in Trash & Permanent modes")
    func uninstallAndResetEnforceExclusionsIncludingDescendants() async throws {
        let (tempHome, roots, suiteName, defaults) = try makeSandbox()
        defer {
            try? FileManager.default.removeItem(at: tempHome)
            defaults.removePersistentDomain(forName: suiteName)
        }
        let fm = FileManager.default

        let appsDir = roots.applicationsDirs[0]
        let appURL = try makeMockApp(in: appsDir, folderName: "DemoApp", bundleID: "com.demo.app", displayName: "DemoApp")

        let supportParent = roots.applicationSupport.appendingPathComponent("DemoApp", isDirectory: true)
        let nestedDir = supportParent.appendingPathComponent("Profiles", isDirectory: true)
        try fm.createDirectory(at: nestedDir, withIntermediateDirectories: true)
        let excludedKeepFile = nestedDir.appendingPathComponent("keep.db")
        let otherSupportFile = supportParent.appendingPathComponent("temp.log")
        try Data("user-keep".utf8).write(to: excludedKeepFile)
        try Data("disposable".utf8).write(to: otherSupportFile)

        let exclusions: Set<String> = [excludedKeepFile.path]

        // Scan should still list the app, and PathSafetyGuard must report containsExcludedItem for supportParent
        let scanService = AppUninstallerService()
        let scannedApps = await scanService.scanInstalledApps(roots: roots)
        let demoApp = try #require(scannedApps.first(where: { $0.bundleIdentifier == "com.demo.app" }))
        let supportEntry = try #require(demoApp.relatedFiles.first(where: { $0.kind == .applicationSupport }))

        let directValidation = PathSafetyGuard.validateAppUninstallFile(
            url: supportEntry.url,
            kind: .applicationSupport,
            roots: roots,
            excludedPaths: exclusions
        )
        if case .failure(let safetyErr) = directValidation {
            #expect(safetyErr == .containsExcludedItem)
        } else {
            Issue.record("Expected .containsExcludedItem for Application Support parent containing excluded file")
        }

        // 1. Reset (Application Support parent selected) in Move-to-Trash mode
        let sandboxTrash = roots.trash
        let trashService = AppUninstallerService(trashHandler: { url in
            let dest = sandboxTrash.appendingPathComponent("\(UUID().uuidString)-\(url.lastPathComponent)")
            try FileManager().moveItem(at: url, to: dest)
        })

        let resetTrashResult = await trashService.uninstall(
            app: demoApp,
            selectedFiles: [supportEntry],
            mode: .moveToTrash,
            roots: roots,
            excludedPaths: exclusions
        )
        #expect(resetTrashResult.cleanedCount == 0)
        #expect(resetTrashResult.failures.count == 1)
        #expect(resetTrashResult.failures.first?.reason == SafetyError.containsExcludedItem.errorDescription)
        #expect(fm.fileExists(atPath: excludedKeepFile.path))
        #expect(fm.fileExists(atPath: otherSupportFile.path))

        // 2. Reset in Permanent mode
        let resetPermResult = await scanService.uninstall(
            app: demoApp,
            selectedFiles: [supportEntry],
            mode: .permanent,
            roots: roots,
            excludedPaths: exclusions
        )
        #expect(resetPermResult.cleanedCount == 0)
        #expect(resetPermResult.failures.count == 1)
        #expect(resetPermResult.failures.first?.reason == SafetyError.containsExcludedItem.errorDescription)
        #expect(fm.fileExists(atPath: excludedKeepFile.path))
        #expect(fm.fileExists(atPath: otherSupportFile.path))

        // 3. Full Uninstall (app bundle + supportParent) in Trash & Permanent modes — supportParent & keep.db must remain untouched
        let bundleEntry = try #require(demoApp.relatedFiles.first(where: { $0.kind == .appBundle }))
        let fullTrashResult = await trashService.uninstall(
            app: demoApp,
            selectedFiles: [bundleEntry, supportEntry],
            mode: .moveToTrash,
            roots: roots,
            excludedPaths: exclusions
        )
        #expect(fullTrashResult.cleanedCount == 1)
        #expect(fullTrashResult.failures.count == 1)
        #expect(fullTrashResult.failures.first?.itemName == supportEntry.name)
        #expect(fm.fileExists(atPath: excludedKeepFile.path))

        // Recreate app bundle and also test Permanent mode + Admin fallback exclusion enforcement
        _ = try makeMockApp(in: appsDir, folderName: "DemoApp", bundleID: "com.demo.app", displayName: "DemoApp")
        let fullPermResult = await scanService.uninstall(
            app: demoApp,
            selectedFiles: [bundleEntry, supportEntry],
            mode: .permanent,
            roots: roots,
            excludedPaths: exclusions
        )
        #expect(fullPermResult.cleanedCount == 1)
        #expect(fullPermResult.failures.count == 1)
        #expect(fm.fileExists(atPath: excludedKeepFile.path))

        // Admin command builders must also enforce excludedPaths (both direct exclusion & descendant exclusion)
        _ = try makeMockApp(in: appsDir, folderName: "DemoApp", bundleID: "com.demo.app", displayName: "DemoApp")
        let innerAppFile = appURL.appendingPathComponent("Contents/Info.plist")
        let removeBatch = PrivilegedSystemCleaner.buildRemoveAppBundlesShellCommand(
            urls: [appURL],
            roots: roots,
            excludedPaths: [innerAppFile.path]
        )
        #expect(removeBatch.command == nil)
        #expect(removeBatch.validURLs.isEmpty)
        #expect(removeBatch.failures.first?.reason == SafetyError.containsExcludedItem.errorDescription)

        let trashBatch = PrivilegedSystemCleaner.buildTrashAppBundlesShellCommand(
            urls: [appURL],
            roots: roots,
            excludedPaths: [appURL.path]
        )
        #expect(trashBatch.command == nil)
        #expect(trashBatch.validURLs.isEmpty)
        #expect(trashBatch.failures.first?.reason == SafetyError.excludedByUser.errorDescription)
    }

    // MARK: - P1: Preserve Trash mode when permission denied

    @Test("P1: Permission denied in Move-to-Trash mode never invokes permanent deletion")
    func trashModePreservedWhenPermissionDenied() async throws {
        let (tempHome, roots, suiteName, defaults) = try makeSandbox()
        defer {
            try? FileManager.default.removeItem(at: tempHome)
            defaults.removePersistentDomain(forName: suiteName)
        }
        let fm = FileManager.default

        let appsDir = roots.applicationsDirs[0]
        let appURL = try makeMockApp(in: appsDir, folderName: "ProtectedApp", bundleID: "com.demo.protected", displayName: "ProtectedApp")
        let bundleEntry = AppRelatedFile(
            url: appURL,
            name: appURL.lastPathComponent,
            displayPath: roots.displayPath(for: appURL),
            kind: .appBundle,
            sizeBytes: 4096
        )
        let appModel = InstalledApp(
            name: "ProtectedApp",
            bundleIdentifier: "com.demo.protected",
            version: "1.0.0",
            bundleURL: appURL,
            bundleSizeBytes: 4096,
            modifiedDate: Date(),
            relatedFiles: [bundleEntry],
            totalSizeBytes: 4096
        )

        // Verify shell builder for privileged trash uses /bin/mv (never rm)
        let trashCmdBatch = PrivilegedSystemCleaner.buildTrashAppBundlesShellCommand(
            urls: [appURL],
            roots: roots,
            excludedPaths: []
        )
        let trashCmd = try #require(trashCmdBatch.command)
        #expect(trashCmd.contains("/bin/mv --"))
        #expect(!trashCmd.contains("rm "))
        #expect(!trashCmd.contains("rm -rf"))

        // Case A: Standard trash fails with EACCES; privilegedTrashHandler succeeds -> moved to Trash, privilegedRemove NEVER called
        let permRemoveCounterA = LockedCounter()
        let privTrashCounterA = LockedCounter()
        let sandboxTrash = roots.trash
        let serviceA = AppUninstallerService(
            trashHandler: { _ in
                throw NSError(domain: NSPOSIXErrorDomain, code: Int(EACCES), userInfo: [NSLocalizedDescriptionKey: "Permission denied"])
            },
            privilegedTrashHandler: { urls, _, _ in
                privTrashCounterA.increment()
                do {
                    for url in urls {
                        let dst = sandboxTrash.appendingPathComponent(url.lastPathComponent)
                        try FileManager().moveItem(at: url, to: dst)
                    }
                    return .success(())
                } catch {
                    return .failure(error)
                }
            },
            privilegedRemoveHandler: { _, _, _ in
                permRemoveCounterA.increment()
                return .success(())
            }
        )

        let resA = await serviceA.uninstall(app: appModel, selectedFiles: [bundleEntry], mode: .moveToTrash, roots: roots)
        #expect(permRemoveCounterA.get() == 0)
        #expect(privTrashCounterA.get() == 1)
        #expect(resA.cleanedCount == 1)
        #expect(resA.freedBytes == 0)
        #expect(resA.trashedBytes == 4096)
        #expect(!fm.fileExists(atPath: appURL.path))
        #expect(fm.fileExists(atPath: sandboxTrash.appendingPathComponent("ProtectedApp.app").path))

        // Case B: Standard trash fails with EACCES AND privilegedTrashHandler also fails -> app stays intact at original path, permanent delete NEVER called
        let appURLB = try makeMockApp(in: appsDir, folderName: "StillIntactApp", bundleID: "com.demo.intact", displayName: "StillIntactApp")
        let bundleEntryB = AppRelatedFile(
            url: appURLB,
            name: appURLB.lastPathComponent,
            displayPath: roots.displayPath(for: appURLB),
            kind: .appBundle,
            sizeBytes: 4096
        )
        let appModelB = InstalledApp(
            name: "StillIntactApp",
            bundleIdentifier: "com.demo.intact",
            version: "1.0.0",
            bundleURL: appURLB,
            bundleSizeBytes: 4096,
            modifiedDate: Date(),
            relatedFiles: [bundleEntryB],
            totalSizeBytes: 4096
        )

        let permRemoveCounterB = LockedCounter()
        let serviceB = AppUninstallerService(
            trashHandler: { _ in
                throw NSError(domain: NSCocoaErrorDomain, code: NSFileWriteNoPermissionError, userInfo: [NSLocalizedDescriptionKey: "Permission denied"])
            },
            privilegedTrashHandler: { _, _, _ in
                .failure(NSError(domain: "PrivilegedSystemCleaner", code: -128, userInfo: [NSLocalizedDescriptionKey: "Dibatalkan oleh pengguna."]))
            },
            privilegedRemoveHandler: { _, _, _ in
                permRemoveCounterB.increment()
                return .success(())
            }
        )

        let resB = await serviceB.uninstall(app: appModelB, selectedFiles: [bundleEntryB], mode: .moveToTrash, roots: roots)
        #expect(permRemoveCounterB.get() == 0)
        #expect(resB.cleanedCount == 0)
        #expect(resB.failures.count == 1)
        #expect(resB.failures.first?.reason.contains("tidak dihapus permanen") == true)
        #expect(fm.fileExists(atPath: appURLB.path))
    }

    // MARK: - P1: Per-group & just-in-time duplicate re-verification

    @Test("P1: Duplicate removal re-verifies target and kept copy right before deleting each target")
    func duplicateReverificationJustInTimePerTarget() async throws {
        let (tempHome, roots, suiteName, defaults) = try makeSandbox()
        defer {
            try? FileManager.default.removeItem(at: tempHome)
            defaults.removePersistentDomain(forName: suiteName)
        }
        let fm = FileManager.default

        let payloadA = Data(repeating: 0x11, count: 1_100_000)
        let payloadB = Data(repeating: 0x22, count: 1_100_000)

        let keptA = roots.downloads.appendingPathComponent("a-kept.bin")
        let targetA = roots.desktop.appendingPathComponent("a-target.bin")
        let keptB = roots.downloads.appendingPathComponent("b-kept.bin")
        let targetB = roots.desktop.appendingPathComponent("b-target.bin")

        try payloadA.write(to: keptA)
        try payloadA.write(to: targetA)
        try payloadB.write(to: keptB)
        try payloadB.write(to: targetB)

        let scanner = DuplicateFinderService()
        let groups = await scanner.scanDuplicates(roots: roots, minSizeBytes: DuplicateMinSizeFilter.over1MB.rawValue)
        let groupA = try #require(groups.first(where: { $0.files.contains(where: { $0.url.lastPathComponent == "a-kept.bin" }) }))
        let groupB = try #require(groups.first(where: { $0.files.contains(where: { $0.url.lastPathComponent == "b-kept.bin" }) }))

        let targetEntryA = try #require(groupA.files.first(where: { $0.url.lastPathComponent == "a-target.bin" }))
        let targetEntryB = try #require(groupB.files.first(where: { $0.url.lastPathComponent == "b-target.bin" }))

        // Right before targetA is checked/deleted (after initial group check passed!), tamper with targetA's bytes
        // Right before targetB is checked/deleted, move keptB away
        let sandboxTrash = roots.trash
        let remover = DuplicateFinderService(
            trashHandler: { url in
                let dst = sandboxTrash.appendingPathComponent(url.lastPathComponent)
                try FileManager().moveItem(at: url, to: dst)
            },
            beforeTargetDeleteReverify: { _, target in
                if target.url.lastPathComponent == "a-target.bin" {
                    var mutated = Data(repeating: 0x11, count: 1_100_000)
                    mutated[4096] = 0x99
                    try? mutated.write(to: targetA)
                } else if target.url.lastPathComponent == "b-target.bin" {
                    let movedKeptB = roots.documents.appendingPathComponent("b-kept-moved.bin")
                    try? FileManager().moveItem(at: keptB, to: movedKeptB)
                }
            }
        )

        let result = await remover.removeDuplicates(
            selectedIDs: [targetEntryA.id, targetEntryB.id],
            groups: [groupA, groupB],
            mode: .moveToTrash,
            roots: roots
        )

        #expect(result.cleanedCount == 0)
        #expect(result.failures.count == 2)
        #expect(result.failures.allSatisfy { $0.reason.contains("scan ulang") })
        #expect(fm.fileExists(atPath: targetA.path))
        #expect(fm.fileExists(atPath: targetB.path))
    }

    // MARK: - History legacy upgrade estimate

    @Test("History flags pre-v3.1.2 totals as legacy estimate when unrecoverable")
    func historyLegacyEstimateFlagOnUpgrade() throws {
        let (tempHome, _, suiteName, defaults) = try makeSandbox()
        defer {
            try? FileManager.default.removeItem(at: tempHome)
            defaults.removePersistentDomain(forName: suiteName)
        }

        // Case 1: Upgraded user with pre-v3.1.2 moveToTrash entry having freedBytes > 0 and trashedBytes == 0
        let legacyEntry = CleanHistoryEntry(
            cleanedCount: 4,
            freedBytes: 50_000_000,
            trashedBytes: 0,
            mode: .moveToTrash,
            categories: [.appCaches]
        )
        let encoded = try JSONEncoder().encode([legacyEntry])
        defaults.set(encoded, forKey: "nataclean.history")
        defaults.set(NSNumber(value: Int64(50_000_000)), forKey: "nataclean.totalFreedBytesEver")

        let legacyStore = ExclusionStore(defaults: defaults)
        let summary1 = legacyStore.loadTotalFreedSummary()
        #expect(summary1.totalFreedBytes == 50_000_000)
        #expect(summary1.isLegacyEstimate == true)

        // Case 2: Fresh install with v3.1.2+ separated Move-to-Trash + Permanent entries
        let freshSuite = "com.nataclean.freshtests.\(UUID().uuidString)"
        let freshDefaults = UserDefaults(suiteName: freshSuite)!
        defer { freshDefaults.removePersistentDomain(forName: freshSuite) }

        let freshStore = ExclusionStore(defaults: freshDefaults)
        #expect(freshStore.loadTotalFreedSummary() == FreedBytesSummary(totalFreedBytes: 0, isLegacyEstimate: false))

        _ = freshStore.appendHistory(
            CleanHistoryEntry(cleanedCount: 2, freedBytes: 0, trashedBytes: 10_000, mode: .moveToTrash, categories: [.appCaches])
        )
        _ = freshStore.appendHistory(
            CleanHistoryEntry(cleanedCount: 1, freedBytes: 4_000, trashedBytes: 0, mode: .permanent, categories: [.trash])
        )
        let summary2 = freshStore.loadTotalFreedSummary()
        #expect(summary2 == FreedBytesSummary(totalFreedBytes: 4_000, isLegacyEstimate: false))
    }
}

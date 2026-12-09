import Foundation
import Testing
@testable import NataCleanCore

@Suite("Code Review Regression Tests")
struct CodeReviewFixesTests {
    private func makeSandbox() throws -> (tempHome: URL, roots: ScanRoots, suiteName: String, defaults: UserDefaults) {
        let tempHome = FileManager.default.temporaryDirectory
            .appendingPathComponent("NataCleanReviewTests-\(UUID().uuidString)", isDirectory: true)
        let roots = ScanRoots(homeDirectory: tempHome)
        let fm = FileManager.default
        for dir in [
            roots.appCaches,
            roots.userLogs,
            roots.crashReporter,
            roots.trash,
            roots.downloads,
            roots.desktop,
            roots.documents,
            roots.movies,
            roots.applicationsDirs[0]
        ] {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        let suiteName = "com.nataclean.reviewtests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        return (tempHome, roots, suiteName, defaults)
    }

    // MARK: - P1: Excluded Descendant Protection

    @Test("P1: Parent folder containing excluded file is skipped in both Trash and Permanent modes")
    func parentFolderWithExcludedDescendantIsProtected() async throws {
        let (tempHome, roots, suiteName, defaults) = try makeSandbox()
        defer {
            try? FileManager.default.removeItem(at: tempHome)
            defaults.removePersistentDomain(forName: suiteName)
        }
        let fm = FileManager.default

        let parentDir = roots.appCaches.appendingPathComponent("com.demo.parent", isDirectory: true)
        let nestedDir = parentDir.appendingPathComponent("nested", isDirectory: true)
        try fm.createDirectory(at: nestedDir, withIntermediateDirectories: true)
        let excludedFile = nestedDir.appendingPathComponent("keep.dat")
        let siblingFile = parentDir.appendingPathComponent("cache.tmp")
        try Data("important-data".utf8).write(to: excludedFile)
        try Data("disposable".utf8).write(to: siblingFile)

        let exclusions: Set<String> = [excludedFile.path]

        // PathSafetyGuard must reject parentDir with .containsExcludedItem
        let validation = PathSafetyGuard.validateDeletion(
            itemURL: parentDir,
            category: .appCaches,
            roots: roots,
            excludedPaths: exclusions
        )
        if case .failure(let safetyErr) = validation {
            #expect(safetyErr == .containsExcludedItem)
        } else {
            Issue.record("Expected .containsExcludedItem failure")
        }

        let parentItem = ScannedItem(
            url: parentDir,
            name: parentDir.lastPathComponent,
            displayPath: roots.displayPath(for: parentDir),
            category: .appCaches,
            sizeBytes: 4096,
            modifiedDate: Date(),
            isDirectory: true,
            requiresPermanentDelete: false
        )

        // Mode 1: Move to Trash (sandboxed into roots.trash)
        let sandboxTrash = roots.trash
        let trashCleaner = DiskCleaner { url in
            let dst = sandboxTrash.appendingPathComponent(url.lastPathComponent)
            try FileManager().moveItem(at: url, to: dst)
        }
        let trashResult = await trashCleaner.clean(
            items: [parentItem],
            mode: .moveToTrash,
            roots: roots,
            excludedPaths: exclusions
        )
        #expect(trashResult.cleanedCount == 0)
        #expect(trashResult.failures.count == 1)
        #expect(trashResult.failures.first?.reason == SafetyError.containsExcludedItem.errorDescription)
        #expect(fm.fileExists(atPath: excludedFile.path))
        #expect(fm.fileExists(atPath: siblingFile.path))

        // Mode 2: Permanent
        let permResult = await DiskCleaner().clean(
            items: [parentItem],
            mode: .permanent,
            roots: roots,
            excludedPaths: exclusions
        )
        #expect(permResult.cleanedCount == 0)
        #expect(permResult.failures.count == 1)
        #expect(permResult.failures.first?.reason == SafetyError.containsExcludedItem.errorDescription)
        #expect(fm.fileExists(atPath: excludedFile.path))
        #expect(fm.fileExists(atPath: siblingFile.path))

        // SpaceLensService must also reject folder containing excluded item
        let userFolder = tempHome.appendingPathComponent("WorkData", isDirectory: true)
        let userKeep = userFolder.appendingPathComponent("sub/secret.txt")
        try fm.createDirectory(at: userKeep.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("secret".utf8).write(to: userKeep)
        #expect(!SpaceLensService.canSafelyTrash(userFolder, roots: roots, excludedPaths: [userKeep.path]))
        let lensEntry = SpaceLensEntry(
            url: userFolder,
            name: userFolder.lastPathComponent,
            displayPath: roots.displayPath(for: userFolder),
            sizeBytes: 6,
            isDirectory: true,
            canDeleteSafely: false
        )
        let lensOutcome = await SpaceLensService().moveToTrash(entry: lensEntry, roots: roots, excludedPaths: [userKeep.path])
        if case .success = lensOutcome {
            Issue.record("SpaceLensService should have rejected folder with excluded descendant")
        }
        #expect(fm.fileExists(atPath: userKeep.path))
    }

    // MARK: - P1: Re-verify Duplicates Before Deleting

    @Test("P1: Duplicate removal skips group if kept copy moved/edited or target content changed")
    func duplicateReverificationProtectsModifiedOrMovedGroups() async throws {
        let (tempHome, roots, suiteName, defaults) = try makeSandbox()
        defer {
            try? FileManager.default.removeItem(at: tempHome)
            defaults.removePersistentDomain(forName: suiteName)
        }
        let fm = FileManager.default
        let service = DuplicateFinderService()

        let basePayload = Data(repeating: 0x42, count: 1_100_000)

        // Case A: Kept copy is moved away after scan -> target must NOT be deleted
        let keptMovedOrig = roots.downloads.appendingPathComponent("a-kept.bin")
        let targetMovedGroup = roots.desktop.appendingPathComponent("a-copy.bin")
        try basePayload.write(to: keptMovedOrig)
        try basePayload.write(to: targetMovedGroup)

        let groupsA = await service.scanDuplicates(roots: roots, minSizeBytes: DuplicateMinSizeFilter.over1MB.rawValue)
        let groupA = try #require(groupsA.first(where: { $0.files.contains(where: { $0.url.lastPathComponent == "a-kept.bin" }) }))
        let targetA = try #require(groupA.files.first(where: { $0.url.lastPathComponent == "a-copy.bin" }))

        let relocatedURL = roots.movies.appendingPathComponent("a-kept-relocated.bin")
        try fm.moveItem(at: keptMovedOrig, to: relocatedURL)

        let resA = await service.removeDuplicates(selectedIDs: [targetA.id], groups: [groupA], mode: .permanent, roots: roots)
        #expect(resA.cleanedCount == 0)
        #expect(resA.failures.count == 1)
        #expect(resA.failures.first?.reason.localizedCaseInsensitiveContains("scan ulang") == true)
        #expect(fm.fileExists(atPath: targetMovedGroup.path))
        try fm.removeItem(at: relocatedURL)
        try fm.removeItem(at: targetMovedGroup)

        // Case B: Kept copy is edited after scan -> target must NOT be deleted
        let keptEdited = roots.downloads.appendingPathComponent("b-kept.bin")
        let targetB = roots.desktop.appendingPathComponent("b-copy.bin")
        try basePayload.write(to: keptEdited)
        try basePayload.write(to: targetB)

        let groupsB = await service.scanDuplicates(roots: roots, minSizeBytes: DuplicateMinSizeFilter.over1MB.rawValue)
        let groupB = try #require(groupsB.first)
        let targetEntryB = try #require(groupB.files.first(where: { $0.url.lastPathComponent == "b-copy.bin" }))

        var editedPayload = basePayload
        editedPayload[500_000] = 0x77
        try editedPayload.write(to: keptEdited)

        let resB = await service.removeDuplicates(selectedIDs: [targetEntryB.id], groups: [groupB], mode: .permanent, roots: roots)
        #expect(resB.cleanedCount == 0)
        #expect(resB.failures.count == 1)
        #expect(fm.fileExists(atPath: targetB.path))
        try fm.removeItem(at: keptEdited)
        try fm.removeItem(at: targetB)

        // Case C: Target content changed after scan -> target must NOT be deleted
        let keptC = roots.downloads.appendingPathComponent("c-kept.bin")
        let targetC = roots.desktop.appendingPathComponent("c-copy.bin")
        try basePayload.write(to: keptC)
        try basePayload.write(to: targetC)

        let groupsC = await service.scanDuplicates(roots: roots, minSizeBytes: DuplicateMinSizeFilter.over1MB.rawValue)
        let groupC = try #require(groupsC.first)
        let targetEntryC = try #require(groupC.files.first(where: { $0.url.lastPathComponent == "c-copy.bin" }))

        var changedTargetPayload = basePayload
        changedTargetPayload[123_456] = 0x99
        try changedTargetPayload.write(to: targetC)

        let resC = await service.removeDuplicates(selectedIDs: [targetEntryC.id], groups: [groupC], mode: .permanent, roots: roots)
        #expect(resC.cleanedCount == 0)
        #expect(resC.failures.count == 1)
        #expect(fm.fileExists(atPath: targetC.path))
    }

    // MARK: - P2: Freed Space vs Trashed Space Accounting

    @Test("P2: Moving 5 GB to Trash records 0 GB freed; emptying Trash adds 5 GB once")
    func freedBytesVsTrashedBytesAccounting() async throws {
        let (tempHome, roots, suiteName, defaults) = try makeSandbox()
        defer {
            try? FileManager.default.removeItem(at: tempHome)
            defaults.removePersistentDomain(forName: suiteName)
        }
        let fm = FileManager.default
        let store = ExclusionStore(defaults: defaults)

        let fiveGB: Int64 = 5_000_000_000
        let cacheItemURL = roots.appCaches.appendingPathComponent("com.demo.bigcache", isDirectory: true)
        try fm.createDirectory(at: cacheItemURL, withIntermediateDirectories: true)
        try Data("cache-payload".utf8).write(to: cacheItemURL.appendingPathComponent("blob.bin"))

        let scannedCache = ScannedItem(
            url: cacheItemURL,
            name: cacheItemURL.lastPathComponent,
            displayPath: roots.displayPath(for: cacheItemURL),
            category: .appCaches,
            sizeBytes: fiveGB,
            modifiedDate: Date(),
            isDirectory: true,
            requiresPermanentDelete: false
        )

        // Sandbox trashHandler moves item into roots.trash
        let sandboxTrash = roots.trash
        let cleaner = DiskCleaner { url in
            let dst = sandboxTrash.appendingPathComponent(url.lastPathComponent)
            try FileManager().moveItem(at: url, to: dst)
        }

        // Step 1: Move 5 GB item to Trash -> 0 GB freed, 5 GB trashed
        let trashMoveResult = await cleaner.clean(
            items: [scannedCache],
            mode: .moveToTrash,
            roots: roots
        )
        #expect(trashMoveResult.cleanedCount == 1)
        #expect(trashMoveResult.freedBytes == 0)
        #expect(trashMoveResult.trashedBytes == fiveGB)

        _ = store.appendHistory(
            CleanHistoryEntry(
                cleanedCount: trashMoveResult.cleanedCount,
                freedBytes: trashMoveResult.freedBytes,
                trashedBytes: trashMoveResult.trashedBytes,
                mode: trashMoveResult.mode,
                categories: [.appCaches]
            )
        )
        #expect(store.loadTotalFreedBytesEver() == 0)

        // Step 2: Empty Trash permanently -> 5 GB freed once!
        let trashedURL = sandboxTrash.appendingPathComponent("com.demo.bigcache", isDirectory: true)
        #expect(fm.fileExists(atPath: trashedURL.path))
        let trashItem = ScannedItem(
            url: trashedURL,
            name: trashedURL.lastPathComponent,
            displayPath: roots.displayPath(for: trashedURL),
            category: .trash,
            sizeBytes: fiveGB,
            modifiedDate: Date(),
            isDirectory: true,
            requiresPermanentDelete: true
        )

        let emptyTrashResult = await cleaner.clean(
            items: [trashItem],
            mode: .moveToTrash,
            roots: roots
        )
        #expect(emptyTrashResult.cleanedCount == 1)
        #expect(emptyTrashResult.freedBytes == fiveGB)
        #expect(emptyTrashResult.trashedBytes == 0)

        _ = store.appendHistory(
            CleanHistoryEntry(
                cleanedCount: emptyTrashResult.cleanedCount,
                freedBytes: emptyTrashResult.freedBytes,
                trashedBytes: emptyTrashResult.trashedBytes,
                mode: .permanent,
                categories: [.trash]
            )
        )
        #expect(store.loadTotalFreedBytesEver() == fiveGB)
        #expect(!fm.fileExists(atPath: trashedURL.path))

        // Verify AppUninstallerService & DuplicateFinderService separate trashedBytes in moveToTrash mode
        let demoAppURL = roots.applicationsDirs[0].appendingPathComponent("TrashTest.app", isDirectory: true)
        try fm.createDirectory(at: demoAppURL.appendingPathComponent("Contents"), withIntermediateDirectories: true)
        let uninstallSandboxTrash = sandboxTrash.appendingPathComponent("uninstaller", isDirectory: true)
        try fm.createDirectory(at: uninstallSandboxTrash, withIntermediateDirectories: true)
        let uninstaller = AppUninstallerService { url in
            try FileManager().moveItem(at: url, to: uninstallSandboxTrash.appendingPathComponent(url.lastPathComponent))
        }
        let dummyApp = InstalledApp(
            name: "TrashTest",
            bundleIdentifier: "com.test.trash",
            version: "1.0",
            bundleURL: demoAppURL,
            bundleSizeBytes: 2_000_000,
            modifiedDate: Date(),
            relatedFiles: [],
            totalSizeBytes: 2_000_000
        )
        let bundleFile = AppRelatedFile(
            url: demoAppURL,
            name: "TrashTest.app",
            displayPath: roots.displayPath(for: demoAppURL),
            kind: .appBundle,
            sizeBytes: 2_000_000
        )
        let uninstallResult = await uninstaller.uninstall(
            app: dummyApp,
            selectedFiles: [bundleFile],
            mode: .moveToTrash,
            roots: roots
        )
        #expect(uninstallResult.cleanedCount == 1)
        #expect(uninstallResult.freedBytes == 0)
        #expect(uninstallResult.trashedBytes == 2_000_000)

        // DuplicateFinderService moveToTrash
        let dupPayload = Data(repeating: 0x31, count: 1_050_000)
        let dupOrig = roots.downloads.appendingPathComponent("dup-orig.bin")
        let dupCopy = roots.downloads.appendingPathComponent("dup-copy.bin")
        try dupPayload.write(to: dupOrig)
        try dupPayload.write(to: dupCopy)
        let dupTrashDir = sandboxTrash.appendingPathComponent("dups", isDirectory: true)
        try fm.createDirectory(at: dupTrashDir, withIntermediateDirectories: true)
        let dupService = DuplicateFinderService { url in
            try FileManager().moveItem(at: url, to: dupTrashDir.appendingPathComponent(url.lastPathComponent))
        }
        let dupGroups = await dupService.scanDuplicates(roots: roots, minSizeBytes: DuplicateMinSizeFilter.over1MB.rawValue)
        let dupGroup = try #require(dupGroups.first)
        let dupTarget = try #require(dupGroup.files.first(where: { $0.url.lastPathComponent == "dup-copy.bin" }))
        let dupResult = await dupService.removeDuplicates(
            selectedIDs: [dupTarget.id],
            groups: [dupGroup],
            mode: .moveToTrash,
            roots: roots
        )
        #expect(dupResult.cleanedCount == 1)
        #expect(dupResult.freedBytes == 0)
        #expect(dupResult.trashedBytes == 1_050_000)

        // Legacy CleanHistoryEntry without trashedBytes decodes cleanly with trashedBytes == 0
        let legacyJSON = """
        [{"id":"\(UUID().uuidString)","timestamp":0,"cleanedCount":2,"freedBytes":1024,"mode":"permanent","categories":["appCaches"]}]
        """
        let decoded = try JSONDecoder().decode([CleanHistoryEntry].self, from: Data(legacyJSON.utf8))
        #expect(decoded.count == 1)
        #expect(decoded.first?.freedBytes == 1024)
        #expect(decoded.first?.trashedBytes == 0)
    }
}

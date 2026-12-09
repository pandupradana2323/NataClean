import Foundation
import Testing
@testable import NataCleanCore

@Suite("v3.1 Features Tests")
struct V31FeaturesTests {
    private func makeSandbox() throws -> (tempHome: URL, roots: ScanRoots) {
        let tempHome = FileManager.default.temporaryDirectory
            .appendingPathComponent("NataCleanV31Tests-\(UUID().uuidString)", isDirectory: true)
        let roots = ScanRoots(homeDirectory: tempHome)
        let fm = FileManager.default
        for dir in [
            roots.downloads,
            roots.desktop,
            roots.documents,
            roots.movies,
            roots.library.appendingPathComponent("LaunchAgents", isDirectory: true)
        ] {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return (tempHome, roots)
    }

    @Test("SystemBoostService parses top processes with spaces in paths and protects system PIDs")
    func parseTopProcesses() throws {
        let sample = """
            0  12.4   819200 /System/Library/CoreServices/kernel_task
            1   0.3    12000 /sbin/launchd
          412  45.2   524288 /Applications/Google Chrome.app/Contents/MacOS/Google Chrome
          555   8.5   102400 /Applications/NataClean.app/Contents/MacOS/NataClean
          890  19,6    65536 /Applications/Visual Studio Code.app/Contents/MacOS/Electron
          901   2.0    32768 /usr/libexec/logd
        """

        let parsed = SystemBoostService.parseTopProcesses(psOutput: sample, currentPID: 555)
        #expect(parsed.count == 6)

        let chrome = try #require(parsed.first(where: { $0.pid == 412 }))
        #expect(chrome.name == "Google Chrome")
        #expect(chrome.cpuPercent == 45.2)
        #expect(chrome.memoryBytes == 524_288 * 1024)
        #expect(!chrome.isProtectedSystemProcess)

        let vscode = try #require(parsed.first(where: { $0.pid == 890 }))
        #expect(vscode.name == "Visual Studio Code")
        #expect(vscode.cpuPercent == 19.6)
        #expect(vscode.memoryBytes == 65_536 * 1024)
        #expect(!vscode.isProtectedSystemProcess)

        let kernel = try #require(parsed.first(where: { $0.pid == 0 }))
        #expect(kernel.isProtectedSystemProcess)

        let launchd = try #require(parsed.first(where: { $0.pid == 1 }))
        #expect(launchd.isProtectedSystemProcess)

        let selfProc = try #require(parsed.first(where: { $0.pid == 555 }))
        #expect(selfProc.isProtectedSystemProcess)

        let logd = try #require(parsed.first(where: { $0.pid == 901 }))
        #expect(logd.isProtectedSystemProcess)
    }

    @Test("PrivilegedSystemCleaner builds expected boost shell command combinations")
    func buildBoostShellCommand() {
        let all = PrivilegedSystemCleaner.buildBoostShellCommand(
            purgeMemory: true,
            flushDNSCache: true,
            thinSnapshots: true
        )
        #expect(
            all == "/usr/sbin/purge; /usr/bin/dscacheutil -flushcache && /usr/bin/killall -HUP mDNSResponder; /usr/bin/tmutil thinlocalsnapshots / 5000000000 4"
        )

        let dnsOnly = PrivilegedSystemCleaner.buildBoostShellCommand(
            purgeMemory: false,
            flushDNSCache: true,
            thinSnapshots: false
        )
        #expect(dnsOnly == "/usr/bin/dscacheutil -flushcache && /usr/bin/killall -HUP mDNSResponder")

        let none = PrivilegedSystemCleaner.buildBoostShellCommand(
            purgeMemory: false,
            flushDNSCache: false,
            thinSnapshots: false
        )
        #expect(none == nil)
    }

    @Test("StartupAgentsService parses launchctl disabled output and scans sandbox LaunchAgents safely")
    func startupAgentsParsingAndScan() async throws {
        let launchctlOutput = """
        disabled services = {
            "com.example.updater" => disabled
            "com.vendor.helper" => true
            "com.active.app" => enabled
            "com.active.two" => false
        }
        """
        let disabled = StartupAgentsService.parseDisabledLabels(launchctlOutput: launchctlOutput)
        #expect(disabled == ["com.example.updater", "com.vendor.helper"])

        let (tempHome, roots) = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: tempHome) }
        let fm = FileManager.default
        let agentsDir = roots.library.appendingPathComponent("LaunchAgents", isDirectory: true)

        func writePlist(fileName: String, dict: [String: Any]) throws -> URL {
            let url = agentsDir.appendingPathComponent(fileName)
            let data = try PropertyListSerialization.data(fromPropertyList: dict, format: .xml, options: 0)
            try data.write(to: url)
            return url
        }

        let activeURL = try writePlist(
            fileName: "com.demo.sync.plist",
            dict: [
                "Label": "com.demo.sync",
                "Program": "/Applications/DemoSync.app/Contents/MacOS/DemoSync",
                "RunAtLoad": true
            ]
        )
        _ = try writePlist(
            fileName: "com.example.updater.plist",
            dict: [
                "Label": "com.example.updater",
                "ProgramArguments": ["/usr/local/bin/updater"],
                "RunAtLoad": true
            ]
        )
        _ = try writePlist(
            fileName: "com.apple.protected.plist",
            dict: ["Label": "com.apple.protected", "Program": "/usr/bin/true"]
        )
        _ = try writePlist(
            fileName: "com.nataclean.agent.plist",
            dict: ["Label": "com.nataclean.agent", "Program": "/Applications/NataClean.app/Contents/MacOS/NataClean"]
        )
        let symlinkPlist = agentsDir.appendingPathComponent("com.symlink.agent.plist")
        try fm.createSymbolicLink(at: symlinkPlist, withDestinationURL: activeURL)

        let service = StartupAgentsService()
        let scanned = await service.scanAgents(roots: roots, disabledLabelsOverride: disabled)

        #expect(scanned.count == 2)
        let activeItem = try #require(scanned.first(where: { $0.label == "com.demo.sync" }))
        #expect(activeItem.isEnabled)
        #expect(activeItem.displayName == "DemoSync")
        #expect(activeItem.scope == .user)

        let disabledItem = try #require(scanned.first(where: { $0.label == "com.example.updater" }))
        #expect(!disabledItem.isEnabled)
    }

    @Test("DuplicateFinderService detects true duplicates, skips packages/symlinks, and preserves one copy on delete")
    func duplicateFinderScanAndSafeDelete() async throws {
        let (tempHome, roots) = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: tempHome) }
        let fm = FileManager.default

        let payloadA = Data(repeating: 0x41, count: 1_200_000)
        var payloadB = Data(repeating: 0x41, count: 1_200_000)
        payloadB[600_000] = 0x99 // Same size & same head/tail, different middle!
        let payloadUnique = Data(repeating: 0x55, count: 1_300_000)

        let origURL = roots.downloads.appendingPathComponent("video-orig.bin")
        let copy1URL = roots.desktop.appendingPathComponent("video-copy1.bin")
        let copy2URL = roots.documents.appendingPathComponent("video-copy2.bin")
        let diffSameSizeURL = roots.downloads.appendingPathComponent("same-size-different.bin")
        let uniqueURL = roots.movies.appendingPathComponent("unique.bin")
        let symlinkURL = roots.downloads.appendingPathComponent("symlink-copy.bin")
        let packageDir = roots.downloads.appendingPathComponent("Bundle.app", isDirectory: true)

        try payloadA.write(to: origURL)
        try payloadA.write(to: copy1URL)
        try payloadA.write(to: copy2URL)
        try payloadB.write(to: diffSameSizeURL)
        try payloadUnique.write(to: uniqueURL)
        try fm.createSymbolicLink(at: symlinkURL, withDestinationURL: origURL)
        try fm.createDirectory(at: packageDir, withIntermediateDirectories: true)
        try payloadA.write(to: packageDir.appendingPathComponent("inside.bin"))

        let service = DuplicateFinderService()
        let groups = await service.scanDuplicates(
            roots: roots,
            minSizeBytes: DuplicateMinSizeFilter.over1MB.rawValue
        )

        #expect(groups.count == 1)
        let group = try #require(groups.first)
        #expect(group.files.count == 3)
        #expect(group.wastedBytes == 2_400_000)

        let smartSelection = DuplicateFinderService.smartSelectedDuplicateIDs(groups: groups)
        #expect(smartSelection.count == 2)

        // Attempting to delete ALL 3 files in the group must keep 1 original copy on disk
        let allIDs = Set(group.files.map(\.id))
        let result = await service.removeDuplicates(
            selectedIDs: allIDs,
            groups: groups,
            mode: .permanent,
            roots: roots
        )

        #expect(result.cleanedCount == 2)
        #expect(result.failures.count == 1)
        let remainingCount = group.files.filter { fm.fileExists(atPath: $0.url.path) }.count
        #expect(remainingCount == 1)
    }

    @Test("SpaceLensService protects critical user folders and sorts scanned entries descending")
    func spaceLensSafetyAndScan() async throws {
        let (tempHome, roots) = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: tempHome) }
        let fm = FileManager.default

        let libraryDir = roots.library
        let librarySub = libraryDir.appendingPathComponent("Caches/test.bin")
        try fm.createDirectory(at: librarySub.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 0x01, count: 1024).write(to: librarySub)

        let safeFile = roots.downloads.appendingPathComponent("archive.zip")
        try Data(repeating: 0x02, count: 50_000).write(to: safeFile)

        let bigFolder = roots.homeDirectory.appendingPathComponent("Projects", isDirectory: true)
        try fm.createDirectory(at: bigFolder, withIntermediateDirectories: true)
        try Data(repeating: 0x03, count: 200_000).write(to: bigFolder.appendingPathComponent("big.bin"))

        let symlink = roots.homeDirectory.appendingPathComponent("LinkToProjects")
        try fm.createSymbolicLink(at: symlink, withDestinationURL: bigFolder)

        #expect(!SpaceLensService.canSafelyTrash(roots.homeDirectory, roots: roots))
        #expect(!SpaceLensService.canSafelyTrash(roots.library, roots: roots))
        #expect(!SpaceLensService.canSafelyTrash(librarySub, roots: roots))
        #expect(!SpaceLensService.canSafelyTrash(roots.desktop, roots: roots))
        #expect(!SpaceLensService.canSafelyTrash(roots.downloads, roots: roots))
        #expect(!SpaceLensService.canSafelyTrash(symlink, roots: roots))
        #expect(!SpaceLensService.canSafelyTrash(URL(fileURLWithPath: "/Applications"), roots: roots))
        #expect(SpaceLensService.canSafelyTrash(safeFile, roots: roots))
        #expect(SpaceLensService.canSafelyTrash(bigFolder, roots: roots))

        let service = SpaceLensService()
        let snapshot = await service.scanDirectory(at: roots.homeDirectory, roots: roots)
        #expect(snapshot.entries.first?.name == "Projects")
        #expect(snapshot.entries.first?.sizeBytes ?? 0 >= 200_000)
        #expect(!snapshot.entries.contains(where: { $0.name == "LinkToProjects" }))
    }

    @Test("ExclusionStore persists v3.1 settings and timestamps")
    func exclusionStoreV31Persistence() throws {
        let suiteName = "NataCleanV31StoreTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = ExclusionStore(defaults: defaults)
        #expect(!store.loadQuitOnWindowClose())
        #expect(store.loadHealthRemindersEnabled())
        #expect(store.loadLastScanDate() == nil)
        #expect(store.loadDuplicateMinSizeFilter() == .over1MB)
        #expect(store.loadLastBoostDate() == nil)
        #expect(store.loadLastBoostFreedMemoryBytes() == 0)

        let scanDate = Date(timeIntervalSince1970: 1_760_000_000)
        let boostDate = Date(timeIntervalSince1970: 1_760_001_000)

        store.saveQuitOnWindowClose(true)
        store.saveHealthRemindersEnabled(false)
        store.saveLastScanDate(scanDate)
        store.saveDuplicateMinSizeFilter(.over50MB)
        store.saveLastBoostDate(boostDate)
        store.saveLastBoostFreedMemoryBytes(750_000_000)

        #expect(store.loadQuitOnWindowClose())
        #expect(!store.loadHealthRemindersEnabled())
        #expect(store.loadLastScanDate() == scanDate)
        #expect(store.loadDuplicateMinSizeFilter() == .over50MB)
        #expect(store.loadLastBoostDate() == boostDate)
        #expect(store.loadLastBoostFreedMemoryBytes() == 750_000_000)
    }

    @Test("ProcessRunner drains large >256KB stdout without pipe deadlock")
    func processRunnerLargeOutputNoDeadlock() {
        let res = ProcessRunner.run(
            executable: "/bin/sh",
            arguments: ["-c", "yes '0123456789abcdef0123456789abcdef' | head -n 9000"],
            timeoutSeconds: 10
        )
        #expect(res.launchError == nil)
        #expect(!res.timedOut)
        #expect(res.exitCode == 0)
        #expect(res.stdout.count > 250_000)
    }

    @Test("ProcessRunner enforces timeoutSeconds on hanging process")
    func processRunnerEnforcesTimeout() {
        let start = Date()
        let res = ProcessRunner.run(
            executable: "/bin/sleep",
            arguments: ["5"],
            timeoutSeconds: 0.4
        )
        let elapsed = Date().timeIntervalSince(start)
        #expect(res.launchError == nil)
        #expect(res.timedOut)
        #expect(elapsed < 3.0)
    }
}

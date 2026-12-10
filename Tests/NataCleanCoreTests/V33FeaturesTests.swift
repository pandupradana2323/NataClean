import Foundation
import Testing
@testable import NataCleanCore

@Suite("v3.3 Features Tests")
struct V33FeaturesTests {
    private func makeSandbox() throws -> (tempHome: URL, roots: ScanRoots) {
        let tempHome = FileManager.default.temporaryDirectory
            .appendingPathComponent("NataCleanV33Tests-\(UUID().uuidString)", isDirectory: true)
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

    @Test("Localization resolves system preferences and persists language without global mutation")
    func localizationAndPersistence() throws {
        #expect(AppLanguage.indonesian.resolved(preferredLanguages: ["en-US"]) == .indonesian)
        #expect(AppLanguage.english.resolved(preferredLanguages: ["id-ID"]) == .english)
        #expect(AppLanguage.system.resolved(preferredLanguages: ["id-ID", "en-US"]) == .indonesian)
        #expect(AppLanguage.system.resolved(preferredLanguages: ["en-US", "id-ID"]) == .english)
        #expect(AppLanguage.system.resolved(preferredLanguages: []) == .english)

        #expect(L10n.tr("Bersihkan", "Clean", language: .indonesian) == "Bersihkan")
        #expect(L10n.tr("Bersihkan", "Clean", language: .english) == "Clean")

        let suiteName = "NataCleanV33LangTest-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = ExclusionStore(defaults: defaults)
        #expect(store.loadAppLanguage() == .indonesian)
        store.saveAppLanguage(.english)
        #expect(store.loadAppLanguage() == .english)
        store.saveAppLanguage(.system)
        #expect(store.loadAppLanguage() == .system)
    }

    @Test("AI/LLM and modern dev caches scan cleanly without double-counting Playwright or allowing Xcode Archives")
    func aiAndModernDevCaches() async throws {
        let (tempHome, roots) = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: tempHome) }
        let fm = FileManager.default

        let hfModel = roots.homeDirectory.appendingPathComponent(".cache/huggingface/hub/models--openai--whisper", isDirectory: true)
        let torchCache = roots.homeDirectory.appendingPathComponent(".cache/torch/hub", isDirectory: true)
        let whisperCache = roots.homeDirectory.appendingPathComponent(".cache/whisper", isDirectory: true)
        let playwrightCache = roots.appCaches.appendingPathComponent("ms-playwright/chromium-123", isDirectory: true)
        let cargoCache = roots.homeDirectory.appendingPathComponent(".cargo/registry/cache/index", isDirectory: true)
        let archives = roots.library.appendingPathComponent("Developer/Xcode/Archives/Prod.xcarchive", isDirectory: true)

        for dir in [hfModel, torchCache, whisperCache, playwrightCache, cargoCache, archives] {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            try Data(repeating: 0xAA, count: 4096).write(to: dir.appendingPathComponent("weights.bin"))
        }

        let scanner = DiskScanner()
        let devResult = await scanner.scan(category: .developerCaches, roots: roots)
        let appCacheResult = await scanner.scan(category: .appCaches, roots: roots)

        #expect(devResult.items.contains(where: { $0.name.contains("HuggingFace Models") }))
        #expect(devResult.items.contains(where: { $0.name == "PyTorch Cache" }))
        #expect(devResult.items.contains(where: { $0.name == "Whisper Cache" }))
        #expect(devResult.items.contains(where: { $0.name == "Playwright Browsers" }))
        #expect(devResult.items.contains(where: { $0.name == "Cargo Registry Cache" }))
        #expect(!devResult.items.contains(where: { $0.displayPath.contains("Archives") }))

        // ms-playwright should not be double-counted in appCaches
        #expect(!appCacheResult.items.contains(where: { $0.name == "ms-playwright" }))

        // PathSafetyGuard validates HuggingFace model dir and rejects hf hub root itself
        let hfRoot = roots.homeDirectory.appendingPathComponent(".cache/huggingface/hub", isDirectory: true)
        #expect(isSuccess(PathSafetyGuard.validateDeletion(itemURL: hfModel, category: .developerCaches, roots: roots, excludedPaths: [])))
        #expect(errorOf(PathSafetyGuard.validateDeletion(itemURL: hfRoot, category: .developerCaches, roots: roots, excludedPaths: [])) == .rootDirectoryProtected)
        #expect(errorOf(PathSafetyGuard.validateDeletion(itemURL: archives, category: .developerCaches, roots: roots, excludedPaths: [])) == .outsideAllowedRoot)
    }

    @Test("DevArtifactsService detects dormant projects with sibling markers, skips orphan targets & recent projects, and removes safely")
    func projectArtifactsScanAndRemoval() async throws {
        let (tempHome, roots) = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: tempHome) }
        let fm = FileManager.default

        let projectsRoot = roots.homeDirectory.appendingPathComponent("Projects", isDirectory: true)
        try fm.createDirectory(at: projectsRoot, withIntermediateDirectories: true)

        // 1. Old dormant node project (> 45 days)
        let oldNodeProject = projectsRoot.appendingPathComponent("OldWebApp", isDirectory: true)
        let oldNodeModules = oldNodeProject.appendingPathComponent("node_modules", isDirectory: true)
        try fm.createDirectory(at: oldNodeModules, withIntermediateDirectories: true)
        let oldPkg = oldNodeProject.appendingPathComponent("package.json")
        try Data("{\"name\":\"old\"}".utf8).write(to: oldPkg)
        try Data(repeating: 0x11, count: 4096).write(to: oldNodeModules.appendingPathComponent("dep.js"))
        let oldDate = Calendar.current.date(byAdding: .day, value: -45, to: Date())!
        try fm.setAttributes([.modificationDate: oldDate], ofItemAtPath: oldPkg.path)
        try fm.setAttributes([.modificationDate: oldDate], ofItemAtPath: oldNodeModules.path)

        // 2. Recent Swift project (today) — should be skipped when minDormantDays = 30
        let activeSwiftProject = projectsRoot.appendingPathComponent("ActiveCLI", isDirectory: true)
        let activeBuild = activeSwiftProject.appendingPathComponent(".build", isDirectory: true)
        try fm.createDirectory(at: activeBuild, withIntermediateDirectories: true)
        try Data("// swift-tools-version: 6.0".utf8).write(to: activeSwiftProject.appendingPathComponent("Package.swift"))
        try Data(repeating: 0x22, count: 4096).write(to: activeBuild.appendingPathComponent("debug.o"))

        // 3. Orphan "target" folder WITHOUT Cargo.toml/pom.xml — must never be flagged
        let randomUserFolder = projectsRoot.appendingPathComponent("Photos", isDirectory: true)
        let orphanTarget = randomUserFolder.appendingPathComponent("target", isDirectory: true)
        try fm.createDirectory(at: orphanTarget, withIntermediateDirectories: true)
        try Data(repeating: 0x33, count: 4096).write(to: orphanTarget.appendingPathComponent("shoot.raw"))
        try fm.setAttributes([.modificationDate: oldDate], ofItemAtPath: orphanTarget.path)

        let service = DevArtifactsService()
        let dormantItems = await service.scanProjectArtifacts(
            directories: [projectsRoot],
            minDormantDays: 30,
            roots: roots,
            excludedPaths: []
        )
        #expect(dormantItems.count == 1)
        #expect(dormantItems.first?.projectName == "OldWebApp")
        #expect(dormantItems.first?.kind == .projectArtifact(.nodeModules))

        // With filter 0 (all), both OldWebApp and ActiveCLI appear, still excluding orphan "target"
        let allItems = await service.scanProjectArtifacts(
            directories: [projectsRoot],
            minDormantDays: 0,
            roots: roots,
            excludedPaths: []
        )
        #expect(allItems.count == 2)
        #expect(!allItems.contains(where: { $0.projectName == "Photos" }))

        // Validate orphan rejection by PathSafetyGuard
        #expect(errorOf(PathSafetyGuard.validateDevArtifactDeletion(
            url: orphanTarget,
            kind: .projectArtifact(.rustCargoTarget),
            allowedProjectRoots: [projectsRoot],
            roots: roots,
            excludedPaths: []
        )) == .outsideAllowedRoot)

        // Move-to-Trash failure never deletes permanently
        let itemToTrash = try #require(dormantItems.first)
        let failedTrashResult = await service.removeArtifacts(
            [itemToTrash],
            allowedProjectRoots: [projectsRoot],
            mode: .moveToTrash,
            roots: roots,
            excludedPaths: [],
            trashHandler: { _ in
                throw NSError(domain: NSCocoaErrorDomain, code: NSFileWriteNoPermissionError)
            }
        )
        #expect(failedTrashResult.cleanedCount == 0)
        #expect(failedTrashResult.failures.count == 1)
        #expect(fm.fileExists(atPath: oldNodeModules.path))

        // Permanent removal succeeds and frees bytes
        let permResult = await service.removeArtifacts(
            [itemToTrash],
            allowedProjectRoots: [projectsRoot],
            mode: .permanent,
            roots: roots,
            excludedPaths: []
        )
        #expect(permResult.cleanedCount == 1)
        #expect(permResult.freedBytes > 0)
        #expect(!fm.fileExists(atPath: oldNodeModules.path))
    }

    @Test("DevArtifactsService scans iOS Backups and parses Docker system df JSON")
    func iosBackupsAndDockerParsing() async throws {
        let (tempHome, roots) = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: tempHome) }
        let fm = FileManager.default

        let backupRoot = roots.applicationSupport.appendingPathComponent("MobileSync/Backup", isDirectory: true)
        let deviceBackup = backupRoot.appendingPathComponent("00008110-ABCDEF1234", isDirectory: true)
        try fm.createDirectory(at: deviceBackup, withIntermediateDirectories: true)
        let infoPlist: [String: Any] = [
            "Device Name": "iPhone 15 Pro",
            "Product Version": "18.2",
            "Last Backup Date": Date(timeIntervalSince1970: 1_730_000_000)
        ]
        let plistData = try PropertyListSerialization.data(fromPropertyList: infoPlist, format: .xml, options: 0)
        try plistData.write(to: deviceBackup.appendingPathComponent("Info.plist"))
        try Data(repeating: 0x55, count: 8192).write(to: deviceBackup.appendingPathComponent("Manifest.db"))

        let service = DevArtifactsService()
        let backupScan = await service.scanIOSBackups(roots: roots)
        #expect(!backupScan.permissionDenied)
        #expect(backupScan.items.count == 1)
        let firstBackup = try #require(backupScan.items.first)
        #expect(firstBackup.projectName == "iPhone 15 Pro")
        #expect(firstBackup.artifactName == "iOS 18.2")

        // Guard rejects deleting Backup root itself
        #expect(errorOf(PathSafetyGuard.validateDevArtifactDeletion(
            url: backupRoot,
            kind: .iosBackup(deviceName: "Backup", productVersion: nil),
            allowedProjectRoots: [],
            roots: roots,
            excludedPaths: []
        )) == .rootDirectoryProtected)

        let dockerJSON = """
        {"Active":"1","Reclaimable":"2.45GB (75%)","Size":"3.2GB","TotalCount":"4","Type":"Images"}
        {"Active":"0","Reclaimable":"512MB","Size":"512MB","TotalCount":"12","Type":"Build Cache"}
        """
        let rows = DevArtifactsService.parseDockerSystemDF(output: dockerJSON)
        #expect(rows.count == 2)
        #expect(rows[0].type == "Images")
        #expect(rows[0].reclaimableBytes == 2_450_000_000)
        #expect(rows[1].type == "Build Cache")
        #expect(rows[1].reclaimableBytes == 512_000_000)
    }

    @Test("MaintenanceService parses pmset sleep assertions and builds Spotlight admin command")
    func maintenanceAndSleepAssertions() {
        let samplePmset = """
        2026-12-10 00:10:46 +0700 
        Assertion status system-wide:
           PreventUserIdleSystemSleep     1
        Listed by owning process:
           pid 360(powerd): [0x0000003900018008] 01:03:08 PreventUserIdleSystemSleep named: "Powerd - Prevent sleep while display is on"
           pid 8821(caffeinate): [0x0000003900018009] 00:12:40 PreventUserIdleDisplaySleep named: "caffeinate command-line assertion"
           pid 417(WindowServer): [0x0000003c0009802e] 00:01:07 UserIsActive named: "com.apple.iohideventsystem.queue.tickle"
        No kernel assertions.
        """
        let assertions = MaintenanceService.parseSleepAssertions(output: samplePmset, currentPID: 9999)
        #expect(assertions.count == 3)

        let caffeinate = assertions.first(where: { $0.processName == "caffeinate" })
        #expect(caffeinate?.pid == 8821)
        #expect(caffeinate?.preventsSleep == true)
        #expect(caffeinate?.isProtectedSystemProcess == false)
        #expect(caffeinate?.durationText == "00:12:40")

        let powerd = assertions.first(where: { $0.processName == "powerd" })
        #expect(powerd?.isProtectedSystemProcess == true)
        #expect(powerd?.preventsSleep == true)

        let windowServer = assertions.first(where: { $0.processName == "WindowServer" })
        #expect(windowServer?.preventsSleep == false)
        #expect(windowServer?.isProtectedSystemProcess == true)

        #expect(PrivilegedSystemCleaner.buildMaintenanceShellCommand(for: .rebuildSpotlightIndex) == "/usr/bin/mdutil -E /")
        #expect(PrivilegedSystemCleaner.buildMaintenanceShellCommand(for: .rebuildLaunchServices) == nil)
        #expect(PrivilegedSystemCleaner.buildMaintenanceShellCommand(for: .flushFontCache) == nil)
    }

    @Test("UpdateCheckerService compares semantic versions and parses GitHub release JSON")
    func updateCheckerParsingAndVersionComparison() throws {
        #expect(UpdateCheckerService.compareVersions("3.2.0", "v3.3.0") == .orderedAscending)
        #expect(UpdateCheckerService.compareVersions("3.3.0", "v3.3.0") == .orderedSame)
        #expect(UpdateCheckerService.compareVersions("3.10.0", "3.3.0") == .orderedDescending)
        #expect(UpdateCheckerService.compareVersions("3.3.0-beta.1", "3.3.0") == .orderedAscending)

        let releaseJSON = """
        {
          "tag_name": "v3.4.0",
          "html_url": "https://github.com/pandupradana2323/NataClean/releases/tag/v3.4.0",
          "body": "Fitur baru v3.4.0",
          "published_at": "2026-12-20T10:00:00Z",
          "assets": [
            {
              "name": "NataClean-3.4.0-universal.dmg",
              "browser_download_url": "https://github.com/pandupradana2323/NataClean/releases/download/v3.4.0/NataClean-3.4.0-universal.dmg"
            }
          ]
        }
        """
        let parsed = try UpdateCheckerService.parseRelease(data: Data(releaseJSON.utf8), currentVersion: "3.3.0").get()
        #expect(parsed.isUpdateAvailable == true)
        #expect(parsed.currentVersion == "3.3.0")
        #expect(parsed.latestVersion == "3.4.0")
        #expect(parsed.dmgDownloadURL?.lastPathComponent == "NataClean-3.4.0-universal.dmg")
        #expect(parsed.releaseNotes == "Fitur baru v3.4.0")

        let upToDate = try UpdateCheckerService.parseRelease(data: Data(releaseJSON.utf8), currentVersion: "3.4.0").get()
        #expect(upToDate.isUpdateAvailable == false)
    }
}

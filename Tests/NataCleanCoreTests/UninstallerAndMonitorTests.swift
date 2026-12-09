import Foundation
import Testing
@testable import NataCleanCore

@Suite("Uninstaller & System Monitor Tests")
struct UninstallerAndMonitorTests {
    private func makeSandbox() throws -> (tempHome: URL, roots: ScanRoots) {
        let tempHome = FileManager.default.temporaryDirectory
            .appendingPathComponent("NataCleanUninstallerTests-\(UUID().uuidString)", isDirectory: true)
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
            roots.library.appendingPathComponent("Containers", isDirectory: true),
            roots.library.appendingPathComponent("WebKit", isDirectory: true),
            roots.library.appendingPathComponent("LaunchAgents", isDirectory: true)
        ] {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return (tempHome, roots)
    }

    private func makeMockApp(
        in appsDir: URL,
        folderName: String,
        bundleID: String,
        displayName: String,
        version: String = "1.2.3"
    ) throws -> URL {
        let fm = FileManager.default
        let appURL = appsDir.appendingPathComponent("\(folderName).app", isDirectory: true)
        let contentsDir = appURL.appendingPathComponent("Contents", isDirectory: true)
        try fm.createDirectory(at: contentsDir, withIntermediateDirectories: true)
        let plist: [String: Any] = [
            "CFBundleIdentifier": bundleID,
            "CFBundleDisplayName": displayName,
            "CFBundleShortVersionString": version
        ]
        let plistData = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try plistData.write(to: contentsDir.appendingPathComponent("Info.plist"))
        try Data(repeating: 0xAB, count: 4096).write(to: contentsDir.appendingPathComponent("binary"))
        return appURL
    }

    private func errorOf(_ result: Result<Void, SafetyError>) -> SafetyError? {
        if case .failure(let error) = result { return error }
        return nil
    }

    private func isSuccess(_ result: Result<Void, SafetyError>) -> Bool {
        if case .success = result { return true }
        return false
    }

    @Test("AppUninstallerService scans user apps with related files and excludes Apple/NataClean")
    func scanInstalledAppsAndRelatedFiles() async throws {
        let (tempHome, roots) = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: tempHome) }
        let fm = FileManager.default

        let appsDir = roots.applicationsDirs[0]
        _ = try makeMockApp(in: appsDir, folderName: "DemoApp", bundleID: "com.demo.app", displayName: "DemoApp")
        _ = try makeMockApp(in: appsDir, folderName: "NataClean", bundleID: "com.nataclean.app", displayName: "NataClean")
        _ = try makeMockApp(in: appsDir, folderName: "AppleTool", bundleID: "com.apple.tool", displayName: "AppleTool")

        // Create matching Library files for DemoApp
        let supportDir = roots.applicationSupport.appendingPathComponent("DemoApp", isDirectory: true)
        let cacheDir = roots.appCaches.appendingPathComponent("com.demo.app", isDirectory: true)
        let prefFile = roots.preferences.appendingPathComponent("com.demo.app.plist")
        let savedStateDir = roots.savedAppState.appendingPathComponent("com.demo.app.savedState", isDirectory: true)
        for dir in [supportDir, cacheDir, savedStateDir] {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            try Data(repeating: 0x01, count: 4096).write(to: dir.appendingPathComponent("data.bin"))
        }
        try Data("plist".utf8).write(to: prefFile)

        let service = AppUninstallerService()
        let apps = await service.scanInstalledApps(roots: roots)

        #expect(apps.count == 1)
        let demo = try #require(apps.first)
        #expect(demo.name == "DemoApp")
        #expect(demo.bundleIdentifier == "com.demo.app")
        #expect(demo.version == "1.2.3")
        #expect(demo.relatedFiles.count == 5)
        #expect(demo.relatedFiles.first?.kind == .appBundle)
        #expect(Set(demo.relatedFiles.map(\.kind)) == [.appBundle, .applicationSupport, .caches, .preferences, .savedState])
    }

    @Test("PathSafetyGuard protects system apps, NataClean, and symlinks in uninstaller")
    func appUninstallSafetyGuard() throws {
        let (tempHome, roots) = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: tempHome) }
        let fm = FileManager.default

        let appsDir = roots.applicationsDirs[0]
        let demoApp = try makeMockApp(in: appsDir, folderName: "DemoApp", bundleID: "com.demo.app", displayName: "DemoApp")
        let nataApp = try makeMockApp(in: appsDir, folderName: "NataClean", bundleID: "com.nataclean.app", displayName: "NataClean")
        let prefFile = roots.preferences.appendingPathComponent("com.demo.app.plist")
        try Data("plist".utf8).write(to: prefFile)

        let appSymlink = appsDir.appendingPathComponent("LinkApp.app")
        try fm.createSymbolicLink(at: appSymlink, withDestinationURL: demoApp)

        let safariURL = URL(fileURLWithPath: "/System/Applications/Safari.app")

        #expect(isSuccess(PathSafetyGuard.validateAppUninstallFile(url: demoApp, kind: .appBundle, roots: roots)))
        #expect(isSuccess(PathSafetyGuard.validateAppUninstallFile(url: prefFile, kind: .preferences, roots: roots)))
        #expect(errorOf(PathSafetyGuard.validateAppUninstallFile(url: safariURL, kind: .appBundle, roots: roots)) == .protectedAppBundle)
        #expect(errorOf(PathSafetyGuard.validateAppUninstallFile(url: nataApp, kind: .appBundle, roots: roots)) == .protectedAppBundle)
        #expect(errorOf(PathSafetyGuard.validateAppUninstallFile(url: appSymlink, kind: .appBundle, roots: roots)) == .symlinkRejected)
        #expect(errorOf(PathSafetyGuard.validateAppUninstallFile(url: roots.appCaches, kind: .caches, roots: roots)) == .rootDirectoryProtected)
    }

    @Test("AppUninstallerService supports Reset-only and Full Uninstall in sandbox")
    func resetAndFullUninstall() async throws {
        let (tempHome, roots) = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: tempHome) }
        let fm = FileManager.default

        let appsDir = roots.applicationsDirs[0]
        let demoAppURL = try makeMockApp(in: appsDir, folderName: "DemoApp", bundleID: "com.demo.app", displayName: "DemoApp")
        let cacheDir = roots.appCaches.appendingPathComponent("com.demo.app", isDirectory: true)
        try fm.createDirectory(at: cacheDir, withIntermediateDirectories: true)
        try Data(repeating: 0x02, count: 4096).write(to: cacheDir.appendingPathComponent("cache.db"))

        let service = AppUninstallerService()
        let apps = await service.scanInstalledApps(roots: roots)
        let demo = try #require(apps.first)

        // Reset only: remove cache, keep .app
        let dataFiles = demo.relatedFiles.filter { $0.kind != .appBundle }
        let resetResult = await service.uninstall(app: demo, selectedFiles: dataFiles, mode: .permanent, roots: roots)
        #expect(resetResult.cleanedCount == 1)
        #expect(fm.fileExists(atPath: demoAppURL.path))
        #expect(!fm.fileExists(atPath: cacheDir.path))

        // Full uninstall: remove .app
        let bundleFiles = demo.relatedFiles.filter { $0.kind == .appBundle }
        let fullResult = await service.uninstall(app: demo, selectedFiles: bundleFiles, mode: .permanent, roots: roots)
        #expect(fullResult.cleanedCount == 1)
        #expect(!fm.fileExists(atPath: demoAppURL.path))
    }

    @Test("SystemMonitorService parses connected Bluetooth devices, battery, networkQuality JSON, and health")
    func systemMonitorParsersAndHealth() throws {
        let devicesPlist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <array>
            <dict>
                <key>BatteryPercent</key>
                <integer>100</integer>
                <key>DeviceAddress</key>
                <string>f8-73-df-bf-c0-d4</string>
                <key>Product</key>
                <string>Magic Mouse mymac</string>
                <key>Transport</key>
                <string>Bluetooth</string>
            </dict>
            <dict>
                <key>BatteryPercent</key>
                <integer>87</integer>
                <key>DeviceAddress</key>
                <string>1c-1d-d3-79-cf-6e</string>
                <key>Product</key>
                <string>mymac’s Magic Keyboard</string>
                <key>Transport</key>
                <string>Bluetooth</string>
            </dict>
        </array>
        </plist>
        """
        let devices = SystemMonitorService.parseConnectedDevices(plistData: Data(devicesPlist.utf8))
        #expect(devices.count == 2)
        #expect(devices.contains(where: { $0.name == "Magic Mouse mymac" && $0.batteryPercent == 100 }))
        #expect(devices.contains(where: { $0.name == "mymac’s Magic Keyboard" && $0.batteryPercent == 87 }))

        let batteryPlist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <array>
            <dict>
                <key>CurrentCapacity</key>
                <integer>70</integer>
                <key>MaxCapacity</key>
                <integer>100</integer>
                <key>IsCharging</key>
                <true/>
                <key>ExternalConnected</key>
                <true/>
                <key>CycleCount</key>
                <integer>213</integer>
                <key>AppleRawMaxCapacity</key>
                <integer>3945</integer>
                <key>DesignCapacity</key>
                <integer>4563</integer>
            </dict>
        </array>
        </plist>
        """
        let battery = SystemMonitorService.parseBatteryInfo(plistData: Data(batteryPlist.utf8))
        #expect(battery.isPresent)
        #expect(battery.percent == 70)
        #expect(battery.isCharging)
        #expect(battery.cycleCount == 213)
        #expect(battery.healthPercent == 86)

        let nqJSON = """
        {"dl_throughput": 125000000, "ul_throughput": 42500000, "responsiveness": 850}
        """
        let speed = try #require(SystemMonitorService.parseNetworkQualityJSON(data: Data(nqJSON.utf8)))
        #expect(speed.downloadMbps == 125.0)
        #expect(speed.uploadMbps == 42.5)
        #expect(speed.responsivenessRPM == 850)

        let goodDisk = DiskSpaceInfo(totalBytes: 500_000_000_000, availableBytes: 120_000_000_000, usedBytes: 380_000_000_000, usedFraction: 0.76)
        let goodMem = MemoryMetrics(totalBytes: 16_000_000_000, usedBytes: 8_000_000_000, freeBytes: 8_000_000_000, pressurePercent: 50)
        let goodCPU = CPUMetrics(loadPercent: 25, thermalLevel: .nominal, coreCount: 8)
        #expect(SystemMonitorService.computeHealthStatus(disk: goodDisk, memory: goodMem, cpu: goodCPU, battery: battery) == .good)

        let attentionDisk = DiskSpaceInfo(totalBytes: 500_000_000_000, availableBytes: 20_000_000_000, usedBytes: 480_000_000_000, usedFraction: 0.96 * 0.9)
        #expect(SystemMonitorService.computeHealthStatus(disk: attentionDisk, memory: goodMem, cpu: goodCPU, battery: battery) == .attention)

        let criticalMem = MemoryMetrics(totalBytes: 16_000_000_000, usedBytes: 15_000_000_000, freeBytes: 1_000_000_000, pressurePercent: 94)
        #expect(SystemMonitorService.computeHealthStatus(disk: goodDisk, memory: criticalMem, cpu: goodCPU, battery: battery) == .critical)
    }
}

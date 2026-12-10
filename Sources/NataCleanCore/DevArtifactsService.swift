import Foundation

public enum DormantAgeFilter: Int, CaseIterable, Identifiable, Codable, Sendable {
    case all = 0
    case olderThan30Days = 30
    case olderThan90Days = 90

    public var id: Int { rawValue }

    public var title: String {
        switch self {
        case .all:
            return L10n.tr("Semua", "All")
        case .olderThan30Days:
            return L10n.tr("> 30 hari", "> 30 days")
        case .olderThan90Days:
            return L10n.tr("> 90 hari", "> 90 days")
        }
    }
}

public enum ProjectArtifactKind: String, CaseIterable, Codable, Sendable {
    case nodeModules
    case pythonVenv
    case rustCargoTarget
    case swiftBuild
    case nextBuild
    case nuxtBuild
    case cocoaPods

    public var directoryNames: [String] {
        switch self {
        case .nodeModules: return ["node_modules"]
        case .pythonVenv: return [".venv", "venv"]
        case .rustCargoTarget: return ["target"]
        case .swiftBuild: return [".build"]
        case .nextBuild: return [".next"]
        case .nuxtBuild: return [".nuxt"]
        case .cocoaPods: return ["Pods"]
        }
    }

    public var siblingMarkers: [String] {
        switch self {
        case .nodeModules: return ["package.json"]
        case .pythonVenv: return ["pyproject.toml", "requirements.txt", "setup.py", "Pipfile"]
        case .rustCargoTarget: return ["Cargo.toml", "pom.xml"]
        case .swiftBuild: return ["Package.swift"]
        case .nextBuild: return ["package.json"]
        case .nuxtBuild: return ["package.json"]
        case .cocoaPods: return ["Podfile"]
        }
    }

    public var displayTitle: String {
        switch self {
        case .nodeModules: return "node_modules"
        case .pythonVenv: return "Python venv"
        case .rustCargoTarget: return "target (Rust/Maven)"
        case .swiftBuild: return ".build (SwiftPM)"
        case .nextBuild: return ".next"
        case .nuxtBuild: return ".nuxt"
        case .cocoaPods: return "CocoaPods (Pods)"
        }
    }

    public static func match(
        directoryName: String,
        inParent parentURL: URL,
        fileManager fm: FileManager = FileManager()
    ) -> ProjectArtifactKind? {
        for kind in Self.allCases where kind.directoryNames.contains(directoryName) {
            for marker in kind.siblingMarkers {
                let markerURL = parentURL.appendingPathComponent(marker)
                if fm.fileExists(atPath: markerURL.path) {
                    return kind
                }
            }
        }
        return nil
    }
}

public enum DevArtifactKind: Hashable, Sendable {
    case projectArtifact(ProjectArtifactKind)
    case iosBackup(deviceName: String, productVersion: String?)
}

public struct DevArtifactItem: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let url: URL
    public let projectName: String
    public let artifactName: String
    public let displayPath: String
    public let kind: DevArtifactKind
    public let sizeBytes: Int64
    public let lastActivityDate: Date?

    public init(
        id: UUID = UUID(),
        url: URL,
        projectName: String,
        artifactName: String,
        displayPath: String,
        kind: DevArtifactKind,
        sizeBytes: Int64,
        lastActivityDate: Date?
    ) {
        self.id = id
        self.url = url
        self.projectName = projectName
        self.artifactName = artifactName
        self.displayPath = displayPath
        self.kind = kind
        self.sizeBytes = sizeBytes
        self.lastActivityDate = lastActivityDate
    }
}

public struct IOSBackupScanResult: Sendable {
    public let items: [DevArtifactItem]
    public let permissionDenied: Bool
    public let errorMessage: String?

    public init(items: [DevArtifactItem], permissionDenied: Bool = false, errorMessage: String? = nil) {
        self.items = items
        self.permissionDenied = permissionDenied
        self.errorMessage = errorMessage
    }
}

public struct DockerReclaimableRow: Identifiable, Hashable, Sendable {
    public let id: String
    public let type: String
    public let totalCount: String
    public let activeCount: String
    public let sizeText: String
    public let reclaimableText: String
    public let reclaimableBytes: Int64

    public init(
        type: String,
        totalCount: String,
        activeCount: String,
        sizeText: String,
        reclaimableText: String,
        reclaimableBytes: Int64
    ) {
        self.id = type
        self.type = type
        self.totalCount = totalCount
        self.activeCount = activeCount
        self.sizeText = sizeText
        self.reclaimableText = reclaimableText
        self.reclaimableBytes = reclaimableBytes
    }
}

public struct DockerDiskStatus: Sendable {
    public let isInstalled: Bool
    public let isDaemonRunning: Bool
    public let executablePath: String?
    public let rows: [DockerReclaimableRow]
    public let errorMessage: String?

    public init(
        isInstalled: Bool,
        isDaemonRunning: Bool,
        executablePath: String?,
        rows: [DockerReclaimableRow],
        errorMessage: String? = nil
    ) {
        self.isInstalled = isInstalled
        self.isDaemonRunning = isDaemonRunning
        self.executablePath = executablePath
        self.rows = rows
        self.errorMessage = errorMessage
    }

    public var totalReclaimableBytes: Int64 {
        rows.reduce(Int64(0)) { $0 + $1.reclaimableBytes }
    }
}

public enum DockerPruneKind: String, CaseIterable, Identifiable, Sendable {
    case buildCache
    case danglingImages

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .buildCache:
            return L10n.tr("Prune Build Cache", "Prune Build Cache")
        case .danglingImages:
            return L10n.tr("Prune Dangling Images", "Prune Dangling Images")
        }
    }

    public var arguments: [String] {
        switch self {
        case .buildCache:
            return ["builder", "prune", "-f"]
        case .danglingImages:
            return ["image", "prune", "-f"]
        }
    }
}

public struct DevArtifactsService: Sendable {
    public init() {}

    private static let allowedHiddenArtifactNames: Set<String> = [
        ".venv", ".build", ".next", ".nuxt"
    ]

    public static func defaultProjectRoots(
        roots: ScanRoots = .live,
        fileManager fm: FileManager = FileManager()
    ) -> [URL] {
        let candidateNames = ["Developer", "Projects", "Code", "Workspace", "Documents", "Desktop"]
        var result: [URL] = []
        for name in candidateNames {
            let dir = roots.homeDirectory.appendingPathComponent(name, isDirectory: true)
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: dir.path, isDirectory: &isDir), isDir.boolValue, !PathSafetyGuard.isSymbolicLink(dir) {
                result.append(dir)
            }
        }
        return result
    }

    public func scanProjectArtifacts(
        directories: [URL],
        minDormantDays: Int,
        roots: ScanRoots = .live,
        excludedPaths: Set<String> = [],
        maxDepth: Int = 6,
        onProgress: @escaping @Sendable (String) -> Void = { _ in }
    ) async -> [DevArtifactItem] {
        await Task.detached(priority: .userInitiated) {
            Self.scanProjectArtifactsSync(
                directories: directories,
                minDormantDays: minDormantDays,
                roots: roots,
                excludedPaths: excludedPaths,
                maxDepth: maxDepth,
                onProgress: onProgress
            )
        }.value
    }

    private static func scanProjectArtifactsSync(
        directories: [URL],
        minDormantDays: Int,
        roots: ScanRoots,
        excludedPaths: Set<String>,
        maxDepth: Int,
        onProgress: @Sendable (String) -> Void
    ) -> [DevArtifactItem] {
        let fm = FileManager()
        var items: [DevArtifactItem] = []
        var seenCanonicalPaths: Set<String> = []
        let cutoffDate: Date? = minDormantDays > 0
            ? Calendar.current.date(byAdding: .day, value: -minDormantDays, to: Date())
            : nil

        let keys: [URLResourceKey] = [
            .isDirectoryKey,
            .isPackageKey,
            .isSymbolicLinkKey,
            .contentModificationDateKey
        ]

        for rootDir in directories {
            if Task.isCancelled { break }
            guard fm.fileExists(atPath: rootDir.path) else { continue }
            guard !PathSafetyGuard.isSymbolicLink(rootDir) else { continue }
            guard !PathSafetyGuard.isExcluded(url: rootDir, excludedPaths: excludedPaths) else { continue }

            onProgress(L10n.tr(
                "Memindai proyek di \(roots.displayPath(for: rootDir))...",
                "Scanning projects in \(roots.displayPath(for: rootDir))..."
            ))

            let rootDepth = rootDir.standardizedFileURL.pathComponents.count
            guard let enumerator = fm.enumerator(
                at: rootDir,
                includingPropertiesForKeys: keys,
                options: [.skipsPackageDescendants],
                errorHandler: { _, _ in true }
            ) else {
                continue
            }

            for case let url as URL in enumerator {
                if Task.isCancelled { break }

                let name = url.lastPathComponent
                if name == ".git" || name == ".Trash" {
                    enumerator.skipDescendants()
                    continue
                }

                if name.hasPrefix(".") && !Self.allowedHiddenArtifactNames.contains(name) {
                    enumerator.skipDescendants()
                    continue
                }

                if PathSafetyGuard.isSymbolicLink(url) {
                    enumerator.skipDescendants()
                    continue
                }

                if PathSafetyGuard.isExcluded(url: url, excludedPaths: excludedPaths) {
                    enumerator.skipDescendants()
                    continue
                }

                guard let values = try? url.resourceValues(forKeys: Set(keys)) else { continue }
                if values.isPackage == true {
                    enumerator.skipDescendants()
                    continue
                }
                guard values.isDirectory == true else { continue }

                let depth = url.standardizedFileURL.pathComponents.count - rootDepth
                if depth > maxDepth {
                    enumerator.skipDescendants()
                    continue
                }

                let parentURL = url.deletingLastPathComponent()
                if let artifactKind = ProjectArtifactKind.match(directoryName: name, inParent: parentURL, fileManager: fm) {
                    enumerator.skipDescendants()

                    let canonical = PathSafetyGuard.canonicalParentAndLeaf(url)
                    guard !seenCanonicalPaths.contains(canonical) else { continue }

                    let size = DiskScanner.computeSize(of: url, isDirectory: true, cachedValues: values, fileManager: fm)
                    guard size > 0 else { continue }

                    let activityDate = Self.computeProjectActivityDate(
                        artifactURL: url,
                        artifactModified: values.contentModificationDate,
                        parentURL: parentURL,
                        markers: artifactKind.siblingMarkers,
                        fileManager: fm
                    )

                    if let cutoffDate, let activityDate, activityDate > cutoffDate {
                        continue
                    }

                    seenCanonicalPaths.insert(canonical)
                    items.append(
                        DevArtifactItem(
                            url: url,
                            projectName: parentURL.lastPathComponent,
                            artifactName: artifactKind.displayTitle,
                            displayPath: roots.displayPath(for: url),
                            kind: .projectArtifact(artifactKind),
                            sizeBytes: size,
                            lastActivityDate: activityDate
                        )
                    )
                }
            }
        }

        items.sort { $0.sizeBytes > $1.sizeBytes }
        return items
    }

    public func scanIOSBackups(
        roots: ScanRoots = .live,
        excludedPaths: Set<String> = []
    ) async -> IOSBackupScanResult {
        await Task.detached(priority: .userInitiated) {
            let fm = FileManager()
            let backupRoot = roots.applicationSupport.appendingPathComponent("MobileSync/Backup", isDirectory: true)
            guard fm.fileExists(atPath: backupRoot.path) else {
                return IOSBackupScanResult(items: [])
            }

            let keys: [URLResourceKey] = [
                .isDirectoryKey,
                .isSymbolicLinkKey,
                .contentModificationDateKey
            ]
            let entries: [URL]
            do {
                entries = try fm.contentsOfDirectory(
                    at: backupRoot,
                    includingPropertiesForKeys: keys,
                    options: [.skipsHiddenFiles]
                )
            } catch let error as NSError {
                let denied = DiskSpaceService.isPermissionError(error)
                return IOSBackupScanResult(
                    items: [],
                    permissionDenied: denied,
                    errorMessage: denied
                        ? L10n.tr(
                            "Izin Full Disk Access diperlukan untuk membaca backup iOS di ~/Library/Application Support/MobileSync/Backup.",
                            "Full Disk Access is required to read iOS backups in ~/Library/Application Support/MobileSync/Backup."
                        )
                        : error.localizedDescription
                )
            }

            var items: [DevArtifactItem] = []
            for entry in entries {
                if Task.isCancelled { break }
                guard !PathSafetyGuard.isSymbolicLink(entry) else { continue }
                guard !PathSafetyGuard.isExcluded(url: entry, excludedPaths: excludedPaths) else { continue }

                let values = try? entry.resourceValues(forKeys: Set(keys))
                guard values?.isDirectory == true else { continue }

                let size = DiskScanner.computeSize(of: entry, isDirectory: true, cachedValues: values, fileManager: fm)
                guard size > 0 else { continue }

                var deviceName = entry.lastPathComponent
                var productVersion: String?
                var backupDate = values?.contentModificationDate

                let infoPlistURL = entry.appendingPathComponent("Info.plist")
                if let data = try? Data(contentsOf: infoPlistURL),
                   let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] {
                    if let name = plist["Device Name"] as? String, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        deviceName = name
                    }
                    if let version = plist["Product Version"] as? String, !version.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        productVersion = version
                    }
                    if let lastDate = plist["Last Backup Date"] as? Date {
                        backupDate = lastDate
                    }
                }

                let subtitle = productVersion.map { "iOS \($0)" } ?? "iOS/iPadOS Backup"
                items.append(
                    DevArtifactItem(
                        url: entry,
                        projectName: deviceName,
                        artifactName: subtitle,
                        displayPath: roots.displayPath(for: entry),
                        kind: .iosBackup(deviceName: deviceName, productVersion: productVersion),
                        sizeBytes: size,
                        lastActivityDate: backupDate
                    )
                )
            }

            items.sort { $0.sizeBytes > $1.sizeBytes }
            return IOSBackupScanResult(items: items)
        }.value
    }

    public func removeArtifacts(
        _ items: [DevArtifactItem],
        allowedProjectRoots: [URL],
        mode: DeletionMode,
        roots: ScanRoots = .live,
        excludedPaths: Set<String> = [],
        trashHandler: (@Sendable (URL) throws -> Void)? = nil,
        onProgress: @escaping @Sendable (Int, Int, String) -> Void = { _, _, _ in }
    ) async -> CleanResult {
        await Task.detached(priority: .userInitiated) {
            let fm = FileManager()
            var cleanedCount = 0
            var freedBytes: Int64 = 0
            var trashedBytes: Int64 = 0
            var failures: [CleanItemFailure] = []
            let total = items.count

            for (index, item) in items.enumerated() {
                if Task.isCancelled { break }
                onProgress(index + 1, total, "\(item.projectName)/\(item.url.lastPathComponent)")

                let validation = PathSafetyGuard.validateDevArtifactDeletion(
                    url: item.url,
                    kind: item.kind,
                    allowedProjectRoots: allowedProjectRoots,
                    roots: roots,
                    excludedPaths: excludedPaths
                )
                if case .failure(let safetyError) = validation {
                    failures.append(
                        CleanItemFailure(
                            itemName: "\(item.projectName) — \(item.artifactName)",
                            path: item.displayPath,
                            reason: safetyError.localizedDescription
                        )
                    )
                    continue
                }

                do {
                    if mode == .permanent {
                        try fm.removeItem(at: item.url)
                        freedBytes += max(0, item.sizeBytes)
                    } else {
                        if let trashHandler {
                            try trashHandler(item.url)
                        } else {
                            try fm.trashItem(at: item.url, resultingItemURL: nil)
                        }
                        trashedBytes += max(0, item.sizeBytes)
                    }
                    cleanedCount += 1
                } catch {
                    failures.append(
                        CleanItemFailure(
                            itemName: "\(item.projectName) — \(item.artifactName)",
                            path: item.displayPath,
                            reason: error.localizedDescription
                        )
                    )
                }
            }

            return CleanResult(
                cleanedCount: cleanedCount,
                freedBytes: freedBytes,
                trashedBytes: trashedBytes,
                mode: mode,
                failures: failures,
                timestamp: Date()
            )
        }.value
    }

    // MARK: - Docker / OrbStack

    public static func resolveDockerExecutable(roots: ScanRoots = .live, fileManager fm: FileManager = FileManager()) -> String? {
        let candidates = [
            "/opt/homebrew/bin/docker",
            "/usr/local/bin/docker",
            roots.homeDirectory.appendingPathComponent(".orbstack/bin/docker").path,
            "/Applications/Docker.app/Contents/Resources/bin/docker"
        ]
        return candidates.first { fm.isExecutableFile(atPath: $0) }
    }

    public func checkDockerDiskUsage(dockerExecutable: String? = nil) async -> DockerDiskStatus {
        await Task.detached(priority: .userInitiated) {
            guard let executable = dockerExecutable ?? Self.resolveDockerExecutable() else {
                return DockerDiskStatus(
                    isInstalled: false,
                    isDaemonRunning: false,
                    executablePath: nil,
                    rows: [],
                    errorMessage: L10n.tr(
                        "Docker CLI atau OrbStack tidak ditemukan di Mac ini.",
                        "Docker CLI or OrbStack was not found on this Mac."
                    )
                )
            }

            let res = ProcessRunner.run(
                executable: executable,
                arguments: ["system", "df", "--format", "{{json .}}"],
                timeoutSeconds: 8
            )
            if let launchError = res.launchError {
                return DockerDiskStatus(
                    isInstalled: true,
                    isDaemonRunning: false,
                    executablePath: executable,
                    rows: [],
                    errorMessage: launchError.localizedDescription
                )
            }
            if res.timedOut {
                return DockerDiskStatus(
                    isInstalled: true,
                    isDaemonRunning: false,
                    executablePath: executable,
                    rows: [],
                    errorMessage: L10n.tr("Perintah Docker melebihi batas waktu.", "Docker command timed out.")
                )
            }

            let stdout = String(data: res.stdout, encoding: .utf8) ?? ""
            let stderr = String(data: res.stderr, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

            if res.exitCode != 0 {
                return DockerDiskStatus(
                    isInstalled: true,
                    isDaemonRunning: false,
                    executablePath: executable,
                    rows: [],
                    errorMessage: stderr.isEmpty
                        ? L10n.tr("Daemon Docker sedang tidak aktif.", "Docker daemon is not running.")
                        : stderr
                )
            }

            let rows = Self.parseDockerSystemDF(output: stdout)
            return DockerDiskStatus(
                isInstalled: true,
                isDaemonRunning: true,
                executablePath: executable,
                rows: rows
            )
        }.value
    }

    public func pruneDocker(_ kind: DockerPruneKind, dockerExecutable: String? = nil) async -> Result<String, Error> {
        await Task.detached(priority: .userInitiated) {
            guard let executable = dockerExecutable ?? Self.resolveDockerExecutable() else {
                return .failure(
                    NSError(
                        domain: "DevArtifactsService",
                        code: 1,
                        userInfo: [NSLocalizedDescriptionKey: L10n.tr("Docker tidak ditemukan.", "Docker not found.")]
                    )
                )
            }

            let res = ProcessRunner.run(
                executable: executable,
                arguments: kind.arguments,
                timeoutSeconds: 60
            )
            if let launchError = res.launchError {
                return .failure(launchError)
            }
            if res.timedOut {
                return .failure(
                    NSError(
                        domain: "DevArtifactsService",
                        code: -1,
                        userInfo: [NSLocalizedDescriptionKey: L10n.tr("Prune Docker melebihi batas waktu.", "Docker prune timed out.")]
                    )
                )
            }
            let stdout = String(data: res.stdout, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let stderr = String(data: res.stderr, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if res.exitCode == 0 {
                return .success(stdout.isEmpty ? L10n.tr("Pembersihan Docker selesai.", "Docker cleanup completed.") : stdout)
            }
            return .failure(
                NSError(
                    domain: "DevArtifactsService",
                    code: Int(res.exitCode),
                    userInfo: [NSLocalizedDescriptionKey: stderr.isEmpty ? L10n.tr("Gagal menjalankan docker prune.", "Failed to run docker prune.") : stderr]
                )
            )
        }.value
    }

    private struct RawDockerDFLine: Decodable {
        let type: String
        let totalCount: String?
        let active: String?
        let size: String?
        let reclaimable: String?

        private enum CodingKeys: String, CodingKey {
            case type = "Type"
            case totalCount = "TotalCount"
            case active = "Active"
            case size = "Size"
            case reclaimable = "Reclaimable"
        }
    }

    public static func parseDockerSystemDF(output: String) -> [DockerReclaimableRow] {
        let decoder = JSONDecoder()
        var rows: [DockerReclaimableRow] = []

        for rawLine in output.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty, let data = line.data(using: .utf8) else { continue }
            guard let decoded = try? decoder.decode(RawDockerDFLine.self, from: data) else { continue }

            let reclaimableText = decoded.reclaimable ?? "0B"
            rows.append(
                DockerReclaimableRow(
                    type: decoded.type,
                    totalCount: decoded.totalCount ?? "0",
                    activeCount: decoded.active ?? "0",
                    sizeText: decoded.size ?? "0B",
                    reclaimableText: reclaimableText,
                    reclaimableBytes: parseDockerSizeBytes(reclaimableText)
                )
            )
        }

        return rows
    }

    public static func parseDockerSizeBytes(_ text: String) -> Int64 {
        let token = text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: " ")
            .first ?? ""
        guard !token.isEmpty else { return 0 }

        var numberPart = ""
        var unitPart = ""
        for ch in token {
            if (ch >= "0" && ch <= "9") || ch == "." {
                if unitPart.isEmpty {
                    numberPart.append(ch)
                }
            } else {
                unitPart.append(ch)
            }
        }

        guard let value = Double(numberPart), value > 0 else { return 0 }
        let unit = unitPart.lowercased()
        let multiplier: Double
        switch unit {
        case "b":
            multiplier = 1
        case "kb", "kib":
            multiplier = unit == "kib" ? 1_024 : 1_000
        case "mb", "mib":
            multiplier = unit == "mib" ? 1_048_576 : 1_000_000
        case "gb", "gib":
            multiplier = unit == "gib" ? 1_073_741_824 : 1_000_000_000
        case "tb", "tib":
            multiplier = unit == "tib" ? 1_099_511_627_776 : 1_000_000_000_000
        default:
            multiplier = 1
        }
        return Int64(value * multiplier)
    }

    private static func computeProjectActivityDate(
        artifactURL: URL,
        artifactModified: Date?,
        parentURL: URL,
        markers: [String],
        fileManager fm: FileManager
    ) -> Date? {
        var latest = artifactModified
        for marker in markers {
            let markerURL = parentURL.appendingPathComponent(marker)
            guard fm.fileExists(atPath: markerURL.path),
                  let values = try? markerURL.resourceValues(forKeys: [.contentModificationDateKey]),
                  let markerDate = values.contentModificationDate else {
                continue
            }
            if let current = latest {
                if markerDate > current {
                    latest = markerDate
                }
            } else {
                latest = markerDate
            }
        }
        return latest
    }
}

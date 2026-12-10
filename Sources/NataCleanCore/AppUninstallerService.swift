import Foundation

public struct AppRelatedFile: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let url: URL
    public let name: String
    public let displayPath: String
    public let kind: RelatedFileKind
    public let sizeBytes: Int64

    public init(
        id: UUID = UUID(),
        url: URL,
        name: String,
        displayPath: String,
        kind: RelatedFileKind,
        sizeBytes: Int64
    ) {
        self.id = id
        self.url = url
        self.name = name
        self.displayPath = displayPath
        self.kind = kind
        self.sizeBytes = sizeBytes
    }
}

public struct InstalledApp: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let name: String
    public let bundleIdentifier: String?
    public let version: String?
    public let bundleURL: URL
    public let bundleSizeBytes: Int64
    public let modifiedDate: Date?
    public let relatedFiles: [AppRelatedFile]
    public let totalSizeBytes: Int64

    public init(
        id: UUID = UUID(),
        name: String,
        bundleIdentifier: String?,
        version: String?,
        bundleURL: URL,
        bundleSizeBytes: Int64,
        modifiedDate: Date?,
        relatedFiles: [AppRelatedFile],
        totalSizeBytes: Int64
    ) {
        self.id = id
        self.name = name
        self.bundleIdentifier = bundleIdentifier
        self.version = version
        self.bundleURL = bundleURL
        self.bundleSizeBytes = bundleSizeBytes
        self.modifiedDate = modifiedDate
        self.relatedFiles = relatedFiles
        self.totalSizeBytes = totalSizeBytes
    }
}

public struct AppUninstallerService: Sendable {
    public typealias PrivilegedHandler = @Sendable ([URL], ScanRoots, Set<String>) async -> Result<Void, Error>

    private let trashHandler: (@Sendable (URL) throws -> Void)?
    private let privilegedTrashHandler: PrivilegedHandler?
    private let privilegedRemoveHandler: PrivilegedHandler?

    public init(
        trashHandler: (@Sendable (URL) throws -> Void)? = nil,
        privilegedTrashHandler: PrivilegedHandler? = nil,
        privilegedRemoveHandler: PrivilegedHandler? = nil
    ) {
        self.trashHandler = trashHandler
        self.privilegedTrashHandler = privilegedTrashHandler
        self.privilegedRemoveHandler = privilegedRemoveHandler
    }

    public func scanInstalledApps(roots: ScanRoots = .live) async -> [InstalledApp] {
        await Task.detached(priority: .userInitiated) {
            let fm = FileManager()
            var apps: [InstalledApp] = []
            var seenCanonicalBundles: Set<String> = []

            let removableAppDirs = roots.applicationsDirs.filter {
                !PathSafetyGuard.canonicalPath($0).hasPrefix("/System")
            }

            for dir in removableAppDirs {
                if Task.isCancelled { break }
                guard fm.fileExists(atPath: dir.path),
                      let entries = try? fm.contentsOfDirectory(
                          at: dir,
                          includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey, .contentModificationDateKey],
                          options: [.skipsHiddenFiles]
                      ) else {
                    continue
                }

                for entry in entries {
                    if Task.isCancelled { break }
                    guard entry.pathExtension.lowercased() == "app" else { continue }
                    guard !PathSafetyGuard.isSymbolicLink(entry) else { continue }
                    let canonical = PathSafetyGuard.canonicalParentAndLeaf(entry)
                    guard !seenCanonicalBundles.contains(canonical) else { continue }

                    let fallbackName = entry.deletingPathExtension().lastPathComponent
                    if fallbackName.lowercased() == "nataclean" { continue }

                    let plist = Self.readInfoPlist(for: entry)
                    let bundleID = (plist?["CFBundleIdentifier"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                    if let bundleID {
                        let lowerID = bundleID.lowercased()
                        if lowerID.hasPrefix("com.apple.") || lowerID == "com.nataclean.app" {
                            continue
                        }
                    }

                    seenCanonicalBundles.insert(canonical)

                    let displayName = (plist?["CFBundleDisplayName"] as? String)
                        ?? (plist?["CFBundleName"] as? String)
                        ?? fallbackName
                    let version = plist?["CFBundleShortVersionString"] as? String
                    let values = try? entry.resourceValues(forKeys: [.contentModificationDateKey])
                    let bundleSize = DiskScanner.computeSize(of: entry, isDirectory: true, cachedValues: values, fileManager: fm)

                    let bundleEntry = AppRelatedFile(
                        url: entry,
                        name: entry.lastPathComponent,
                        displayPath: roots.displayPath(for: entry),
                        kind: .appBundle,
                        sizeBytes: bundleSize
                    )

                    let supportFiles = Self.findRelatedFilesForApp(
                        appName: displayName,
                        bundleFileName: fallbackName,
                        bundleID: bundleID,
                        roots: roots,
                        fileManager: fm
                    )

                    let allFiles = [bundleEntry] + supportFiles
                    let totalSize = allFiles.reduce(Int64(0)) { $0 + $1.sizeBytes }

                    apps.append(
                        InstalledApp(
                            name: displayName,
                            bundleIdentifier: bundleID,
                            version: version,
                            bundleURL: entry,
                            bundleSizeBytes: bundleSize,
                            modifiedDate: values?.contentModificationDate,
                            relatedFiles: allFiles,
                            totalSizeBytes: totalSize
                        )
                    )
                }
            }

            apps.sort { $0.totalSizeBytes > $1.totalSizeBytes }
            return apps
        }.value
    }

    public func uninstall(
        app: InstalledApp,
        selectedFiles: [AppRelatedFile],
        mode: DeletionMode,
        roots: ScanRoots = .live,
        excludedPaths: Set<String> = [],
        onProgress: @escaping @Sendable (Int, Int, String) -> Void = { _, _, _ in }
    ) async -> CleanResult {
        let customTrashHandler = self.trashHandler
        let customPrivTrashHandler = self.privilegedTrashHandler
        let customPrivRemoveHandler = self.privilegedRemoveHandler
        return await Task.detached(priority: .userInitiated) {
            let fm = FileManager()
            var cleanedCount = 0
            var freedBytes: Int64 = 0
            var trashedBytes: Int64 = 0
            var failures: [CleanItemFailure] = []
            var privilegedTrashFallbackFiles: [AppRelatedFile] = []
            var privilegedRemoveFallbackFiles: [AppRelatedFile] = []
            let total = selectedFiles.count

            for (index, file) in selectedFiles.enumerated() {
                if Task.isCancelled { break }
                onProgress(index + 1, total, file.name)

                let validation = PathSafetyGuard.validateAppUninstallFile(
                    url: file.url,
                    kind: file.kind,
                    roots: roots,
                    excludedPaths: excludedPaths
                )
                if case .failure(let safetyError) = validation {
                    failures.append(
                        CleanItemFailure(
                            itemName: file.name,
                            path: file.displayPath,
                            reason: safetyError.localizedDescription
                        )
                    )
                    continue
                }

                do {
                    if mode == .permanent {
                        try fm.removeItem(at: file.url)
                        freedBytes += max(0, file.sizeBytes)
                    } else {
                        if let customTrashHandler {
                            try customTrashHandler(file.url)
                        } else {
                            try fm.trashItem(at: file.url, resultingItemURL: nil)
                        }
                        trashedBytes += max(0, file.sizeBytes)
                    }
                    cleanedCount += 1
                } catch let error as NSError {
                    if file.kind == .appBundle && DiskSpaceService.isPermissionError(error) {
                        if mode == .permanent {
                            privilegedRemoveFallbackFiles.append(file)
                        } else {
                            privilegedTrashFallbackFiles.append(file)
                        }
                    } else {
                        failures.append(
                            CleanItemFailure(
                                itemName: file.name,
                                path: file.displayPath,
                                reason: error.localizedDescription
                            )
                        )
                    }
                }
            }

            if !privilegedTrashFallbackFiles.isEmpty && !Task.isCancelled {
                let urls = privilegedTrashFallbackFiles.map(\.url)
                let adminResult: Result<Void, Error>
                if let customPrivTrashHandler {
                    adminResult = await customPrivTrashHandler(urls, roots, excludedPaths)
                } else {
                    adminResult = await PrivilegedSystemCleaner.trashValidatedAppBundles(
                        urls,
                        roots: roots,
                        excludedPaths: excludedPaths
                    )
                }
                switch adminResult {
                case .success:
                    for file in privilegedTrashFallbackFiles {
                        cleanedCount += 1
                        trashedBytes += max(0, file.sizeBytes)
                    }
                case .failure(let error):
                    for file in privilegedTrashFallbackFiles {
                        failures.append(
                            CleanItemFailure(
                                itemName: file.name,
                                path: file.displayPath,
                                reason: "Gagal memindahkan ke Trash karena izin ditolak (\(error.localizedDescription)). Aplikasi dipertahankan di lokasi asal dan tidak dihapus permanen."
                            )
                        )
                    }
                }
            }

            if !privilegedRemoveFallbackFiles.isEmpty && !Task.isCancelled {
                let urls = privilegedRemoveFallbackFiles.map(\.url)
                let adminResult: Result<Void, Error>
                if let customPrivRemoveHandler {
                    adminResult = await customPrivRemoveHandler(urls, roots, excludedPaths)
                } else {
                    adminResult = await PrivilegedSystemCleaner.removeValidatedAppBundles(
                        urls,
                        roots: roots,
                        excludedPaths: excludedPaths
                    )
                }
                switch adminResult {
                case .success:
                    for file in privilegedRemoveFallbackFiles {
                        cleanedCount += 1
                        freedBytes += max(0, file.sizeBytes)
                    }
                case .failure(let error):
                    for file in privilegedRemoveFallbackFiles {
                        failures.append(
                            CleanItemFailure(
                                itemName: file.name,
                                path: file.displayPath,
                                reason: error.localizedDescription
                            )
                        )
                    }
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

    public static func readInfoPlist(for appURL: URL) -> [String: Any]? {
        let infoURL = appURL.appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: infoURL) else { return nil }
        return try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
    }

    public static func findRelatedFilesForApp(
        appName: String,
        bundleFileName: String,
        bundleID: String?,
        roots: ScanRoots,
        fileManager fm: FileManager = FileManager()
    ) -> [AppRelatedFile] {
        var found: [AppRelatedFile] = []
        var seenCanonical: Set<String> = []

        let exactNamesLower = Set([appName.lowercased(), bundleFileName.lowercased()].filter { $0.count >= 2 })
        let lowerBundleID = bundleID?.lowercased()

        func scanFolder(_ dir: URL, kind: RelatedFileKind, matcher: (String) -> Bool) {
            guard fm.fileExists(atPath: dir.path),
                  let entries = try? fm.contentsOfDirectory(
                      at: dir,
                      includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .fileSizeKey],
                      options: [.skipsHiddenFiles]
                  ) else {
                return
            }

            for entry in entries {
                if Task.isCancelled { break }
                guard !PathSafetyGuard.isSymbolicLink(entry) else { continue }
                let canonical = PathSafetyGuard.canonicalParentAndLeaf(entry)
                guard !seenCanonical.contains(canonical) else { continue }

                let name = entry.lastPathComponent
                guard matcher(name) else { continue }
                if case .failure = PathSafetyGuard.validateAppUninstallFile(url: entry, kind: kind, roots: roots) {
                    continue
                }

                let values = try? entry.resourceValues(forKeys: [.isDirectoryKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .fileSizeKey])
                let isDir = values?.isDirectory ?? false
                let size = DiskScanner.computeSize(of: entry, isDirectory: isDir, cachedValues: values, fileManager: fm)
                seenCanonical.insert(canonical)
                found.append(
                    AppRelatedFile(
                        url: entry,
                        name: name,
                        displayPath: roots.displayPath(for: entry),
                        kind: kind,
                        sizeBytes: size
                    )
                )
            }
        }

        // Application Support, Caches, Logs match bundleID or exact app name
        let nameOrBundleMatcher: (String) -> Bool = { entryName in
            let lower = entryName.lowercased()
            if let lowerBundleID, lower == lowerBundleID || lower.hasPrefix(lowerBundleID + ".") {
                return true
            }
            return exactNamesLower.contains(lower)
        }

        scanFolder(roots.applicationSupport, kind: .applicationSupport, matcher: nameOrBundleMatcher)
        scanFolder(roots.appCaches, kind: .caches, matcher: nameOrBundleMatcher)
        scanFolder(roots.userLogs, kind: .logs, matcher: nameOrBundleMatcher)

        if let lowerBundleID {
            scanFolder(roots.preferences, kind: .preferences) { entryName in
                let lower = entryName.lowercased()
                return lower == "\(lowerBundleID).plist" || lower.hasPrefix("\(lowerBundleID).") && lower.hasSuffix(".plist")
            }
            scanFolder(roots.library.appendingPathComponent("Containers", isDirectory: true), kind: .containers) { entryName in
                entryName.lowercased() == lowerBundleID
            }
            scanFolder(roots.savedAppState, kind: .savedState) { entryName in
                entryName.lowercased() == "\(lowerBundleID).savedstate"
            }
            scanFolder(roots.httpStorages, kind: .httpStorages) { entryName in
                entryName.lowercased() == lowerBundleID
            }
            scanFolder(roots.library.appendingPathComponent("WebKit", isDirectory: true), kind: .webKit) { entryName in
                entryName.lowercased() == lowerBundleID
            }
            scanFolder(roots.library.appendingPathComponent("LaunchAgents", isDirectory: true), kind: .launchAgents) { entryName in
                let lower = entryName.lowercased()
                return lower.hasPrefix(lowerBundleID) && lower.hasSuffix(".plist")
            }
        }

        found.sort { $0.sizeBytes > $1.sizeBytes }
        return found
    }
}

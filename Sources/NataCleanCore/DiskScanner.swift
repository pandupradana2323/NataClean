import Foundation

public struct DiskScanner: Sendable {
    public init() {}

    public func scanAll(
        roots: ScanRoots = .live,
        excludedPaths: Set<String> = [],
        installerAgeFilter: InstallerAgeFilter = .olderThan7Days,
        largeFileSizeFilter: LargeFileSizeFilter = .over100MB,
        onProgress: @Sendable (String) -> Void = { _ in }
    ) async -> [JunkCategory: CategoryScanResult] {
        await scan(
            categories: JunkCategory.allCases,
            roots: roots,
            excludedPaths: excludedPaths,
            installerAgeFilter: installerAgeFilter,
            largeFileSizeFilter: largeFileSizeFilter,
            onProgress: onProgress
        )
    }

    public func scan(
        categories: [JunkCategory],
        roots: ScanRoots = .live,
        excludedPaths: Set<String> = [],
        installerAgeFilter: InstallerAgeFilter = .olderThan7Days,
        largeFileSizeFilter: LargeFileSizeFilter = .over100MB,
        onProgress: @Sendable (String) -> Void = { _ in }
    ) async -> [JunkCategory: CategoryScanResult] {
        var results: [JunkCategory: CategoryScanResult] = [:]

        for category in categories {
            if Task.isCancelled { break }
            onProgress(L10n.tr("Memindai \(category.title)...", "Scanning \(category.title)..."))
            let result = await scan(
                category: category,
                roots: roots,
                excludedPaths: excludedPaths,
                installerAgeFilter: installerAgeFilter,
                largeFileSizeFilter: largeFileSizeFilter
            )
            results[category] = result
        }

        return results
    }

    public func scan(
        category: JunkCategory,
        roots: ScanRoots = .live,
        excludedPaths: Set<String> = [],
        installerAgeFilter: InstallerAgeFilter = .olderThan7Days,
        largeFileSizeFilter: LargeFileSizeFilter = .over100MB
    ) async -> CategoryScanResult {
        await Task.detached(priority: .userInitiated) {
            let fm = FileManager()
            switch category {
            case .appCaches:
                return scanDirectory(
                    at: roots.appCaches,
                    category: .appCaches,
                    roots: roots,
                    excludedPaths: excludedPaths,
                    installerAgeFilter: installerAgeFilter,
                    skipHiddenFiles: true,
                    fileManager: fm
                )
            case .userLogs:
                let logsResult = scanDirectory(
                    at: roots.userLogs,
                    category: .userLogs,
                    roots: roots,
                    excludedPaths: excludedPaths,
                    installerAgeFilter: installerAgeFilter,
                    skipHiddenFiles: true,
                    fileManager: fm
                )
                let crashResult = scanDirectory(
                    at: roots.crashReporter,
                    category: .userLogs,
                    roots: roots,
                    excludedPaths: excludedPaths,
                    installerAgeFilter: installerAgeFilter,
                    skipHiddenFiles: true,
                    fileManager: fm
                )
                let combinedItems = (logsResult.items + crashResult.items).sorted { $0.sizeBytes > $1.sizeBytes }
                let total = combinedItems.reduce(Int64(0)) { $0 + $1.sizeBytes }
                let denied = logsResult.permissionDenied && crashResult.permissionDenied
                let err = logsResult.errorMessage ?? crashResult.errorMessage
                return CategoryScanResult(
                    category: .userLogs,
                    items: combinedItems,
                    totalBytes: total,
                    permissionDenied: denied,
                    errorMessage: err
                )
            case .trash:
                return scanDirectory(
                    at: roots.trash,
                    category: .trash,
                    roots: roots,
                    excludedPaths: excludedPaths,
                    installerAgeFilter: installerAgeFilter,
                    skipHiddenFiles: false,
                    fileManager: fm
                )
            case .oldInstallers:
                return scanDirectory(
                    at: roots.downloads,
                    category: .oldInstallers,
                    roots: roots,
                    excludedPaths: excludedPaths,
                    installerAgeFilter: installerAgeFilter,
                    skipHiddenFiles: true,
                    fileManager: fm
                )
            case .browserCaches:
                return DeepCleanScanners.scanBrowserCaches(roots: roots, excludedPaths: excludedPaths, fileManager: fm)
            case .chatAndMediaCaches:
                return DeepCleanScanners.scanChatAndMediaCaches(roots: roots, excludedPaths: excludedPaths, fileManager: fm)
            case .developerCaches:
                return DeepCleanScanners.scanDeveloperCaches(roots: roots, excludedPaths: excludedPaths, fileManager: fm)
            case .appLeftovers:
                return DeepCleanScanners.scanAppLeftovers(roots: roots, excludedPaths: excludedPaths, fileManager: fm)
            case .largeFiles:
                return DeepCleanScanners.scanLargeFiles(
                    roots: roots,
                    excludedPaths: excludedPaths,
                    minSizeBytes: largeFileSizeFilter.rawValue,
                    fileManager: fm
                )
            case .systemDeepClean:
                return DeepCleanScanners.scanSystemDeepClean(roots: roots, excludedPaths: excludedPaths, fileManager: fm)
            }
        }.value
    }

    private func scanDirectory(
        at directory: URL,
        category: JunkCategory,
        roots: ScanRoots,
        excludedPaths: Set<String>,
        installerAgeFilter: InstallerAgeFilter,
        skipHiddenFiles: Bool,
        fileManager fm: FileManager
    ) -> CategoryScanResult {
        guard fm.fileExists(atPath: directory.path) else {
            return .empty(category)
        }

        let keys: [URLResourceKey] = [
            .isDirectoryKey,
            .isSymbolicLinkKey,
            .contentModificationDateKey,
            .addedToDirectoryDateKey,
            .totalFileAllocatedSizeKey,
            .fileAllocatedSizeKey,
            .fileSizeKey
        ]
        let options: FileManager.DirectoryEnumerationOptions = skipHiddenFiles ? [.skipsHiddenFiles] : []

        let contents: [URL]
        do {
            contents = try fm.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: keys,
                options: options
            )
        } catch let error as NSError {
            let denied = DiskSpaceService.isPermissionError(error)
            return CategoryScanResult(
                category: category,
                items: [],
                totalBytes: 0,
                permissionDenied: denied,
                errorMessage: denied ? L10n.tr(
                    "Izin akses ditolak untuk \(roots.displayPath(for: directory)).",
                    "Access denied for \(roots.displayPath(for: directory))."
                ) : error.localizedDescription
            )
        }

        var items: [ScannedItem] = []
        let now = Date()
        let cutoffDate: Date? = installerAgeFilter.rawValue > 0
            ? Calendar.current.date(byAdding: .day, value: -installerAgeFilter.rawValue, to: now)
            : nil

        for entryURL in contents {
            if Task.isCancelled { break }
            let name = entryURL.lastPathComponent
            if name == ".DS_Store" || name == ".localized" { continue }

            if PathSafetyGuard.isSymbolicLink(entryURL) { continue }
            if PathSafetyGuard.isExcluded(url: entryURL, excludedPaths: excludedPaths) { continue }

            if category == .appCaches {
                if PathSafetyGuard.isProtectedCacheEntry(name: name) {
                    continue
                }
                if PathSafetyGuard.dedicatedCacheFolderNames.contains(name.lowercased()) {
                    continue
                }
            }

            let values = try? entryURL.resourceValues(forKeys: Set(keys))
            let isDirectory = values?.isDirectory ?? false
            let modifiedDate = values?.contentModificationDate ?? values?.addedToDirectoryDate

            if category == .oldInstallers {
                guard !isDirectory, PathSafetyGuard.isAllowedInstallerFile(url: entryURL) else {
                    continue
                }
                if let cutoffDate {
                    let fileDate = modifiedDate ?? now
                    if fileDate > cutoffDate {
                        continue
                    }
                }
            }

            let sizeBytes = Self.computeSize(of: entryURL, isDirectory: isDirectory, cachedValues: values, fileManager: fm)
            let item = ScannedItem(
                url: entryURL,
                name: name,
                displayPath: roots.displayPath(for: entryURL),
                category: category,
                sizeBytes: sizeBytes,
                modifiedDate: modifiedDate,
                isDirectory: isDirectory,
                requiresPermanentDelete: category == .trash
            )
            items.append(item)
        }

        items.sort { $0.sizeBytes > $1.sizeBytes }
        let totalBytes = items.reduce(Int64(0)) { $0 + $1.sizeBytes }
        return CategoryScanResult(category: category, items: items, totalBytes: totalBytes)
    }

    static func computeSize(
        of url: URL,
        isDirectory: Bool,
        cachedValues: URLResourceValues?,
        fileManager fm: FileManager
    ) -> Int64 {
        if !isDirectory {
            return extractFileSize(from: cachedValues)
        }

        let keys: [URLResourceKey] = [
            .isRegularFileKey,
            .isSymbolicLinkKey,
            .totalFileAllocatedSizeKey,
            .fileAllocatedSizeKey,
            .fileSizeKey
        ]

        guard let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: keys,
            options: [],
            errorHandler: { _, _ in true }
        ) else {
            return 0
        }

        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            if Task.isCancelled { break }
            if let values = try? fileURL.resourceValues(forKeys: Set(keys)) {
                if values.isSymbolicLink == true {
                    enumerator.skipDescendants()
                    continue
                }
                if values.isRegularFile == true {
                    total += extractFileSize(from: values)
                }
            }
        }
        return total
    }

    static func extractFileSize(from values: URLResourceValues?) -> Int64 {
        if let allocated = values?.totalFileAllocatedSize {
            return Int64(allocated)
        }
        if let allocated = values?.fileAllocatedSize {
            return Int64(allocated)
        }
        if let fileSize = values?.fileSize {
            return Int64(fileSize)
        }
        return 0
    }
}

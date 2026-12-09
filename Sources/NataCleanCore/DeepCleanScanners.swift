import Foundation

public enum DeepCleanScanners {
    public static func scanBrowserCaches(
        roots: ScanRoots,
        excludedPaths: Set<String>,
        fileManager fm: FileManager = FileManager()
    ) -> CategoryScanResult {
        var items: [ScannedItem] = []
        var seenCanonicalPaths: Set<String> = []
        var safariPermissionDenied = false

        func appendIfValid(url: URL, displayName: String) {
            guard fm.fileExists(atPath: url.path) else { return }
            guard !PathSafetyGuard.isSymbolicLink(url) else { return }
            guard !PathSafetyGuard.isExcluded(url: url, excludedPaths: excludedPaths) else { return }
            let canonical = PathSafetyGuard.canonicalParentAndLeaf(url)
            guard !seenCanonicalPaths.contains(canonical) else { return }
            guard PathSafetyGuard.isApprovedBrowserCachePath(canonical, roots: roots) else { return }

            let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .contentModificationDateKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .fileSizeKey])
            let isDir = values?.isDirectory ?? true
            let size = DiskScanner.computeSize(of: url, isDirectory: isDir, cachedValues: values, fileManager: fm)
            guard size > 0 else { return }

            seenCanonicalPaths.insert(canonical)
            items.append(
                ScannedItem(
                    url: url,
                    name: displayName,
                    displayPath: roots.displayPath(for: url),
                    category: .browserCaches,
                    sizeBytes: size,
                    modifiedDate: values?.contentModificationDate,
                    isDirectory: isDir,
                    requiresPermanentDelete: false
                )
            )
        }

        // 1. Chromium profile cache folders (Chrome, Arc, Brave, Edge)
        for (browserLabel, baseDir) in PathSafetyGuard.browserProfileBaseDirs(roots: roots) {
            guard fm.fileExists(atPath: baseDir.path),
                  let profiles = try? fm.contentsOfDirectory(at: baseDir, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) else {
                continue
            }
            for profileURL in profiles {
                let profileName = profileURL.lastPathComponent
                guard profileName == "Default" || profileName.hasPrefix("Profile ") else { continue }
                for subpath in PathSafetyGuard.chromiumCacheSubpaths {
                    let cacheURL = profileURL.appendingPathComponent(subpath, isDirectory: true)
                    appendIfValid(url: cacheURL, displayName: "\(browserLabel) (\(profileName)) — \(subpath)")
                }
            }
        }

        // 2. Firefox profile cache2
        let firefoxProfiles = roots.applicationSupport.appendingPathComponent("Firefox/Profiles", isDirectory: true)
        if fm.fileExists(atPath: firefoxProfiles.path),
           let profiles = try? fm.contentsOfDirectory(at: firefoxProfiles, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) {
            for profileURL in profiles {
                let cache2 = profileURL.appendingPathComponent("cache2", isDirectory: true)
                appendIfValid(url: cache2, displayName: "Firefox (\(profileURL.lastPathComponent)) — cache2")
            }
        }

        // 3. Dedicated ~/Library/Caches/<Browser> folders
        let libraryBrowserCaches: [(String, URL)] = [
            ("Chrome — Library Cache", roots.appCaches.appendingPathComponent("Google", isDirectory: true)),
            ("Brave — Library Cache", roots.appCaches.appendingPathComponent("BraveSoftware", isDirectory: true)),
            ("Edge — Library Cache", roots.appCaches.appendingPathComponent("Microsoft Edge", isDirectory: true)),
            ("Firefox — Library Cache", roots.appCaches.appendingPathComponent("Firefox", isDirectory: true)),
            ("Arc — Library Cache", roots.appCaches.appendingPathComponent("company.thebrowser.Browser", isDirectory: true))
        ]
        for (label, url) in libraryBrowserCaches {
            appendIfValid(url: url, displayName: label)
        }

        // 4. Safari caches (may require Full Disk Access on newer macOS)
        let safariCaches: [(String, URL)] = [
            ("Safari — Cache", roots.appCaches.appendingPathComponent("com.apple.Safari", isDirectory: true)),
            ("Safari — Container Cache", roots.library.appendingPathComponent("Containers/com.apple.Safari/Data/Library/Caches", isDirectory: true))
        ]
        for (label, url) in safariCaches {
            if fm.fileExists(atPath: url.path) {
                do {
                    _ = try fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil, options: [])
                    appendIfValid(url: url, displayName: label)
                } catch let error as NSError {
                    if DiskSpaceService.isPermissionError(error) {
                        safariPermissionDenied = true
                    }
                }
            }
        }

        items.sort { $0.sizeBytes > $1.sizeBytes }
        let total = items.reduce(Int64(0)) { $0 + $1.sizeBytes }
        return CategoryScanResult(
            category: .browserCaches,
            items: items,
            totalBytes: total,
            permissionDenied: items.isEmpty && safariPermissionDenied,
            errorMessage: safariPermissionDenied && items.isEmpty
                ? "Izin Full Disk Access diperlukan untuk membaca cache Safari."
                : nil
        )
    }

    public static func scanChatAndMediaCaches(
        roots: ScanRoots,
        excludedPaths: Set<String>,
        fileManager fm: FileManager = FileManager()
    ) -> CategoryScanResult {
        var items: [ScannedItem] = []

        for (label, url) in PathSafetyGuard.approvedChatAndMediaCacheRoots(roots: roots) {
            if Task.isCancelled { break }
            guard fm.fileExists(atPath: url.path) else { continue }
            guard !PathSafetyGuard.isSymbolicLink(url) else { continue }
            guard !PathSafetyGuard.isExcluded(url: url, excludedPaths: excludedPaths) else { continue }

            let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .contentModificationDateKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .fileSizeKey])
            let isDir = values?.isDirectory ?? true
            let size = DiskScanner.computeSize(of: url, isDirectory: isDir, cachedValues: values, fileManager: fm)
            guard size > 0 else { continue }

            items.append(
                ScannedItem(
                    url: url,
                    name: label,
                    displayPath: roots.displayPath(for: url),
                    category: .chatAndMediaCaches,
                    sizeBytes: size,
                    modifiedDate: values?.contentModificationDate,
                    isDirectory: isDir,
                    requiresPermanentDelete: false
                )
            )
        }

        items.sort { $0.sizeBytes > $1.sizeBytes }
        let total = items.reduce(Int64(0)) { $0 + $1.sizeBytes }
        return CategoryScanResult(category: .chatAndMediaCaches, items: items, totalBytes: total)
    }

    public static func scanDeveloperCaches(
        roots: ScanRoots,
        excludedPaths: Set<String>,
        fileManager fm: FileManager = FileManager()
    ) -> CategoryScanResult {
        var items: [ScannedItem] = []

        for (prefix, parentDir) in PathSafetyGuard.approvedDeveloperCacheParentDirs(roots: roots) {
            if Task.isCancelled { break }
            guard fm.fileExists(atPath: parentDir.path),
                  let children = try? fm.contentsOfDirectory(
                      at: parentDir,
                      includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey, .contentModificationDateKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .fileSizeKey],
                      options: [.skipsHiddenFiles]
                  ) else {
                continue
            }

            for child in children {
                if Task.isCancelled { break }
                guard !PathSafetyGuard.isSymbolicLink(child) else { continue }
                guard !PathSafetyGuard.isExcluded(url: child, excludedPaths: excludedPaths) else { continue }

                let values = try? child.resourceValues(forKeys: [.isDirectoryKey, .contentModificationDateKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .fileSizeKey])
                let isDir = values?.isDirectory ?? true
                let size = DiskScanner.computeSize(of: child, isDirectory: isDir, cachedValues: values, fileManager: fm)
                guard size > 0 else { continue }

                items.append(
                    ScannedItem(
                        url: child,
                        name: "\(prefix) — \(child.lastPathComponent)",
                        displayPath: roots.displayPath(for: child),
                        category: .developerCaches,
                        sizeBytes: size,
                        modifiedDate: values?.contentModificationDate,
                        isDirectory: isDir,
                        requiresPermanentDelete: false
                    )
                )
            }
        }

        for (label, url) in PathSafetyGuard.approvedDeveloperCacheExactPaths(roots: roots) {
            if Task.isCancelled { break }
            guard fm.fileExists(atPath: url.path) else { continue }
            guard !PathSafetyGuard.isSymbolicLink(url) else { continue }
            guard !PathSafetyGuard.isExcluded(url: url, excludedPaths: excludedPaths) else { continue }

            let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .contentModificationDateKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .fileSizeKey])
            let isDir = values?.isDirectory ?? true
            let size = DiskScanner.computeSize(of: url, isDirectory: isDir, cachedValues: values, fileManager: fm)
            guard size > 0 else { continue }

            items.append(
                ScannedItem(
                    url: url,
                    name: label,
                    displayPath: roots.displayPath(for: url),
                    category: .developerCaches,
                    sizeBytes: size,
                    modifiedDate: values?.contentModificationDate,
                    isDirectory: isDir,
                    requiresPermanentDelete: false
                )
            )
        }

        items.sort { $0.sizeBytes > $1.sizeBytes }
        let total = items.reduce(Int64(0)) { $0 + $1.sizeBytes }
        return CategoryScanResult(category: .developerCaches, items: items, totalBytes: total)
    }

    public static func scanAppLeftovers(
        roots: ScanRoots,
        excludedPaths: Set<String>,
        fileManager fm: FileManager = FileManager()
    ) -> CategoryScanResult {
        let installedTokens = collectInstalledAppTokens(from: roots.applicationsDirs, fileManager: fm)
        var items: [ScannedItem] = []

        let locations: [(labelPrefix: String, dir: URL, plistOnlyReverseDNS: Bool)] = [
            ("Application Support", roots.applicationSupport, false),
            ("Saved State", roots.savedAppState, false),
            ("HTTPStorages", roots.httpStorages, false),
            ("Preferences", roots.preferences, true)
        ]

        for (prefix, dir, plistOnlyReverseDNS) in locations {
            if Task.isCancelled { break }
            guard fm.fileExists(atPath: dir.path),
                  let entries = try? fm.contentsOfDirectory(
                      at: dir,
                      includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey, .contentModificationDateKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .fileSizeKey],
                      options: [.skipsHiddenFiles]
                  ) else {
                continue
            }

            for entry in entries {
                if Task.isCancelled { break }
                let name = entry.lastPathComponent
                if name == ".DS_Store" { continue }
                guard !PathSafetyGuard.isSymbolicLink(entry) else { continue }
                guard !PathSafetyGuard.isExcluded(url: entry, excludedPaths: excludedPaths) else { continue }
                guard !PathSafetyGuard.isProtectedLeftoverEntry(name: name) else { continue }

                if plistOnlyReverseDNS {
                    guard name.lowercased().hasSuffix(".plist") else { continue }
                    let stem = String(name.dropLast(".plist".count))
                    let parts = stem.split(separator: ".")
                    guard parts.count >= 3 else { continue }
                }

                if matchesInstalledApp(entryName: name, installedTokens: installedTokens) {
                    continue
                }

                let values = try? entry.resourceValues(forKeys: [.isDirectoryKey, .contentModificationDateKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .fileSizeKey])
                let isDir = values?.isDirectory ?? false
                let size = DiskScanner.computeSize(of: entry, isDirectory: isDir, cachedValues: values, fileManager: fm)
                guard size > 0 else { continue }

                items.append(
                    ScannedItem(
                        url: entry,
                        name: "\(name) (\(prefix))",
                        displayPath: roots.displayPath(for: entry),
                        category: .appLeftovers,
                        sizeBytes: size,
                        modifiedDate: values?.contentModificationDate,
                        isDirectory: isDir,
                        requiresPermanentDelete: false
                    )
                )
            }
        }

        items.sort { $0.sizeBytes > $1.sizeBytes }
        let total = items.reduce(Int64(0)) { $0 + $1.sizeBytes }
        return CategoryScanResult(category: .appLeftovers, items: items, totalBytes: total)
    }

    public static func scanLargeFiles(
        roots: ScanRoots,
        excludedPaths: Set<String>,
        minSizeBytes: Int64,
        fileManager fm: FileManager = FileManager()
    ) -> CategoryScanResult {
        var items: [ScannedItem] = []
        let keys: [URLResourceKey] = [
            .isRegularFileKey,
            .isDirectoryKey,
            .isPackageKey,
            .isSymbolicLinkKey,
            .contentModificationDateKey,
            .totalFileAllocatedSizeKey,
            .fileAllocatedSizeKey,
            .fileSizeKey
        ]

        let searchDirs = [roots.downloads, roots.desktop, roots.documents, roots.movies]
        for dir in searchDirs {
            if Task.isCancelled { break }
            guard fm.fileExists(atPath: dir.path) else { continue }
            guard !PathSafetyGuard.isExcluded(url: dir, excludedPaths: excludedPaths) else { continue }

            guard let enumerator = fm.enumerator(
                at: dir,
                includingPropertiesForKeys: keys,
                options: [.skipsHiddenFiles, .skipsPackageDescendants],
                errorHandler: { _, _ in true }
            ) else {
                continue
            }

            for case let fileURL as URL in enumerator {
                if Task.isCancelled { break }
                if PathSafetyGuard.isSymbolicLink(fileURL) {
                    enumerator.skipDescendants()
                    continue
                }
                if PathSafetyGuard.isExcluded(url: fileURL, excludedPaths: excludedPaths) {
                    enumerator.skipDescendants()
                    continue
                }

                guard let values = try? fileURL.resourceValues(forKeys: Set(keys)) else { continue }
                if values.isPackage == true || values.isDirectory == true {
                    if values.isPackage == true {
                        enumerator.skipDescendants()
                    }
                    continue
                }
                guard values.isRegularFile == true else { continue }

                let size = DiskScanner.extractFileSize(from: values)
                guard size >= minSizeBytes else { continue }

                items.append(
                    ScannedItem(
                        url: fileURL,
                        name: fileURL.lastPathComponent,
                        displayPath: roots.displayPath(for: fileURL),
                        category: .largeFiles,
                        sizeBytes: size,
                        modifiedDate: values.contentModificationDate,
                        isDirectory: false,
                        requiresPermanentDelete: false
                    )
                )
            }
        }

        items.sort { $0.sizeBytes > $1.sizeBytes }
        let cappedItems = Array(items.prefix(200))
        let total = cappedItems.reduce(Int64(0)) { $0 + $1.sizeBytes }
        return CategoryScanResult(category: .largeFiles, items: cappedItems, totalBytes: total)
    }

    public static func scanSystemDeepClean(
        roots: ScanRoots,
        excludedPaths: Set<String>,
        snapshotProvider: (() -> String)? = nil,
        fileManager fm: FileManager = FileManager()
    ) -> CategoryScanResult {
        var items: [ScannedItem] = []

        for (label, dir) in [("System Cache", roots.systemCaches), ("System Log", roots.systemLogs)] {
            if Task.isCancelled { break }
            guard fm.fileExists(atPath: dir.path),
                  let entries = try? fm.contentsOfDirectory(
                      at: dir,
                      includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey, .contentModificationDateKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .fileSizeKey],
                      options: [.skipsHiddenFiles]
                  ) else {
                continue
            }

            for entry in entries {
                if Task.isCancelled { break }
                let name = entry.lastPathComponent
                let lower = name.lowercased()
                if lower.hasPrefix("com.apple.") || PathSafetyGuard.protectedSystemEntryNames.contains(lower) {
                    continue
                }
                guard !PathSafetyGuard.isSymbolicLink(entry) else { continue }
                guard !PathSafetyGuard.isExcluded(url: entry, excludedPaths: excludedPaths) else { continue }

                let values = try? entry.resourceValues(forKeys: [.isDirectoryKey, .contentModificationDateKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .fileSizeKey])
                let isDir = values?.isDirectory ?? false
                let size = DiskScanner.computeSize(of: entry, isDirectory: isDir, cachedValues: values, fileManager: fm)
                guard size > 0 else { continue }

                items.append(
                    ScannedItem(
                        url: entry,
                        name: "\(name) (\(label))",
                        displayPath: entry.path,
                        category: .systemDeepClean,
                        sizeBytes: size,
                        modifiedDate: values?.contentModificationDate,
                        isDirectory: isDir,
                        requiresPermanentDelete: true,
                        kind: .filesystem,
                        requiresAdminPrivilege: true
                    )
                )
            }
        }

        let rawSnapshots = snapshotProvider?() ?? runTmutilListLocalSnapshots()
        let snapshotDates = parseLocalSnapshots(from: rawSnapshots)
        for dateString in snapshotDates {
            items.append(
                ScannedItem(
                    url: URL(fileURLWithPath: "/"),
                    name: "Time Machine Snapshot (\(dateString))",
                    displayPath: "com.apple.TimeMachine.\(dateString)",
                    category: .systemDeepClean,
                    sizeBytes: 0,
                    modifiedDate: parseSnapshotDate(dateString),
                    isDirectory: false,
                    requiresPermanentDelete: true,
                    kind: .timeMachineSnapshot(dateString: dateString),
                    requiresAdminPrivilege: true
                )
            )
        }

        items.sort { lhs, rhs in
            if lhs.sizeBytes != rhs.sizeBytes {
                return lhs.sizeBytes > rhs.sizeBytes
            }
            return lhs.name > rhs.name
        }
        let total = items.reduce(Int64(0)) { $0 + $1.sizeBytes }
        return CategoryScanResult(category: .systemDeepClean, items: items, totalBytes: total)
    }

    public static func parseLocalSnapshots(from output: String) -> [String] {
        var result: [String] = []
        var seen: Set<String> = []
        let lines = output.components(separatedBy: .newlines)

        for rawLine in lines {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let range = line.range(of: "com.apple.TimeMachine.") else { continue }
            let afterPrefix = String(line[range.upperBound...])
            let dateCandidate = String(afterPrefix.prefix(17))
            if PathSafetyGuard.isValidSnapshotDateString(dateCandidate), !seen.contains(dateCandidate) {
                seen.insert(dateCandidate)
                result.append(dateCandidate)
            }
        }
        return result
    }

    private static func runTmutilListLocalSnapshots() -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tmutil")
        process.arguments = ["listlocalsnapshots", "/"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            return String(data: data, encoding: .utf8) ?? ""
        } catch {
            return ""
        }
    }

    private static func parseSnapshotDate(_ dateString: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        return formatter.date(from: dateString)
    }

    private static func collectInstalledAppTokens(from appDirs: [URL], fileManager fm: FileManager) -> Set<String> {
        var tokens: Set<String> = []

        func inspectDirectory(_ dir: URL, depth: Int) {
            guard fm.fileExists(atPath: dir.path),
                  let entries = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) else {
                return
            }
            for entry in entries {
                if entry.pathExtension.lowercased() == "app" {
                    let appName = entry.deletingPathExtension().lastPathComponent.lowercased()
                    if appName.count >= 3 {
                        tokens.insert(appName)
                        tokens.insert(appName.replacingOccurrences(of: " ", with: ""))
                    }
                    let infoPlistURL = entry.appendingPathComponent("Contents/Info.plist")
                    if let data = try? Data(contentsOf: infoPlistURL),
                       let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] {
                        for key in ["CFBundleIdentifier", "CFBundleName", "CFBundleDisplayName"] {
                            if let val = plist[key] as? String {
                                let lower = val.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                                if lower.count >= 3 {
                                    tokens.insert(lower)
                                    tokens.insert(lower.replacingOccurrences(of: " ", with: ""))
                                }
                            }
                        }
                    }
                } else if depth == 0 {
                    var isDir: ObjCBool = false
                    if fm.fileExists(atPath: entry.path, isDirectory: &isDir), isDir.boolValue {
                        inspectDirectory(entry, depth: 1)
                    }
                }
            }
        }

        for dir in appDirs {
            inspectDirectory(dir, depth: 0)
        }
        return tokens
    }

    private static func matchesInstalledApp(entryName: String, installedTokens: Set<String>) -> Bool {
        let lower = entryName.lowercased()
        let stem: String
        if lower.hasSuffix(".savedstate") {
            stem = String(lower.dropLast(".savedstate".count))
        } else if lower.hasSuffix(".plist") {
            stem = String(lower.dropLast(".plist".count))
        } else {
            stem = lower
        }

        let compactStem = stem.replacingOccurrences(of: " ", with: "")
        if installedTokens.contains(stem) || installedTokens.contains(compactStem) {
            return true
        }

        for token in installedTokens where token.count >= 4 {
            if stem.hasPrefix(token + ".") || token.hasPrefix(stem + ".") {
                return true
            }
            if token.contains(".") && stem.contains(token) {
                return true
            }
            if !token.contains(".") && (compactStem == token || stem.split(separator: ".").last.map(String.init) == token) {
                return true
            }
        }
        return false
    }
}

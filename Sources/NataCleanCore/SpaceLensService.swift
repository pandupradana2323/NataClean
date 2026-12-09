import Foundation

public struct SpaceLensEntry: Identifiable, Hashable, Sendable {
    public let id: String
    public let url: URL
    public let name: String
    public let displayPath: String
    public let sizeBytes: Int64
    public let isDirectory: Bool
    public let canDeleteSafely: Bool

    public init(
        url: URL,
        name: String,
        displayPath: String,
        sizeBytes: Int64,
        isDirectory: Bool,
        canDeleteSafely: Bool
    ) {
        self.id = url.standardizedFileURL.path
        self.url = url
        self.name = name
        self.displayPath = displayPath
        self.sizeBytes = sizeBytes
        self.isDirectory = isDirectory
        self.canDeleteSafely = canDeleteSafely
    }
}

public struct SpaceLensDirectorySnapshot: Sendable {
    public let directoryURL: URL
    public let displayPath: String
    public let entries: [SpaceLensEntry]
    public let totalBytes: Int64

    public init(
        directoryURL: URL,
        displayPath: String,
        entries: [SpaceLensEntry],
        totalBytes: Int64
    ) {
        self.directoryURL = directoryURL
        self.displayPath = displayPath
        self.entries = entries
        self.totalBytes = totalBytes
    }
}

public struct SpaceLensService: Sendable {
    public init() {}

    public static func canSafelyTrash(
        _ url: URL,
        roots: ScanRoots,
        excludedPaths: Set<String> = []
    ) -> Bool {
        if PathSafetyGuard.isSymbolicLink(url) {
            return false
        }
        if PathSafetyGuard.isExcluded(url: url, excludedPaths: excludedPaths)
            || PathSafetyGuard.containsExcludedDescendant(url: url, excludedPaths: excludedPaths) {
            return false
        }

        let itemCanonical = PathSafetyGuard.canonicalParentAndLeaf(url)
        let homeCanonical = PathSafetyGuard.canonicalPath(roots.homeDirectory)
        let libraryCanonical = PathSafetyGuard.canonicalPath(roots.library)

        if itemCanonical == "/" || itemCanonical == homeCanonical {
            return false
        }
        guard itemCanonical.hasPrefix(homeCanonical + "/") else {
            return false
        }
        if itemCanonical == libraryCanonical || itemCanonical.hasPrefix(libraryCanonical + "/") {
            return false
        }

        let protectedTopDirs: Set<String> = [
            homeCanonical + "/Desktop",
            homeCanonical + "/Documents",
            homeCanonical + "/Downloads",
            homeCanonical + "/Pictures",
            homeCanonical + "/Movies",
            homeCanonical + "/Music",
            homeCanonical + "/Applications",
            homeCanonical + "/Public",
            homeCanonical + "/.Trash"
        ]
        if protectedTopDirs.contains(itemCanonical) {
            return false
        }

        return true
    }

    public func scanDirectory(
        at directoryURL: URL,
        roots: ScanRoots = .live,
        excludedPaths: Set<String> = [],
        onProgress: @escaping @Sendable (String) -> Void = { _ in }
    ) async -> SpaceLensDirectorySnapshot {
        await Task.detached(priority: .userInitiated) {
            let fm = FileManager()
            let displayDir = roots.displayPath(for: directoryURL)
            guard fm.fileExists(atPath: directoryURL.path) else {
                return SpaceLensDirectorySnapshot(
                    directoryURL: directoryURL,
                    displayPath: displayDir,
                    entries: [],
                    totalBytes: 0
                )
            }

            let keys: [URLResourceKey] = [
                .isDirectoryKey,
                .isPackageKey,
                .isSymbolicLinkKey,
                .totalFileAllocatedSizeKey,
                .fileAllocatedSizeKey,
                .fileSizeKey
            ]

            guard let children = try? fm.contentsOfDirectory(
                at: directoryURL,
                includingPropertiesForKeys: keys,
                options: [.skipsHiddenFiles]
            ) else {
                return SpaceLensDirectorySnapshot(
                    directoryURL: directoryURL,
                    displayPath: displayDir,
                    entries: [],
                    totalBytes: 0
                )
            }

            var entries: [SpaceLensEntry] = []
            for child in children {
                if Task.isCancelled { break }
                if PathSafetyGuard.isSymbolicLink(child) { continue }

                let values = try? child.resourceValues(forKeys: Set(keys))
                if values?.isSymbolicLink == true { continue }

                let name = child.lastPathComponent
                onProgress("Menghitung \(name)...")
                let isDir = (values?.isDirectory ?? false) && !(values?.isPackage ?? false)
                let size = DiskScanner.computeSize(
                    of: child,
                    isDirectory: values?.isDirectory ?? false,
                    cachedValues: values,
                    fileManager: fm
                )

                entries.append(
                    SpaceLensEntry(
                        url: child,
                        name: name,
                        displayPath: roots.displayPath(for: child),
                        sizeBytes: size,
                        isDirectory: isDir,
                        canDeleteSafely: Self.canSafelyTrash(child, roots: roots, excludedPaths: excludedPaths)
                    )
                )
            }

            entries.sort { $0.sizeBytes > $1.sizeBytes }
            let total = entries.reduce(Int64(0)) { $0 + $1.sizeBytes }
            return SpaceLensDirectorySnapshot(
                directoryURL: directoryURL,
                displayPath: displayDir,
                entries: entries,
                totalBytes: total
            )
        }.value
    }

    public func moveToTrash(
        entry: SpaceLensEntry,
        roots: ScanRoots = .live,
        excludedPaths: Set<String> = []
    ) async -> Result<Int64, Error> {
        await Task.detached(priority: .userInitiated) {
            if PathSafetyGuard.isExcluded(url: entry.url, excludedPaths: excludedPaths) {
                return .failure(SafetyError.excludedByUser)
            }
            if PathSafetyGuard.containsExcludedDescendant(url: entry.url, excludedPaths: excludedPaths) {
                return .failure(SafetyError.containsExcludedItem)
            }
            guard Self.canSafelyTrash(entry.url, roots: roots, excludedPaths: excludedPaths) else {
                return .failure(SafetyError.systemOrUserFolderProtected)
            }
            do {
                try FileManager().trashItem(at: entry.url, resultingItemURL: nil)
                return .success(max(0, entry.sizeBytes))
            } catch {
                return .failure(error)
            }
        }.value
    }
}

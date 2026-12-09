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

public struct SpaceLensTreemapTile: Identifiable, Hashable, Sendable {
    public let id: String
    public let entry: SpaceLensEntry
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double
    public let colorIndex: Int

    public init(
        entry: SpaceLensEntry,
        x: Double,
        y: Double,
        width: Double,
        height: Double,
        colorIndex: Int
    ) {
        self.id = entry.id
        self.entry = entry
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.colorIndex = colorIndex
    }
}

public enum SpaceLensTreemapLayout {
    public static func computeTiles(
        entries: [SpaceLensEntry],
        width: Double,
        height: Double,
        maxTiles: Int = 18
    ) -> [SpaceLensTreemapTile] {
        guard width > 0, height > 0 else { return [] }
        let positive = entries
            .filter { $0.sizeBytes > 0 }
            .sorted { $0.sizeBytes > $1.sizeBytes }
            .prefix(maxTiles)

        let indexed = Array(positive.enumerated())
        guard !indexed.isEmpty else { return [] }

        var result: [SpaceLensTreemapTile] = []
        partition(
            slice: indexed[...],
            x: 0,
            y: 0,
            width: width,
            height: height,
            into: &result
        )
        return result
    }

    private static func partition(
        slice: ArraySlice<(offset: Int, element: SpaceLensEntry)>,
        x: Double,
        y: Double,
        width: Double,
        height: Double,
        into output: inout [SpaceLensTreemapTile]
    ) {
        guard !slice.isEmpty, width > 0, height > 0 else { return }

        if slice.count == 1, let only = slice.first {
            output.append(
                SpaceLensTreemapTile(
                    entry: only.element,
                    x: x,
                    y: y,
                    width: width,
                    height: height,
                    colorIndex: only.offset
                )
            )
            return
        }

        let totalWeight = slice.reduce(Double(0)) { $0 + Double($1.element.sizeBytes) }
        guard totalWeight > 0 else { return }

        let targetHalf = totalWeight * 0.5
        var runningWeight = 0.0
        var splitOffset = slice.startIndex + 1

        for idx in slice.indices {
            runningWeight += Double(slice[idx].element.sizeBytes)
            splitOffset = idx + 1
            if runningWeight >= targetHalf || splitOffset >= slice.endIndex {
                break
            }
        }
        if splitOffset >= slice.endIndex {
            splitOffset = slice.endIndex - 1
        }

        let firstHalf = slice[slice.startIndex..<splitOffset]
        let secondHalf = slice[splitOffset..<slice.endIndex]
        let firstWeight = firstHalf.reduce(Double(0)) { $0 + Double($1.element.sizeBytes) }
        let ratio = min(0.95, max(0.05, firstWeight / totalWeight))

        if width >= height {
            let w1 = width * ratio
            let w2 = max(0, width - w1)
            partition(slice: firstHalf, x: x, y: y, width: w1, height: height, into: &output)
            partition(slice: secondHalf, x: x + w1, y: y, width: w2, height: height, into: &output)
        } else {
            let h1 = height * ratio
            let h2 = max(0, height - h1)
            partition(slice: firstHalf, x: x, y: y, width: width, height: h1, into: &output)
            partition(slice: secondHalf, x: x, y: y + h1, width: width, height: h2, into: &output)
        }
    }
}

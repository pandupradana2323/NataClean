import CryptoKit
import Foundation

public enum DuplicateMinSizeFilter: Int64, CaseIterable, Identifiable, Codable, Sendable {
    case over100KB = 100_000
    case over1MB = 1_000_000
    case over10MB = 10_000_000
    case over50MB = 50_000_000

    public var id: Int64 { rawValue }

    public var title: String {
        switch self {
        case .over100KB:
            return "> 100 KB"
        case .over1MB:
            return "> 1 MB"
        case .over10MB:
            return "> 10 MB"
        case .over50MB:
            return "> 50 MB"
        }
    }
}

public struct DuplicateFileEntry: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let url: URL
    public let name: String
    public let displayPath: String
    public let sizeBytes: Int64
    public let modifiedDate: Date?

    public init(
        id: UUID = UUID(),
        url: URL,
        name: String,
        displayPath: String,
        sizeBytes: Int64,
        modifiedDate: Date?
    ) {
        self.id = id
        self.url = url
        self.name = name
        self.displayPath = displayPath
        self.sizeBytes = sizeBytes
        self.modifiedDate = modifiedDate
    }
}

public struct DuplicateGroup: Identifiable, Hashable, Sendable {
    public let id: String
    public let contentSHA256: String
    public let fileSizeBytes: Int64
    public let files: [DuplicateFileEntry]

    public var wastedBytes: Int64 {
        guard files.count > 1 else { return 0 }
        return fileSizeBytes * Int64(files.count - 1)
    }

    public init(
        id: String,
        contentSHA256: String? = nil,
        fileSizeBytes: Int64,
        files: [DuplicateFileEntry]
    ) {
        self.id = id
        self.contentSHA256 = contentSHA256 ?? id
        self.fileSizeBytes = fileSizeBytes
        self.files = files
    }
}

public struct DuplicateFinderService: Sendable {
    private static let skippedDirectoryNames: Set<String> = [
        "node_modules",
        ".git",
        ".build",
        "DerivedData",
        "Pods",
        "venv",
        ".venv"
    ]

    private let trashHandler: (@Sendable (URL) throws -> Void)?

    public init(trashHandler: (@Sendable (URL) throws -> Void)? = nil) {
        self.trashHandler = trashHandler
    }

    public func scanDuplicates(
        roots: ScanRoots = .live,
        excludedPaths: Set<String> = [],
        minSizeBytes: Int64 = DuplicateMinSizeFilter.over1MB.rawValue,
        customDirectories: [URL]? = nil,
        onProgress: @escaping @Sendable (String) -> Void = { _ in }
    ) async -> [DuplicateGroup] {
        await Task.detached(priority: .userInitiated) {
            let fm = FileManager()
            let searchDirs = customDirectories ?? [roots.downloads, roots.desktop, roots.documents, roots.movies]
            onProgress("Mengumpulkan daftar file...")
            let sizeBuckets = Self.collectSizeBuckets(
                searchDirs: searchDirs,
                roots: roots,
                excludedPaths: excludedPaths,
                minSizeBytes: minSizeBytes,
                fileManager: fm
            )

            let candidateSizeBuckets = sizeBuckets.filter { $0.value.count >= 2 }
            if candidateSizeBuckets.isEmpty || Task.isCancelled {
                return []
            }

            onProgress("Membandingkan sidik jari file...")
            var partialBuckets: [String: [DuplicateFileEntry]] = [:]
            for (size, entries) in candidateSizeBuckets {
                if Task.isCancelled { break }
                for entry in entries {
                    if Task.isCancelled { break }
                    guard let partialHash = Self.partialSHA256Hex(url: entry.url, fileSize: size) else { continue }
                    let bucketKey = "\(size)::\(partialHash)"
                    partialBuckets[bucketKey, default: []].append(entry)
                }
            }

            let candidatePartialBuckets = partialBuckets.filter { $0.value.count >= 2 }
            if candidatePartialBuckets.isEmpty || Task.isCancelled {
                return []
            }

            onProgress("Memverifikasi hash SHA-256 penuh...")
            var fullHashBuckets: [String: [DuplicateFileEntry]] = [:]
            for (_, entries) in candidatePartialBuckets {
                if Task.isCancelled { break }
                for entry in entries {
                    if Task.isCancelled { break }
                    guard let fullHash = Self.fullSHA256Hex(url: entry.url) else { continue }
                    let key = "\(entry.sizeBytes)::\(fullHash)"
                    fullHashBuckets[key, default: []].append(entry)
                }
            }

            var groups: [DuplicateGroup] = []
            for (hashKey, entries) in fullHashBuckets where entries.count >= 2 {
                let sortedFiles = entries.sorted {
                    let d0 = $0.modifiedDate ?? .distantPast
                    let d1 = $1.modifiedDate ?? .distantPast
                    if d0 == d1 {
                        return $0.displayPath < $1.displayPath
                    }
                    return d0 < d1
                }
                let size = sortedFiles.first?.sizeBytes ?? 0
                let hashPart = hashKey.components(separatedBy: "::").last ?? hashKey
                groups.append(
                    DuplicateGroup(
                        id: hashPart,
                        contentSHA256: hashPart,
                        fileSizeBytes: size,
                        files: sortedFiles
                    )
                )
            }

            groups.sort { $0.wastedBytes > $1.wastedBytes }
            return groups
        }.value
    }

    public static func smartSelectedDuplicateIDs(
        groups: [DuplicateGroup],
        keepNewest: Bool = false
    ) -> Set<UUID> {
        var selected: Set<UUID> = []
        for group in groups where group.files.count >= 2 {
            let keepIndex = keepNewest ? (group.files.count - 1) : 0
            for (index, file) in group.files.enumerated() where index != keepIndex {
                selected.insert(file.id)
            }
        }
        return selected
    }

    public func removeDuplicates(
        selectedIDs: Set<UUID>,
        groups: [DuplicateGroup],
        mode: DeletionMode,
        roots: ScanRoots = .live,
        excludedPaths: Set<String> = [],
        customDirectories: [URL]? = nil,
        onProgress: @escaping @Sendable (Int, Int, String) -> Void = { _, _, _ in }
    ) async -> CleanResult {
        let customTrashHandler = self.trashHandler
        return await Task.detached(priority: .userInitiated) {
            let fm = FileManager()
            var filesToDelete: [DuplicateFileEntry] = []
            var failures: [CleanItemFailure] = []

            for group in groups {
                let selectedInGroup = group.files.filter { selectedIDs.contains($0.id) }
                guard !selectedInGroup.isEmpty else { continue }

                let keptCandidates: [DuplicateFileEntry]
                let targetCandidates: [DuplicateFileEntry]

                if selectedInGroup.count >= group.files.count, let protectedOriginal = group.files.first {
                    failures.append(
                        CleanItemFailure(
                            itemName: protectedOriginal.name,
                            path: protectedOriginal.displayPath,
                            reason: "Minimal 1 salinan asli dipertahankan demi keamanan."
                        )
                    )
                    keptCandidates = [protectedOriginal]
                    targetCandidates = selectedInGroup.filter { $0.id != protectedOriginal.id }
                } else {
                    keptCandidates = group.files.filter { !selectedIDs.contains($0.id) }
                    targetCandidates = selectedInGroup
                }

                guard !targetCandidates.isEmpty else { continue }

                let hasVerifiedKept = keptCandidates.contains {
                    Self.verifyFileMatches(
                        $0,
                        expectedSize: group.fileSizeBytes,
                        expectedSHA256: group.contentSHA256,
                        fileManager: fm
                    )
                }
                guard hasVerifiedKept else {
                    for target in targetCandidates {
                        failures.append(
                            CleanItemFailure(
                                itemName: target.name,
                                path: target.displayPath,
                                reason: "Verifikasi ulang duplikat gagal: salinan yang dipertahankan berubah atau dipindahkan. Silakan lakukan scan ulang."
                            )
                        )
                    }
                    continue
                }

                let allTargetsValid = targetCandidates.allSatisfy {
                    Self.verifyFileMatches(
                        $0,
                        expectedSize: group.fileSizeBytes,
                        expectedSHA256: group.contentSHA256,
                        fileManager: fm
                    )
                }
                guard allTargetsValid else {
                    for target in targetCandidates {
                        failures.append(
                            CleanItemFailure(
                                itemName: target.name,
                                path: target.displayPath,
                                reason: "Verifikasi ulang duplikat gagal: isi file target berubah sejak scan terakhir. Silakan lakukan scan ulang."
                            )
                        )
                    }
                    continue
                }

                filesToDelete.append(contentsOf: targetCandidates)
            }

            var cleanedCount = 0
            var freedBytes: Int64 = 0
            var trashedBytes: Int64 = 0
            let total = filesToDelete.count

            for (index, file) in filesToDelete.enumerated() {
                if Task.isCancelled { break }
                onProgress(index + 1, total, file.name)

                let validation: Result<Void, SafetyError>
                if let customDirectories {
                    validation = PathSafetyGuard.validateDuplicateDeletion(
                        url: file.url,
                        allowedRoots: customDirectories,
                        roots: roots,
                        excludedPaths: excludedPaths
                    )
                } else {
                    validation = PathSafetyGuard.validateDeletion(
                        itemURL: file.url,
                        category: .largeFiles,
                        roots: roots,
                        excludedPaths: excludedPaths
                    )
                }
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
                } catch {
                    failures.append(
                        CleanItemFailure(
                            itemName: file.name,
                            path: file.displayPath,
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

    private static func verifyFileMatches(
        _ file: DuplicateFileEntry,
        expectedSize: Int64,
        expectedSHA256: String,
        fileManager fm: FileManager
    ) -> Bool {
        guard !PathSafetyGuard.isSymbolicLink(file.url),
              fm.fileExists(atPath: file.url.path) else {
            return false
        }
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]
        guard let values = try? file.url.resourceValues(forKeys: keys),
              values.isSymbolicLink != true,
              values.isRegularFile == true,
              Int64(values.fileSize ?? -1) == expectedSize else {
            return false
        }
        return fullSHA256Hex(url: file.url) == expectedSHA256
    }

    private static func collectSizeBuckets(
        searchDirs: [URL],
        roots: ScanRoots,
        excludedPaths: Set<String>,
        minSizeBytes: Int64,
        fileManager fm: FileManager
    ) -> [Int64: [DuplicateFileEntry]] {
        let keys: [URLResourceKey] = [
            .isRegularFileKey,
            .isDirectoryKey,
            .isPackageKey,
            .isSymbolicLinkKey,
            .fileSizeKey,
            .contentModificationDateKey
        ]

        var sizeBuckets: [Int64: [DuplicateFileEntry]] = [:]
        var seenCanonicalPaths: Set<String> = []

        for dir in searchDirs {
            if Task.isCancelled { break }
            guard fm.fileExists(atPath: dir.path) else { continue }
            guard let enumerator = fm.enumerator(
                at: dir,
                includingPropertiesForKeys: keys,
                options: [.skipsHiddenFiles],
                errorHandler: { _, _ in true }
            ) else {
                continue
            }

            for case let fileURL as URL in enumerator {
                if Task.isCancelled { break }
                let values = try? fileURL.resourceValues(forKeys: Set(keys))

                if values?.isSymbolicLink == true || PathSafetyGuard.isSymbolicLink(fileURL) {
                    if values?.isDirectory == true {
                        enumerator.skipDescendants()
                    }
                    continue
                }

                if PathSafetyGuard.isExcluded(url: fileURL, excludedPaths: excludedPaths) {
                    if values?.isDirectory == true {
                        enumerator.skipDescendants()
                    }
                    continue
                }

                if values?.isDirectory == true {
                    if values?.isPackage == true || skippedDirectoryNames.contains(fileURL.lastPathComponent) {
                        enumerator.skipDescendants()
                    }
                    continue
                }

                guard values?.isRegularFile == true else { continue }
                let fileSize = Int64(values?.fileSize ?? 0)
                guard fileSize >= minSizeBytes else { continue }

                let canonical = PathSafetyGuard.canonicalParentAndLeaf(fileURL)
                guard !seenCanonicalPaths.contains(canonical) else { continue }
                seenCanonicalPaths.insert(canonical)

                let entry = DuplicateFileEntry(
                    url: fileURL,
                    name: fileURL.lastPathComponent,
                    displayPath: roots.displayPath(for: fileURL),
                    sizeBytes: fileSize,
                    modifiedDate: values?.contentModificationDate
                )
                sizeBuckets[fileSize, default: []].append(entry)
            }
        }

        return sizeBuckets
    }

    private static func partialSHA256Hex(url: URL, fileSize: Int64) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }

        let chunkSize = 4096
        var hasher = SHA256()

        guard let head = try? handle.read(upToCount: chunkSize) else { return nil }
        hasher.update(data: head)

        if fileSize > Int64(chunkSize) {
            let tailOffset = UInt64(max(0, fileSize - Int64(chunkSize)))
            try? handle.seek(toOffset: tailOffset)
            if let tail = try? handle.read(upToCount: chunkSize) {
                hasher.update(data: tail)
            }
        }

        let digest = hasher.finalize()
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private static func fullSHA256Hex(url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }

        let bufferSize = 65_536
        var hasher = SHA256()
        while true {
            if Task.isCancelled { return nil }
            let chunk: Data?
            do {
                chunk = try handle.read(upToCount: bufferSize)
            } catch {
                return nil
            }
            guard let chunk, !chunk.isEmpty else { break }
            hasher.update(data: chunk)
        }

        let digest = hasher.finalize()
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}

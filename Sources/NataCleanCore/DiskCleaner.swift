import Foundation

public struct DiskCleaner: Sendable {
    public init() {}

    public func clean(
        items: [ScannedItem],
        mode: DeletionMode,
        roots: ScanRoots = .live,
        excludedPaths: Set<String> = [],
        onProgress: @escaping @Sendable (Int, Int, String) -> Void = { _, _, _ in }
    ) async -> CleanResult {
        let standardItems = items.filter { !$0.requiresAdminPrivilege }
        let adminItems = items.filter { $0.requiresAdminPrivilege }
        let total = items.count

        let standardResult = await Task.detached(priority: .userInitiated) {
            let fm = FileManager()
            var cleanedCount = 0
            var freedBytes: Int64 = 0
            var failures: [CleanItemFailure] = []

            for (index, item) in standardItems.enumerated() {
                if Task.isCancelled { break }
                onProgress(index + 1, total, item.name)

                let validation = PathSafetyGuard.validateDeletion(
                    itemURL: item.url,
                    category: item.category,
                    roots: roots,
                    excludedPaths: excludedPaths
                )

                if case .failure(let safetyError) = validation {
                    failures.append(
                        CleanItemFailure(
                            itemName: item.name,
                            path: item.displayPath,
                            reason: safetyError.localizedDescription
                        )
                    )
                    continue
                }

                do {
                    if mode == .permanent || item.requiresPermanentDelete {
                        try fm.removeItem(at: item.url)
                    } else {
                        try fm.trashItem(at: item.url, resultingItemURL: nil)
                    }
                    cleanedCount += 1
                    freedBytes += max(0, item.sizeBytes)
                } catch {
                    failures.append(
                        CleanItemFailure(
                            itemName: item.name,
                            path: item.displayPath,
                            reason: error.localizedDescription
                        )
                    )
                }
            }

            return CleanResult(
                cleanedCount: cleanedCount,
                freedBytes: freedBytes,
                mode: mode,
                failures: failures,
                timestamp: Date()
            )
        }.value

        if adminItems.isEmpty || Task.isCancelled {
            return standardResult
        }

        onProgress(standardItems.count + 1, total, "Meminta izin Administrator...")
        let adminResult = await PrivilegedSystemCleaner.cleanPrivileged(
            items: adminItems,
            roots: roots,
            excludedPaths: excludedPaths
        )

        return CleanResult(
            cleanedCount: standardResult.cleanedCount + adminResult.cleanedCount,
            freedBytes: standardResult.freedBytes + adminResult.freedBytes,
            mode: mode,
            failures: standardResult.failures + adminResult.failures,
            timestamp: Date()
        )
    }
}

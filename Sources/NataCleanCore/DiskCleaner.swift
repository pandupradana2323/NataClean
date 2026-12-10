import Foundation

public struct DiskCleaner: Sendable {
    private let trashHandler: (@Sendable (URL) throws -> Void)?

    public init(trashHandler: (@Sendable (URL) throws -> Void)? = nil) {
        self.trashHandler = trashHandler
    }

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
        let customTrashHandler = self.trashHandler

        let standardResult = await Task.detached(priority: .userInitiated) {
            let fm = FileManager()
            var cleanedCount = 0
            var freedBytes: Int64 = 0
            var trashedBytes: Int64 = 0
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
                        freedBytes += max(0, item.sizeBytes)
                    } else {
                        if let customTrashHandler {
                            try customTrashHandler(item.url)
                        } else {
                            try fm.trashItem(at: item.url, resultingItemURL: nil)
                        }
                        trashedBytes += max(0, item.sizeBytes)
                    }
                    cleanedCount += 1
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
                trashedBytes: trashedBytes,
                mode: mode,
                failures: failures,
                timestamp: Date()
            )
        }.value

        if adminItems.isEmpty || Task.isCancelled {
            return standardResult
        }

        onProgress(standardItems.count + 1, total, L10n.tr("Meminta izin Administrator...", "Requesting Administrator permission..."))
        let adminResult = await PrivilegedSystemCleaner.cleanPrivileged(
            items: adminItems,
            roots: roots,
            excludedPaths: excludedPaths
        )

        return CleanResult(
            cleanedCount: standardResult.cleanedCount + adminResult.cleanedCount,
            freedBytes: standardResult.freedBytes + adminResult.freedBytes,
            trashedBytes: standardResult.trashedBytes + adminResult.trashedBytes,
            mode: mode,
            failures: standardResult.failures + adminResult.failures,
            timestamp: Date()
        )
    }
}

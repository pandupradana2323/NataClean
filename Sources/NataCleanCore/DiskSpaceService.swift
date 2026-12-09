import Foundation

public enum DiskSpaceService {
    public static func currentDiskSpace() -> DiskSpaceInfo {
        let rootURL = URL(fileURLWithPath: "/")
        let keys: Set<URLResourceKey> = [
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeAvailableCapacityKey
        ]

        guard let values = try? rootURL.resourceValues(forKeys: keys),
              let total = values.volumeTotalCapacity,
              total > 0 else {
            return .empty
        }

        let totalBytes = Int64(total)
        let availableBytes: Int64
        if let important = values.volumeAvailableCapacityForImportantUsage, important > 0 {
            availableBytes = important
        } else if let regular = values.volumeAvailableCapacity {
            availableBytes = Int64(regular)
        } else {
            availableBytes = 0
        }

        let usedBytes = max(0, totalBytes - availableBytes)
        let fraction = min(1.0, max(0.0, Double(usedBytes) / Double(totalBytes)))
        return DiskSpaceInfo(
            totalBytes: totalBytes,
            availableBytes: availableBytes,
            usedBytes: usedBytes,
            usedFraction: fraction
        )
    }

    public static func needsFullDiskAccessHint(roots: ScanRoots = .live) -> Bool {
        let fm = FileManager.default
        guard fm.fileExists(atPath: roots.trash.path) else {
            return false
        }
        do {
            _ = try fm.contentsOfDirectory(
                at: roots.trash,
                includingPropertiesForKeys: nil,
                options: []
            )
            return false
        } catch let error as NSError {
            return isPermissionError(error)
        }
    }

    public static func isPermissionError(_ error: NSError) -> Bool {
        if error.domain == NSCocoaErrorDomain &&
            (error.code == NSFileReadNoPermissionError || error.code == NSFileWriteNoPermissionError) {
            return true
        }
        if error.domain == NSPOSIXErrorDomain && (error.code == Int(EPERM) || error.code == Int(EACCES)) {
            return true
        }
        if let underlying = error.userInfo[NSUnderlyingErrorKey] as? NSError {
            return isPermissionError(underlying)
        }
        return false
    }
}

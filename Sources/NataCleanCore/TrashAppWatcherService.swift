import Foundation

public struct TrashedAppDetection: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let appName: String
    public let bundleIdentifier: String?
    public let trashedAppURL: URL
    public let leftoverFiles: [AppRelatedFile]
    public let totalLeftoverBytes: Int64
    public let detectedAt: Date

    public init(
        id: UUID = UUID(),
        appName: String,
        bundleIdentifier: String?,
        trashedAppURL: URL,
        leftoverFiles: [AppRelatedFile],
        totalLeftoverBytes: Int64,
        detectedAt: Date = Date()
    ) {
        self.id = id
        self.appName = appName
        self.bundleIdentifier = bundleIdentifier
        self.trashedAppURL = trashedAppURL
        self.leftoverFiles = leftoverFiles
        self.totalLeftoverBytes = totalLeftoverBytes
        self.detectedAt = detectedAt
    }
}

public actor TrashAppDetector {
    private var knownTrashedAppPaths: Set<String> = []
    private var hasSeeded = false

    public init() {}

    public func seedExistingTrash(roots: ScanRoots = .live) {
        let fm = FileManager()
        guard fm.fileExists(atPath: roots.trash.path),
              let entries = try? fm.contentsOfDirectory(
                  at: roots.trash,
                  includingPropertiesForKeys: [.isSymbolicLinkKey],
                  options: [.skipsHiddenFiles]
              ) else {
            hasSeeded = true
            return
        }

        for entry in entries where entry.pathExtension.lowercased() == "app" {
            let canonical = PathSafetyGuard.canonicalParentAndLeaf(entry)
            knownTrashedAppPaths.insert(canonical)
        }
        hasSeeded = true
    }

    public func checkForNewlyTrashedApps(roots: ScanRoots = .live) -> [TrashedAppDetection] {
        if !hasSeeded {
            seedExistingTrash(roots: roots)
            return []
        }

        let fm = FileManager()
        guard fm.fileExists(atPath: roots.trash.path),
              let entries = try? fm.contentsOfDirectory(
                  at: roots.trash,
                  includingPropertiesForKeys: [.isSymbolicLinkKey],
                  options: [.skipsHiddenFiles]
              ) else {
            return []
        }

        var detections: [TrashedAppDetection] = []
        var currentPaths: Set<String> = []

        for entry in entries {
            guard entry.pathExtension.lowercased() == "app" else { continue }
            let canonical = PathSafetyGuard.canonicalParentAndLeaf(entry)
            currentPaths.insert(canonical)

            if knownTrashedAppPaths.contains(canonical) {
                continue
            }
            knownTrashedAppPaths.insert(canonical)

            guard !PathSafetyGuard.isSymbolicLink(entry) else { continue }
            let fallbackName = entry.deletingPathExtension().lastPathComponent
            if fallbackName.lowercased() == "nataclean" { continue }

            let plist = AppUninstallerService.readInfoPlist(for: entry)
            let bundleID = (plist?["CFBundleIdentifier"] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines)

            if let bundleID {
                let lowerID = bundleID.lowercased()
                if lowerID.hasPrefix("com.apple.") || lowerID == "com.nataclean.app" {
                    continue
                }
            }

            let displayName = (plist?["CFBundleDisplayName"] as? String)
                ?? (plist?["CFBundleName"] as? String)
                ?? fallbackName

            let leftovers = AppUninstallerService.findRelatedFilesForApp(
                appName: displayName,
                bundleFileName: fallbackName,
                bundleID: bundleID,
                roots: roots,
                fileManager: fm
            )

            guard !leftovers.isEmpty else { continue }

            let totalBytes = leftovers.reduce(Int64(0)) { $0 + $1.sizeBytes }
            detections.append(
                TrashedAppDetection(
                    appName: displayName,
                    bundleIdentifier: bundleID,
                    trashedAppURL: entry,
                    leftoverFiles: leftovers,
                    totalLeftoverBytes: totalBytes
                )
            )
        }

        // Prune paths no longer in Trash so re-trashing a re-installed app works cleanly
        knownTrashedAppPaths = knownTrashedAppPaths.intersection(currentPaths)
        return detections
    }
}

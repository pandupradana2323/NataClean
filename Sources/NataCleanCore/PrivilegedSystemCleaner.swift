import Foundation

public enum PrivilegedSystemCleaner {
    public struct PreparedBatch: Sendable {
        public let command: String?
        public let validItems: [ScannedItem]
        public let failures: [CleanItemFailure]
    }

    public static func shellEscape(_ value: String) -> String {
        let escaped = value.replacingOccurrences(of: "'", with: "'\\''")
        return "'\(escaped)'"
    }

    public static func buildShellCommand(
        items: [ScannedItem],
        roots: ScanRoots,
        excludedPaths: Set<String>
    ) -> PreparedBatch {
        var commands: [String] = []
        var validItems: [ScannedItem] = []
        var failures: [CleanItemFailure] = []

        for item in items {
            switch item.kind {
            case .timeMachineSnapshot(let dateString):
                guard PathSafetyGuard.isValidSnapshotDateString(dateString) else {
                    failures.append(
                        CleanItemFailure(
                            itemName: item.name,
                            path: item.displayPath,
                            reason: SafetyError.invalidSnapshotIdentifier.localizedDescription
                        )
                    )
                    continue
                }
                commands.append("/usr/bin/tmutil deletelocalsnapshots \(shellEscape(dateString))")
                validItems.append(item)

            case .filesystem:
                let validation = PathSafetyGuard.validateDeletion(
                    itemURL: item.url,
                    category: .systemDeepClean,
                    roots: roots,
                    excludedPaths: excludedPaths
                )
                if case .failure(let error) = validation {
                    failures.append(
                        CleanItemFailure(
                            itemName: item.name,
                            path: item.displayPath,
                            reason: error.localizedDescription
                        )
                    )
                    continue
                }
                let canonical = PathSafetyGuard.canonicalParentAndLeaf(item.url)
                commands.append("/bin/rm -rf -- \(shellEscape(canonical))")
                validItems.append(item)
            }
        }

        let combined = commands.isEmpty ? nil : commands.joined(separator: "; ")
        return PreparedBatch(command: combined, validItems: validItems, failures: failures)
    }

    public static func cleanPrivileged(
        items: [ScannedItem],
        roots: ScanRoots,
        excludedPaths: Set<String>
    ) async -> CleanResult {
        await Task.detached(priority: .userInitiated) {
            let prepared = buildShellCommand(items: items, roots: roots, excludedPaths: excludedPaths)
            guard let command = prepared.command, !prepared.validItems.isEmpty else {
                return CleanResult(
                    cleanedCount: 0,
                    freedBytes: 0,
                    mode: .permanent,
                    failures: prepared.failures,
                    timestamp: Date()
                )
            }

            let execResult = runAdminShellScript(command)
            switch execResult {
            case .success:
                let freed = prepared.validItems.reduce(Int64(0)) { $0 + max(0, $1.sizeBytes) }
                return CleanResult(
                    cleanedCount: prepared.validItems.count,
                    freedBytes: freed,
                    mode: .permanent,
                    failures: prepared.failures,
                    timestamp: Date()
                )
            case .failure(let error):
                var allFailures = prepared.failures
                for item in prepared.validItems {
                    allFailures.append(
                        CleanItemFailure(
                            itemName: item.name,
                            path: item.displayPath,
                            reason: error.localizedDescription
                        )
                    )
                }
                return CleanResult(
                    cleanedCount: 0,
                    freedBytes: 0,
                    mode: .permanent,
                    failures: allFailures,
                    timestamp: Date()
                )
            }
        }.value
    }

    public static func thinLocalSnapshots(targetBytes: Int64 = 10_000_000_000) async -> Result<String, Error> {
        await Task.detached(priority: .userInitiated) {
            let safeTarget = max(1_000_000_000, targetBytes)
            let command = "/usr/bin/tmutil thinlocalsnapshots / \(safeTarget) 4"
            return runAdminShellScript(command)
        }.value
    }

    public static func purgeMemory() async -> Result<String, Error> {
        await Task.detached(priority: .userInitiated) {
            runAdminShellScript("/usr/sbin/purge")
        }.value
    }

    public static func buildBoostShellCommand(
        purgeMemory: Bool,
        flushDNSCache: Bool,
        thinSnapshots: Bool
    ) -> String? {
        var parts: [String] = []
        if purgeMemory {
            parts.append("/usr/sbin/purge")
        }
        if flushDNSCache {
            parts.append("/usr/bin/dscacheutil -flushcache && /usr/bin/killall -HUP mDNSResponder")
        }
        if thinSnapshots {
            parts.append("/usr/bin/tmutil thinlocalsnapshots / 5000000000 4")
        }
        return parts.isEmpty ? nil : parts.joined(separator: "; ")
    }

    public static func runSystemBoost(
        purgeMemory: Bool,
        flushDNSCache: Bool,
        thinSnapshots: Bool
    ) async -> Result<String, Error> {
        await Task.detached(priority: .userInitiated) {
            guard let command = buildBoostShellCommand(
                purgeMemory: purgeMemory,
                flushDNSCache: flushDNSCache,
                thinSnapshots: thinSnapshots
            ) else {
                return .success("")
            }
            return runAdminShellScript(command)
        }.value
    }

    public static func buildMaintenanceShellCommand(for action: MaintenanceAction) -> String? {
        switch action {
        case .rebuildSpotlightIndex:
            return "/usr/bin/mdutil -E /"
        case .rebuildLaunchServices, .flushFontCache:
            return nil
        }
    }

    public static func runMaintenanceAction(_ action: MaintenanceAction) async -> Result<String, Error> {
        await Task.detached(priority: .userInitiated) {
            guard let command = buildMaintenanceShellCommand(for: action) else {
                return .success("")
            }
            return runAdminShellScript(command)
        }.value
    }

    public static func setSystemLaunchAgentEnabled(
        label: String,
        plistURL: URL,
        enabled: Bool
    ) async -> Result<String, Error> {
        await Task.detached(priority: .userInitiated) {
            if PathSafetyGuard.isSymbolicLink(plistURL) {
                return .failure(SafetyError.symlinkRejected)
            }
            let parentCanonical = PathSafetyGuard.canonicalPath(plistURL.deletingLastPathComponent())
            let systemLaunchAgentsCanonical = PathSafetyGuard.canonicalPath(
                URL(fileURLWithPath: "/Library/LaunchAgents", isDirectory: true)
            )
            guard parentCanonical == systemLaunchAgentsCanonical,
                  plistURL.pathExtension.lowercased() == "plist" else {
                return .failure(SafetyError.outsideAllowedRoot)
            }

            let trimmedLabel = label.trimmingCharacters(in: .whitespacesAndNewlines)
            let lowerLabel = trimmedLabel.lowercased()
            let allowedChars = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._-")
            guard !trimmedLabel.isEmpty,
                  !lowerLabel.hasPrefix("com.apple."),
                  !lowerLabel.hasPrefix("com.nataclean."),
                  trimmedLabel.unicodeScalars.allSatisfy({ allowedChars.contains($0) }) else {
                return .failure(SafetyError.protectedApplicationOrSystemEntry)
            }

            let plistCanonical = PathSafetyGuard.canonicalParentAndLeaf(plistURL)
            let targetLabel = shellEscape("system/\(trimmedLabel)")
            let escapedPlist = shellEscape(plistCanonical)
            let command: String
            if enabled {
                command = "/bin/launchctl enable \(targetLabel); /bin/launchctl bootstrap system \(escapedPlist) 2>/dev/null || true"
            } else {
                command = "/bin/launchctl disable \(targetLabel); /bin/launchctl bootout system \(escapedPlist) 2>/dev/null || true"
            }
            return runAdminShellScript(command)
        }.value
    }

    public struct AppBundleBatch: Sendable {
        public let command: String?
        public let validURLs: [URL]
        public let failures: [CleanItemFailure]
    }

    public static func buildRemoveAppBundlesShellCommand(
        urls: [URL],
        roots: ScanRoots,
        excludedPaths: Set<String>
    ) -> AppBundleBatch {
        var commands: [String] = []
        var validURLs: [URL] = []
        var failures: [CleanItemFailure] = []

        for url in urls {
            let validation = PathSafetyGuard.validateAppUninstallFile(
                url: url,
                kind: .appBundle,
                roots: roots,
                excludedPaths: excludedPaths
            )
            if case .failure(let safetyError) = validation {
                failures.append(
                    CleanItemFailure(
                        itemName: url.lastPathComponent,
                        path: roots.displayPath(for: url),
                        reason: safetyError.localizedDescription
                    )
                )
                continue
            }
            let canonical = PathSafetyGuard.canonicalParentAndLeaf(url)
            commands.append("/bin/rm -rf -- \(shellEscape(canonical))")
            validURLs.append(url)
        }

        let combined = commands.isEmpty ? nil : commands.joined(separator: "; ")
        return AppBundleBatch(command: combined, validURLs: validURLs, failures: failures)
    }

    public static func buildTrashAppBundlesShellCommand(
        urls: [URL],
        roots: ScanRoots,
        excludedPaths: Set<String>
    ) -> AppBundleBatch {
        var commands: [String] = []
        var validURLs: [URL] = []
        var failures: [CleanItemFailure] = []

        let trashCanonical = PathSafetyGuard.canonicalPath(roots.trash)
        guard !trashCanonical.isEmpty, trashCanonical != "/" else {
            let err = SafetyError.outsideAllowedRoot.localizedDescription
            for url in urls {
                failures.append(
                    CleanItemFailure(
                        itemName: url.lastPathComponent,
                        path: roots.displayPath(for: url),
                        reason: err
                    )
                )
            }
            return AppBundleBatch(command: nil, validURLs: [], failures: failures)
        }

        let escapedTrash = shellEscape(trashCanonical)
        var needsMkdir = true

        for url in urls {
            let validation = PathSafetyGuard.validateAppUninstallFile(
                url: url,
                kind: .appBundle,
                roots: roots,
                excludedPaths: excludedPaths
            )
            if case .failure(let safetyError) = validation {
                failures.append(
                    CleanItemFailure(
                        itemName: url.lastPathComponent,
                        path: roots.displayPath(for: url),
                        reason: safetyError.localizedDescription
                    )
                )
                continue
            }

            let srcCanonical = PathSafetyGuard.canonicalParentAndLeaf(url)
            let baseName = url.deletingPathExtension().lastPathComponent
            let ext = url.pathExtension
            let escapedSrc = shellEscape(srcCanonical)
            let escapedFullName = shellEscape(url.lastPathComponent)
            let escapedStem = shellEscape(baseName)
            let escapedExt = shellEscape(ext)

            var steps: [String] = []
            if needsMkdir {
                steps.append("/bin/mkdir -p -- \(escapedTrash)")
                needsMkdir = false
            }
            // Collision-safe move to Trash without deleting or overwriting existing items
            let moveSnippet = """
            SRC=\(escapedSrc); DEST_DIR=\(escapedTrash); DEST="$DEST_DIR/"\(escapedFullName); \
            if [ -e "$DEST" ]; then DEST="$DEST_DIR/"\(escapedStem)"-$(/bin/date +%s)-$$."\(escapedExt); fi; \
            /bin/mv -- "$SRC" "$DEST"
            """
            steps.append(moveSnippet)
            commands.append(steps.joined(separator: " && "))
            validURLs.append(url)
        }

        let combined = commands.isEmpty ? nil : commands.joined(separator: " && ")
        return AppBundleBatch(command: combined, validURLs: validURLs, failures: failures)
    }

    public static func removeValidatedAppBundles(
        _ urls: [URL],
        roots: ScanRoots = .live,
        excludedPaths: Set<String> = []
    ) async -> Result<Void, Error> {
        await Task.detached(priority: .userInitiated) {
            guard !urls.isEmpty else { return .success(()) }
            let batch = buildRemoveAppBundlesShellCommand(urls: urls, roots: roots, excludedPaths: excludedPaths)
            if let firstFailure = batch.failures.first {
                return .failure(
                    NSError(
                        domain: "PrivilegedSystemCleaner",
                        code: 1,
                        userInfo: [NSLocalizedDescriptionKey: firstFailure.reason]
                    )
                )
            }
            guard let command = batch.command else { return .success(()) }
            return runAdminShellScript(command).map { _ in () }
        }.value
    }

    public static func trashValidatedAppBundles(
        _ urls: [URL],
        roots: ScanRoots = .live,
        excludedPaths: Set<String> = []
    ) async -> Result<Void, Error> {
        await Task.detached(priority: .userInitiated) {
            guard !urls.isEmpty else { return .success(()) }
            let batch = buildTrashAppBundlesShellCommand(urls: urls, roots: roots, excludedPaths: excludedPaths)
            if let firstFailure = batch.failures.first {
                return .failure(
                    NSError(
                        domain: "PrivilegedSystemCleaner",
                        code: 1,
                        userInfo: [NSLocalizedDescriptionKey: firstFailure.reason]
                    )
                )
            }
            guard let command = batch.command else { return .success(()) }
            return runAdminShellScript(command).map { _ in () }
        }.value
    }

    private static func runAdminShellScript(_ shellCommand: String) -> Result<String, Error> {
        let res = ProcessRunner.run(
            executable: "/usr/bin/osascript",
            arguments: [
                "-e", "on run argv",
                "-e", "do shell script (item 1 of argv) with administrator privileges",
                "-e", "end run",
                shellCommand
            ],
            timeoutSeconds: nil
        )
        if let launchError = res.launchError {
            return .failure(launchError)
        }

        let stdout = String(data: res.stdout, encoding: .utf8) ?? ""
        let stderr = String(data: res.stderr, encoding: .utf8) ?? ""

        if res.exitCode == 0 {
            return .success(stdout.trimmingCharacters(in: .whitespacesAndNewlines))
        }

        let lowerErr = stderr.lowercased()
        if lowerErr.contains("-128") || lowerErr.contains("user canceled") || lowerErr.contains("user cancelled") {
            return .failure(
                NSError(
                    domain: "PrivilegedSystemCleaner",
                    code: -128,
                    userInfo: [NSLocalizedDescriptionKey: L10n.tr("Dibatalkan oleh pengguna.", "Cancelled by user.")]
                )
            )
        }

        let msg = stderr.trimmingCharacters(in: .whitespacesAndNewlines)
        return .failure(
            NSError(
                domain: "PrivilegedSystemCleaner",
                code: Int(res.exitCode),
                userInfo: [NSLocalizedDescriptionKey: msg.isEmpty ? L10n.tr("Gagal menjalankan perintah administrator.", "Failed to run administrator command.") : msg]
            )
        )
    }
}

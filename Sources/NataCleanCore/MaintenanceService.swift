import Foundation

public enum MaintenanceAction: String, CaseIterable, Identifiable, Sendable {
    case rebuildLaunchServices
    case flushFontCache
    case rebuildSpotlightIndex

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .rebuildLaunchServices:
            return L10n.tr("Rebuild Launch Services", "Rebuild Launch Services")
        case .flushFontCache:
            return L10n.tr("Bersihkan Cache Font", "Flush Font Cache")
        case .rebuildSpotlightIndex:
            return L10n.tr("Indeks Ulang Spotlight", "Rebuild Spotlight Index")
        }
    }

    public var descriptionText: String {
        switch self {
        case .rebuildLaunchServices:
            return L10n.tr(
                "Memperbaiki menu klik kanan \"Open With\" yang ganda atau ikon aplikasi usang.",
                "Fixes duplicate \"Open With\" context menu items and stale app icons."
            )
        case .flushFontCache:
            return L10n.tr(
                "Menghapus database cache font pengguna (atsutil) untuk mengatasi font rusak/macet.",
                "Clears the user font cache database (atsutil) to fix corrupted or stuck fonts."
            )
        case .rebuildSpotlightIndex:
            return L10n.tr(
                "Menghapus & membangun ulang indeks pencarian Spotlight pada disk utama. Pencarian mungkin melambat sementara.",
                "Erases and rebuilds the Spotlight search index on the main volume. Search may temporarily slow down."
            )
        }
    }

    public var systemImage: String {
        switch self {
        case .rebuildLaunchServices:
            return "square.stack.3d.up"
        case .flushFontCache:
            return "textformat"
        case .rebuildSpotlightIndex:
            return "magnifyingglass.circle"
        }
    }

    public var requiresAdminPrivilege: Bool {
        self == .rebuildSpotlightIndex
    }

    public var confirmationMessage: String {
        switch self {
        case .rebuildLaunchServices:
            return L10n.tr(
                "Database Launch Services akan dirapikan ulang di latar belakang.",
                "The Launch Services database will be cleaned and rebuilt in the background."
            )
        case .flushFontCache:
            return L10n.tr(
                "Cache font pengguna akan dihapus dan dibuat ulang otomatis oleh macOS.",
                "User font caches will be cleared and automatically rebuilt by macOS."
            )
        case .rebuildSpotlightIndex:
            return L10n.tr(
                "Spotlight akan mengindeks ulang Macintosh HD dari awal (memerlukan izin Administrator).",
                "Spotlight will re-index Macintosh HD from scratch (requires Administrator permission)."
            )
        }
    }
}

public struct MaintenanceActionResult: Sendable {
    public let action: MaintenanceAction
    public let succeeded: Bool
    public let message: String
    public let wasCancelled: Bool
    public let timestamp: Date

    public init(
        action: MaintenanceAction,
        succeeded: Bool,
        message: String,
        wasCancelled: Bool = false,
        timestamp: Date = Date()
    ) {
        self.action = action
        self.succeeded = succeeded
        self.message = message
        self.wasCancelled = wasCancelled
        self.timestamp = timestamp
    }
}

public struct SleepAssertionInfo: Identifiable, Hashable, Sendable {
    public let id: String
    public let pid: Int32
    public let processName: String
    public let durationText: String
    public let assertionType: String
    public let reason: String
    public let preventsSleep: Bool
    public let isProtectedSystemProcess: Bool

    public init(
        id: String,
        pid: Int32,
        processName: String,
        durationText: String,
        assertionType: String,
        reason: String,
        preventsSleep: Bool,
        isProtectedSystemProcess: Bool
    ) {
        self.id = id
        self.pid = pid
        self.processName = processName
        self.durationText = durationText
        self.assertionType = assertionType
        self.reason = reason
        self.preventsSleep = preventsSleep
        self.isProtectedSystemProcess = isProtectedSystemProcess
    }
}

public enum MaintenanceService {
    private static let sleepBlockingTypes: Set<String> = [
        "PreventUserIdleSystemSleep",
        "PreventUserIdleDisplaySleep",
        "PreventSystemSleep",
        "PreventSystemSleepSecurityIndicator",
        "NoIdleSleepAssertion",
        "NoDisplaySleepAssertion"
    ]

    private static let protectedAssertionProcesses: Set<String> = [
        "powerd",
        "windowserver",
        "loginwindow",
        "kernel_task",
        "launchd",
        "coreaudiod",
        "bluetoothd",
        "mds",
        "mds_stores",
        "finder",
        "dock",
        "systemuiserver",
        "nataclean",
        "sharingd",
        "backupd",
        "cloudd"
    ]

    public static func runAction(_ action: MaintenanceAction) async -> MaintenanceActionResult {
        switch action {
        case .rebuildLaunchServices:
            return await runNonAdmin(
                action: action,
                executable: "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister",
                arguments: ["-gc", "-r", "-apps", "u,l"],
                timeoutSeconds: 30,
                successMessage: L10n.tr(
                    "Database Launch Services berhasil dirapikan.",
                    "Launch Services database rebuilt successfully."
                )
            )
        case .flushFontCache:
            return await runNonAdmin(
                action: action,
                executable: "/usr/bin/atsutil",
                arguments: ["databases", "-removeUser"],
                timeoutSeconds: 15,
                successMessage: L10n.tr(
                    "Cache font pengguna berhasil dibersihkan.",
                    "User font cache flushed successfully."
                )
            )
        case .rebuildSpotlightIndex:
            let outcome = await PrivilegedSystemCleaner.runMaintenanceAction(action)
            switch outcome {
            case .success:
                return MaintenanceActionResult(
                    action: action,
                    succeeded: true,
                    message: L10n.tr(
                        "Spotlight mulai mengindeks ulang Macintosh HD.",
                        "Spotlight started re-indexing Macintosh HD."
                    )
                )
            case .failure(let error):
                let nsError = error as NSError
                return MaintenanceActionResult(
                    action: action,
                    succeeded: false,
                    message: error.localizedDescription,
                    wasCancelled: nsError.code == -128
                )
            }
        }
    }

    public static func fetchSleepAssertions() async -> [SleepAssertionInfo] {
        await Task.detached(priority: .userInitiated) {
            let res = ProcessRunner.run(
                executable: "/usr/bin/pmset",
                arguments: ["-g", "assertions"],
                timeoutSeconds: 10
            )
            guard res.launchError == nil, !res.timedOut, res.exitCode == 0 else {
                return []
            }
            let output = String(data: res.stdout, encoding: .utf8) ?? ""
            return parseSleepAssertions(output: output)
        }.value
    }

    public static func parseSleepAssertions(
        output: String,
        currentPID: Int32 = ProcessInfo.processInfo.processIdentifier
    ) -> [SleepAssertionInfo] {
        var results: [SleepAssertionInfo] = []
        var inOwningSection = false
        var occurrenceCounter: [String: Int] = [:]

        for rawLine in output.components(separatedBy: .newlines) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }

            if trimmed.hasPrefix("Listed by owning process:") {
                inOwningSection = true
                continue
            }
            if trimmed.hasPrefix("Kernel Assertions:") || trimmed.hasPrefix("No kernel assertions") {
                inOwningSection = false
                continue
            }
            guard inOwningSection || trimmed.hasPrefix("pid ") else { continue }
            guard trimmed.hasPrefix("pid ") else { continue }

            guard let parsed = parseOwningAssertionLine(trimmed, currentPID: currentPID, counter: &occurrenceCounter) else {
                continue
            }
            results.append(parsed)
        }

        results.sort { lhs, rhs in
            if lhs.preventsSleep != rhs.preventsSleep {
                return lhs.preventsSleep && !rhs.preventsSleep
            }
            if lhs.isProtectedSystemProcess != rhs.isProtectedSystemProcess {
                return !lhs.isProtectedSystemProcess && rhs.isProtectedSystemProcess
            }
            return lhs.pid < rhs.pid
        }
        return results
    }

    private static func parseOwningAssertionLine(
        _ line: String,
        currentPID: Int32,
        counter: inout [String: Int]
    ) -> SleepAssertionInfo? {
        // Expected format:
        // pid 360(powerd): [0x0000003900018008] 01:03:08 PreventUserIdleSystemSleep named: "Reason"
        guard let openParen = line.firstIndex(of: "("),
              let closeColon = line.range(of: "): ", range: openParen..<line.endIndex) else {
            return nil
        }
        let pidSlice = line[line.index(line.startIndex, offsetBy: 4)..<openParen]
        guard let pid = Int32(pidSlice.trimmingCharacters(in: .whitespaces)) else {
            return nil
        }

        let processName = String(line[line.index(after: openParen)..<closeColon.lowerBound])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !processName.isEmpty else { return nil }

        let remainder = line[closeColon.upperBound...]
        guard let closeBracket = remainder.range(of: "] ") else { return nil }
        let afterHex = remainder[closeBracket.upperBound...].trimmingCharacters(in: .whitespaces)

        guard let namedRange = afterHex.range(of: " named: ") else { return nil }
        let beforeNamed = afterHex[..<namedRange.lowerBound].trimmingCharacters(in: .whitespaces)
        let parts = beforeNamed.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard parts.count >= 2 else { return nil }

        let durationText = parts[0]
        let assertionType = parts[1]

        var reason = String(afterHex[namedRange.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        if reason.hasPrefix("\"") && reason.hasSuffix("\"") && reason.count >= 2 {
            reason = String(reason.dropFirst().dropLast())
        }

        let lowerProc = processName.lowercased()
        let isProtected = pid <= 1 || pid == currentPID || protectedAssertionProcesses.contains(lowerProc)
        let preventsSleep = sleepBlockingTypes.contains(assertionType)

        let baseKey = "\(pid)-\(assertionType)-\(reason)"
        let count = (counter[baseKey] ?? 0) + 1
        counter[baseKey] = count

        return SleepAssertionInfo(
            id: "\(baseKey)#\(count)",
            pid: pid,
            processName: processName,
            durationText: durationText,
            assertionType: assertionType,
            reason: reason.isEmpty ? assertionType : reason,
            preventsSleep: preventsSleep,
            isProtectedSystemProcess: isProtected
        )
    }

    private static func runNonAdmin(
        action: MaintenanceAction,
        executable: String,
        arguments: [String],
        timeoutSeconds: TimeInterval,
        successMessage: String
    ) async -> MaintenanceActionResult {
        await Task.detached(priority: .userInitiated) {
            let res = ProcessRunner.run(
                executable: executable,
                arguments: arguments,
                timeoutSeconds: timeoutSeconds
            )
            if let launchError = res.launchError {
                return MaintenanceActionResult(
                    action: action,
                    succeeded: false,
                    message: launchError.localizedDescription
                )
            }
            if res.timedOut {
                return MaintenanceActionResult(
                    action: action,
                    succeeded: false,
                    message: L10n.tr("Perintah melebihi batas waktu.", "Command timed out.")
                )
            }
            if res.exitCode == 0 {
                return MaintenanceActionResult(
                    action: action,
                    succeeded: true,
                    message: successMessage
                )
            }
            let stderr = String(data: res.stderr, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return MaintenanceActionResult(
                action: action,
                succeeded: false,
                message: stderr.isEmpty
                    ? L10n.tr("Perintah maintenance gagal dijalankan.", "Maintenance command failed.")
                    : stderr
            )
        }.value
    }
}

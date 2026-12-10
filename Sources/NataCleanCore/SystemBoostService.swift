import Foundation

public struct ProcessUsageInfo: Identifiable, Hashable, Sendable {
    public let id: Int32
    public let pid: Int32
    public let name: String
    public let executablePath: String
    public let cpuPercent: Double
    public let memoryBytes: Int64
    public let isProtectedSystemProcess: Bool

    public init(
        pid: Int32,
        name: String,
        executablePath: String,
        cpuPercent: Double,
        memoryBytes: Int64,
        isProtectedSystemProcess: Bool
    ) {
        self.id = pid
        self.pid = pid
        self.name = name
        self.executablePath = executablePath
        self.cpuPercent = cpuPercent
        self.memoryBytes = memoryBytes
        self.isProtectedSystemProcess = isProtectedSystemProcess
    }
}

public struct SystemBoostOptions: Sendable, Equatable {
    public var purgeMemory: Bool
    public var flushDNSCache: Bool
    public var clearQuickLookCache: Bool
    public var thinSnapshots: Bool
    public var restartFinder: Bool

    public init(
        purgeMemory: Bool = true,
        flushDNSCache: Bool = true,
        clearQuickLookCache: Bool = true,
        thinSnapshots: Bool = false,
        restartFinder: Bool = false
    ) {
        self.purgeMemory = purgeMemory
        self.flushDNSCache = flushDNSCache
        self.clearQuickLookCache = clearQuickLookCache
        self.thinSnapshots = thinSnapshots
        self.restartFinder = restartFinder
    }
}

public struct SystemBoostStepResult: Identifiable, Sendable {
    public let id: UUID
    public let title: String
    public let succeeded: Bool
    public let detail: String

    public init(id: UUID = UUID(), title: String, succeeded: Bool, detail: String) {
        self.id = id
        self.title = title
        self.succeeded = succeeded
        self.detail = detail
    }
}

public struct SystemBoostResult: Sendable {
    public let steps: [SystemBoostStepResult]
    public let memoryBeforeBytes: Int64
    public let memoryAfterBytes: Int64
    public let memoryFreedBytes: Int64
    public let pressureBeforePercent: Int
    public let pressureAfterPercent: Int
    public let durationSeconds: Double
    public let timestamp: Date
    public let wasCancelled: Bool

    public init(
        steps: [SystemBoostStepResult],
        memoryBeforeBytes: Int64,
        memoryAfterBytes: Int64,
        memoryFreedBytes: Int64,
        pressureBeforePercent: Int,
        pressureAfterPercent: Int,
        durationSeconds: Double,
        timestamp: Date = Date(),
        wasCancelled: Bool = false
    ) {
        self.steps = steps
        self.memoryBeforeBytes = memoryBeforeBytes
        self.memoryAfterBytes = memoryAfterBytes
        self.memoryFreedBytes = memoryFreedBytes
        self.pressureBeforePercent = pressureBeforePercent
        self.pressureAfterPercent = pressureAfterPercent
        self.durationSeconds = durationSeconds
        self.timestamp = timestamp
        self.wasCancelled = wasCancelled
    }
}

public enum SystemBoostService {
    private static let protectedProcessNames: Set<String> = [
        "kernel_task",
        "launchd",
        "windowserver",
        "loginwindow",
        "finder",
        "dock",
        "systemuiserver",
        "mds",
        "mds_stores",
        "coreaudiod",
        "bluetoothd",
        "nataclean"
    ]

    public static func parseTopProcesses(
        psOutput: String,
        currentPID: Int32 = ProcessInfo.processInfo.processIdentifier
    ) -> [ProcessUsageInfo] {
        var results: [ProcessUsageInfo] = []

        for rawLine in psOutput.components(separatedBy: .newlines) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }

            guard let (pidToken, afterPID) = splitFirstToken(trimmed),
                  let (cpuToken, afterCPU) = splitFirstToken(afterPID),
                  let (rssToken, commToken) = splitFirstToken(afterCPU) else {
                continue
            }

            guard let pid = Int32(pidToken) else { continue }
            let cpuString = cpuToken.replacingOccurrences(of: ",", with: ".")
            let cpuPercent = Double(cpuString) ?? 0.0
            let rssKiB = Int64(rssToken) ?? 0
            let memoryBytes = max(0, rssKiB * 1024)
            let executablePath = commToken.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !executablePath.isEmpty else { continue }

            let name = deriveDisplayName(from: executablePath)
            let lowerName = name.lowercased()
            let isProtected = pid <= 1
                || pid == currentPID
                || executablePath.hasPrefix("/System/")
                || executablePath.hasPrefix("/usr/libexec/")
                || executablePath.hasPrefix("/sbin/")
                || executablePath.hasPrefix("/usr/sbin/")
                || protectedProcessNames.contains(lowerName)

            results.append(
                ProcessUsageInfo(
                    pid: pid,
                    name: name,
                    executablePath: executablePath,
                    cpuPercent: max(0, cpuPercent),
                    memoryBytes: memoryBytes,
                    isProtectedSystemProcess: isProtected
                )
            )
        }

        return results
    }

    public static func fetchTopProcesses(limit: Int = 10) async -> (byCPU: [ProcessUsageInfo], byMemory: [ProcessUsageInfo]) {
        await Task.detached(priority: .userInitiated) {
            let res = ProcessRunner.run(
                executable: "/bin/ps",
                arguments: ["-axo", "pid=,pcpu=,rss=,comm="],
                timeoutSeconds: 10
            )
            let output = res.launchError == nil ? (String(data: res.stdout, encoding: .utf8) ?? "") : ""

            let parsed = parseTopProcesses(psOutput: output)
            let cappedLimit = max(1, limit)
            let byCPU = Array(
                parsed
                    .sorted {
                        if $0.cpuPercent == $1.cpuPercent {
                            return $0.memoryBytes > $1.memoryBytes
                        }
                        return $0.cpuPercent > $1.cpuPercent
                    }
                    .prefix(cappedLimit)
            )
            let byMemory = Array(
                parsed
                    .sorted {
                        if $0.memoryBytes == $1.memoryBytes {
                            return $0.cpuPercent > $1.cpuPercent
                        }
                        return $0.memoryBytes > $1.memoryBytes
                    }
                    .prefix(cappedLimit)
            )
            return (byCPU, byMemory)
        }.value
    }

    public static func runBoost(
        options: SystemBoostOptions,
        sampler: SystemMonitorSampler,
        onProgress: @escaping @Sendable (String) -> Void = { _ in }
    ) async -> SystemBoostResult {
        let start = Date()
        onProgress(L10n.tr("Membaca kondisi memori & sistem...", "Reading memory & system state..."))
        let before = await sampler.sample(forceSlowRefresh: false)

        var steps: [SystemBoostStepResult] = []
        var wasCancelled = false

        if options.clearQuickLookCache {
            onProgress(L10n.tr("Membersihkan cache pratinjau QuickLook...", "Clearing QuickLook preview cache..."))
            let outcome = await runNonAdminCommand(executable: "/usr/bin/qlmanage", arguments: ["-r", "cache"])
            switch outcome {
            case .success:
                steps.append(
                    SystemBoostStepResult(
                        title: L10n.tr("Cache QuickLook", "QuickLook Cache"),
                        succeeded: true,
                        detail: L10n.tr("Cache pratinjau Finder disegarkan.", "Finder preview cache refreshed.")
                    )
                )
            case .failure(let error):
                steps.append(
                    SystemBoostStepResult(
                        title: L10n.tr("Cache QuickLook", "QuickLook Cache"),
                        succeeded: false,
                        detail: error.localizedDescription
                    )
                )
            }
        }

        if options.restartFinder {
            onProgress(L10n.tr("Menyegarkan Finder...", "Refreshing Finder..."))
            let outcome = await runNonAdminCommand(executable: "/usr/bin/killall", arguments: ["Finder"])
            switch outcome {
            case .success:
                steps.append(
                    SystemBoostStepResult(
                        title: L10n.tr("Segarkan Finder", "Refresh Finder"),
                        succeeded: true,
                        detail: L10n.tr("Finder dimulai ulang.", "Finder restarted.")
                    )
                )
            case .failure(let error):
                steps.append(
                    SystemBoostStepResult(
                        title: L10n.tr("Segarkan Finder", "Refresh Finder"),
                        succeeded: false,
                        detail: error.localizedDescription
                    )
                )
            }
        }

        let needsAdmin = options.purgeMemory || options.flushDNSCache || options.thinSnapshots
        if needsAdmin {
            onProgress(L10n.tr(
                "Menunggu otorisasi Administrator untuk menyegarkan RAM & DNS...",
                "Waiting for Administrator authorization to refresh RAM & DNS..."
            ))
            let adminOutcome = await PrivilegedSystemCleaner.runSystemBoost(
                purgeMemory: options.purgeMemory,
                flushDNSCache: options.flushDNSCache,
                thinSnapshots: options.thinSnapshots
            )
            switch adminOutcome {
            case .success:
                if options.purgeMemory {
                    steps.append(
                        SystemBoostStepResult(
                            title: L10n.tr("Bebaskan RAM Cache", "Free RAM Cache"),
                            succeeded: true,
                            detail: L10n.tr("Memori tidak aktif & disk cache dibersihkan.", "Inactive memory & disk cache cleared.")
                        )
                    )
                }
                if options.flushDNSCache {
                    steps.append(
                        SystemBoostStepResult(
                            title: L10n.tr("Segarkan DNS Cache", "Flush DNS Cache"),
                            succeeded: true,
                            detail: L10n.tr("Cache DNS & mDNSResponder disegarkan.", "DNS cache & mDNSResponder flushed.")
                        )
                    )
                }
                if options.thinSnapshots {
                    steps.append(
                        SystemBoostStepResult(
                            title: L10n.tr("Tipiskan Snapshot Lokal", "Thin Local Snapshots"),
                            succeeded: true,
                            detail: L10n.tr("Snapshot lokal Time Machine dirampingkan.", "Time Machine local snapshots thinned.")
                        )
                    )
                }
            case .failure(let error):
                let nsError = error as NSError
                if nsError.code == -128 {
                    wasCancelled = true
                }
                let reason = error.localizedDescription
                if options.purgeMemory {
                    steps.append(SystemBoostStepResult(title: L10n.tr("Bebaskan RAM Cache", "Free RAM Cache"), succeeded: false, detail: reason))
                }
                if options.flushDNSCache {
                    steps.append(SystemBoostStepResult(title: L10n.tr("Segarkan DNS Cache", "Flush DNS Cache"), succeeded: false, detail: reason))
                }
                if options.thinSnapshots {
                    steps.append(SystemBoostStepResult(title: L10n.tr("Tipiskan Snapshot Lokal", "Thin Local Snapshots"), succeeded: false, detail: reason))
                }
            }
        }

        onProgress(L10n.tr("Mengukur kondisi sistem terbaru...", "Measuring updated system state..."))
        try? await Task.sleep(for: .milliseconds(450))
        let after = await sampler.sample(forceSlowRefresh: false)
        let freedMemory = max(0, before.memory.usedBytes - after.memory.usedBytes)
        let duration = max(0.1, Date().timeIntervalSince(start))

        return SystemBoostResult(
            steps: steps,
            memoryBeforeBytes: before.memory.usedBytes,
            memoryAfterBytes: after.memory.usedBytes,
            memoryFreedBytes: freedMemory,
            pressureBeforePercent: before.memory.pressurePercent,
            pressureAfterPercent: after.memory.pressurePercent,
            durationSeconds: duration,
            timestamp: Date(),
            wasCancelled: wasCancelled
        )
    }

    private static func splitFirstToken(_ text: String) -> (token: String, remainder: String)? {
        let trimmed = text.drop(while: { $0.isWhitespace })
        guard !trimmed.isEmpty else { return nil }
        if let spaceIdx = trimmed.firstIndex(where: { $0.isWhitespace }) {
            let token = String(trimmed[..<spaceIdx])
            let rest = String(trimmed[spaceIdx...]).trimmingCharacters(in: .whitespaces)
            return (token, rest)
        }
        return (String(trimmed), "")
    }

    private static func deriveDisplayName(from executablePath: String) -> String {
        if let appRange = executablePath.range(of: ".app/") {
            let appBundlePath = String(executablePath[..<appRange.upperBound].dropLast())
            let bundleName = URL(fileURLWithPath: appBundlePath).deletingPathExtension().lastPathComponent
            if !bundleName.isEmpty {
                return bundleName
            }
        }
        let leaf = URL(fileURLWithPath: executablePath).lastPathComponent
        return leaf.isEmpty ? executablePath : leaf
    }

    private static func runNonAdminCommand(executable: String, arguments: [String]) async -> Result<Void, Error> {
        await Task.detached(priority: .userInitiated) {
            let res = ProcessRunner.run(executable: executable, arguments: arguments, timeoutSeconds: 15)
            if let launchError = res.launchError {
                return .failure(launchError)
            }
            if res.timedOut {
                return .failure(
                    NSError(
                        domain: "SystemBoostService",
                        code: -1,
                        userInfo: [NSLocalizedDescriptionKey: L10n.tr("Perintah melebihi batas waktu.", "Command timed out.")]
                    )
                )
            }
            if res.exitCode == 0 {
                return .success(())
            }
            let errMsg = String(data: res.stderr, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return .failure(
                NSError(
                    domain: "SystemBoostService",
                    code: Int(res.exitCode),
                    userInfo: [NSLocalizedDescriptionKey: errMsg.isEmpty ? L10n.tr("Perintah gagal dijalankan.", "Command failed to run.") : errMsg]
                )
            )
        }.value
    }
}

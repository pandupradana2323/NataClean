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
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/ps")
            process.arguments = ["-axo", "pid=,pcpu=,rss=,comm="]
            let stdout = Pipe()
            process.standardOutput = stdout
            process.standardError = Pipe()

            let output: String
            do {
                try process.run()
                process.waitUntilExit()
                let data = stdout.fileHandleForReading.readDataToEndOfFile()
                output = String(data: data, encoding: .utf8) ?? ""
            } catch {
                output = ""
            }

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
        onProgress("Membaca kondisi memori & sistem...")
        let before = await sampler.sample(forceSlowRefresh: false)

        var steps: [SystemBoostStepResult] = []
        var wasCancelled = false

        if options.clearQuickLookCache {
            onProgress("Membersihkan cache pratinjau QuickLook...")
            let outcome = await runNonAdminCommand(executable: "/usr/bin/qlmanage", arguments: ["-r", "cache"])
            switch outcome {
            case .success:
                steps.append(
                    SystemBoostStepResult(
                        title: "Cache QuickLook",
                        succeeded: true,
                        detail: "Cache pratinjau Finder disegarkan."
                    )
                )
            case .failure(let error):
                steps.append(
                    SystemBoostStepResult(
                        title: "Cache QuickLook",
                        succeeded: false,
                        detail: error.localizedDescription
                    )
                )
            }
        }

        if options.restartFinder {
            onProgress("Menyegarkan Finder...")
            let outcome = await runNonAdminCommand(executable: "/usr/bin/killall", arguments: ["Finder"])
            switch outcome {
            case .success:
                steps.append(
                    SystemBoostStepResult(
                        title: "Segarkan Finder",
                        succeeded: true,
                        detail: "Finder dimulai ulang."
                    )
                )
            case .failure(let error):
                steps.append(
                    SystemBoostStepResult(
                        title: "Segarkan Finder",
                        succeeded: false,
                        detail: error.localizedDescription
                    )
                )
            }
        }

        let needsAdmin = options.purgeMemory || options.flushDNSCache || options.thinSnapshots
        if needsAdmin {
            onProgress("Menunggu otorisasi Administrator untuk menyegarkan RAM & DNS...")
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
                            title: "Bebaskan RAM Cache",
                            succeeded: true,
                            detail: "Memori tidak aktif & disk cache dibersihkan."
                        )
                    )
                }
                if options.flushDNSCache {
                    steps.append(
                        SystemBoostStepResult(
                            title: "Segarkan DNS Cache",
                            succeeded: true,
                            detail: "Cache DNS & mDNSResponder disegarkan."
                        )
                    )
                }
                if options.thinSnapshots {
                    steps.append(
                        SystemBoostStepResult(
                            title: "Tipiskan Snapshot Lokal",
                            succeeded: true,
                            detail: "Snapshot lokal Time Machine dirampingkan."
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
                    steps.append(SystemBoostStepResult(title: "Bebaskan RAM Cache", succeeded: false, detail: reason))
                }
                if options.flushDNSCache {
                    steps.append(SystemBoostStepResult(title: "Segarkan DNS Cache", succeeded: false, detail: reason))
                }
                if options.thinSnapshots {
                    steps.append(SystemBoostStepResult(title: "Tipiskan Snapshot Lokal", succeeded: false, detail: reason))
                }
            }
        }

        onProgress("Mengukur kondisi sistem terbaru...")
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
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments
            process.standardOutput = Pipe()
            let stderr = Pipe()
            process.standardError = stderr
            do {
                try process.run()
                process.waitUntilExit()
                if process.terminationStatus == 0 {
                    return .success(())
                }
                let errMsg = String(data: stderr.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
                    .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                return .failure(
                    NSError(
                        domain: "SystemBoostService",
                        code: Int(process.terminationStatus),
                        userInfo: [NSLocalizedDescriptionKey: errMsg.isEmpty ? "Perintah gagal dijalankan." : errMsg]
                    )
                )
            } catch {
                return .failure(error)
            }
        }.value
    }
}

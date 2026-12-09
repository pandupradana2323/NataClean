import Darwin
import Foundation

public enum StartupAgentScope: String, Sendable, CaseIterable {
    case user
    case system

    public var title: String {
        switch self {
        case .user:
            return "Pengguna"
        case .system:
            return "Sistem"
        }
    }
}

public struct StartupAgentItem: Identifiable, Hashable, Sendable {
    public let id: String
    public let label: String
    public let displayName: String
    public let programPath: String
    public let plistURL: URL
    public let displayPath: String
    public let scope: StartupAgentScope
    public let runAtLoad: Bool
    public let isEnabled: Bool

    public init(
        label: String,
        displayName: String,
        programPath: String,
        plistURL: URL,
        displayPath: String,
        scope: StartupAgentScope,
        runAtLoad: Bool,
        isEnabled: Bool
    ) {
        self.id = "\(scope.rawValue)::\(label)::\(plistURL.path)"
        self.label = label
        self.displayName = displayName
        self.programPath = programPath
        self.plistURL = plistURL
        self.displayPath = displayPath
        self.scope = scope
        self.runAtLoad = runAtLoad
        self.isEnabled = isEnabled
    }
}

public struct StartupAgentsService: Sendable {
    public init() {}

    public static func parseDisabledLabels(launchctlOutput: String) -> Set<String> {
        var disabled: Set<String> = []
        for rawLine in launchctlOutput.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let arrowRange = line.range(of: "=>") else { continue }
            let left = line[..<arrowRange.lowerBound]
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            let right = line[arrowRange.upperBound...]
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            guard !left.isEmpty else { continue }
            if right == "disabled" || right == "true" {
                disabled.insert(left)
            }
        }
        return disabled
    }

    public func scanAgents(
        roots: ScanRoots = .live,
        systemLaunchAgentsDir: URL? = nil,
        disabledLabelsOverride: Set<String>? = nil
    ) async -> [StartupAgentItem] {
        await Task.detached(priority: .userInitiated) {
            let fm = FileManager()
            let disabledSet: Set<String>
            if let override = disabledLabelsOverride {
                disabledSet = override
            } else {
                let uid = getuid()
                let userOutput = Self.runLaunchctlOutput(["print-disabled", "gui/\(uid)"])
                let systemOutput = Self.runLaunchctlOutput(["print-disabled", "system"])
                disabledSet = Self.parseDisabledLabels(launchctlOutput: userOutput)
                    .union(Self.parseDisabledLabels(launchctlOutput: systemOutput))
            }

            var items: [StartupAgentItem] = []
            let userDir = roots.library.appendingPathComponent("LaunchAgents", isDirectory: true)
            items.append(
                contentsOf: scanDirectory(
                    userDir,
                    scope: .user,
                    roots: roots,
                    disabledLabels: disabledSet,
                    fileManager: fm
                )
            )

            let shouldScanSystem = systemLaunchAgentsDir != nil || roots.systemCaches.path == "/Library/Caches"
            if shouldScanSystem {
                let sysDir = systemLaunchAgentsDir ?? URL(fileURLWithPath: "/Library/LaunchAgents", isDirectory: true)
                items.append(
                    contentsOf: scanDirectory(
                        sysDir,
                        scope: .system,
                        roots: roots,
                        disabledLabels: disabledSet,
                        fileManager: fm
                    )
                )
            }

            items.sort {
                if $0.isEnabled != $1.isEnabled {
                    return $0.isEnabled && !$1.isEnabled
                }
                return $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
            }
            return items
        }.value
    }

    public func setAgentEnabled(_ agent: StartupAgentItem, enabled: Bool) async -> Result<Void, Error> {
        switch agent.scope {
        case .user:
            return await Task.detached(priority: .userInitiated) {
                if PathSafetyGuard.isSymbolicLink(agent.plistURL) {
                    return .failure(SafetyError.symlinkRejected)
                }
                let uid = getuid()
                let domain = "gui/\(uid)"
                let target = "\(domain)/\(agent.label)"
                let primaryArgs = enabled ? ["enable", target] : ["disable", target]
                let primary = Self.runLaunchctl(primaryArgs)
                if case .failure(let error) = primary {
                    return .failure(error)
                }
                let secondaryArgs = enabled
                    ? ["bootstrap", domain, agent.plistURL.path]
                    : ["bootout", domain, agent.plistURL.path]
                _ = Self.runLaunchctl(secondaryArgs)
                return .success(())
            }.value

        case .system:
            return await PrivilegedSystemCleaner.setSystemLaunchAgentEnabled(
                label: agent.label,
                plistURL: agent.plistURL,
                enabled: enabled
            ).map { _ in () }
        }
    }

    private func scanDirectory(
        _ directory: URL,
        scope: StartupAgentScope,
        roots: ScanRoots,
        disabledLabels: Set<String>,
        fileManager fm: FileManager
    ) -> [StartupAgentItem] {
        guard fm.fileExists(atPath: directory.path),
              let entries = try? fm.contentsOfDirectory(
                  at: directory,
                  includingPropertiesForKeys: [.isSymbolicLinkKey],
                  options: [.skipsHiddenFiles]
              ) else {
            return []
        }

        var items: [StartupAgentItem] = []
        for entry in entries {
            if Task.isCancelled { break }
            guard entry.pathExtension.lowercased() == "plist" else { continue }
            guard !PathSafetyGuard.isSymbolicLink(entry) else { continue }

            guard let data = try? Data(contentsOf: entry),
                  let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
                continue
            }

            let rawLabel = (plist["Label"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let stem = entry.deletingPathExtension().lastPathComponent
            let label = (rawLabel?.isEmpty == false ? rawLabel : nil) ?? stem
            let lowerLabel = label.lowercased()
            if lowerLabel.hasPrefix("com.apple.") || lowerLabel.hasPrefix("com.nataclean.") {
                continue
            }

            let programArgs = plist["ProgramArguments"] as? [String]
            let program = (plist["Program"] as? String) ?? programArgs?.first ?? entry.lastPathComponent
            let runAtLoad = (plist["RunAtLoad"] as? Bool) ?? false
            let plistDisabled = (plist["Disabled"] as? Bool) ?? false
            let isEnabled = !plistDisabled && !disabledLabels.contains(label)

            items.append(
                StartupAgentItem(
                    label: label,
                    displayName: Self.friendlyName(label: label, programPath: program),
                    programPath: program,
                    plistURL: entry,
                    displayPath: roots.displayPath(for: entry),
                    scope: scope,
                    runAtLoad: runAtLoad,
                    isEnabled: isEnabled
                )
            )
        }
        return items
    }

    private static func friendlyName(label: String, programPath: String) -> String {
        if let appRange = programPath.range(of: ".app/") {
            let appPath = String(programPath[..<appRange.upperBound].dropLast())
            let bundleName = URL(fileURLWithPath: appPath).deletingPathExtension().lastPathComponent
            if !bundleName.isEmpty {
                return bundleName
            }
        }
        let parts = label.split(separator: ".").map(String.init)
        if parts.count >= 3 {
            let filtered = parts.dropFirst().filter {
                let lower = $0.lowercased()
                return lower != "helper" && lower != "agent" && lower != "daemon" && lower != "launcher"
            }
            if let candidate = filtered.first, !candidate.isEmpty {
                return candidate.prefix(1).uppercased() + candidate.dropFirst()
            }
        }
        return label
    }

    private static func runLaunchctlOutput(_ arguments: [String]) -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = arguments
        let stdout = Pipe()
        process.standardOutput = stdout
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
            let data = stdout.fileHandleForReading.readDataToEndOfFile()
            return String(data: data, encoding: .utf8) ?? ""
        } catch {
            return ""
        }
    }

    private static func runLaunchctl(_ arguments: [String]) -> Result<Void, Error> {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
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
            let msg = String(data: stderr.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return .failure(
                NSError(
                    domain: "StartupAgentsService",
                    code: Int(process.terminationStatus),
                    userInfo: [NSLocalizedDescriptionKey: msg.isEmpty ? "Gagal memperbarui status Startup Agent." : msg]
                )
            )
        } catch {
            return .failure(error)
        }
    }
}

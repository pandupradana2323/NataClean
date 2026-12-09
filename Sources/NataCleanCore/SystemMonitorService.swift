import Darwin
import Foundation

public enum MacHealthStatus: String, Sendable {
    case good
    case attention
    case critical

    public var title: String {
        switch self {
        case .good:
            return "Baik"
        case .attention:
            return "Perlu Perhatian"
        case .critical:
            return "Kritis"
        }
    }
}

public enum ThermalLevel: String, Sendable {
    case nominal
    case fair
    case serious
    case critical

    public var title: String {
        switch self {
        case .nominal:
            return "Normal"
        case .fair:
            return "Hangat"
        case .serious:
            return "Panas"
        case .critical:
            return "Kritis"
        }
    }
}

public struct MemoryMetrics: Sendable {
    public let totalBytes: Int64
    public let usedBytes: Int64
    public let freeBytes: Int64
    public let pressurePercent: Int

    public init(totalBytes: Int64, usedBytes: Int64, freeBytes: Int64, pressurePercent: Int) {
        self.totalBytes = totalBytes
        self.usedBytes = usedBytes
        self.freeBytes = freeBytes
        self.pressurePercent = pressurePercent
    }

    public static let empty = MemoryMetrics(totalBytes: 0, usedBytes: 0, freeBytes: 0, pressurePercent: 0)
}

public struct BatteryMetrics: Sendable {
    public let isPresent: Bool
    public let percent: Int
    public let isCharging: Bool
    public let isPluggedIn: Bool
    public let healthPercent: Int?
    public let cycleCount: Int?
    public let statusText: String

    public init(
        isPresent: Bool,
        percent: Int,
        isCharging: Bool,
        isPluggedIn: Bool,
        healthPercent: Int?,
        cycleCount: Int?,
        statusText: String
    ) {
        self.isPresent = isPresent
        self.percent = percent
        self.isCharging = isCharging
        self.isPluggedIn = isPluggedIn
        self.healthPercent = healthPercent
        self.cycleCount = cycleCount
        self.statusText = statusText
    }

    public static let notPresent = BatteryMetrics(
        isPresent: false,
        percent: 0,
        isCharging: false,
        isPluggedIn: false,
        healthPercent: nil,
        cycleCount: nil,
        statusText: "Tidak Ada Baterai"
    )
}

public struct CPUMetrics: Sendable {
    public let loadPercent: Int
    public let thermalLevel: ThermalLevel
    public let coreCount: Int

    public init(loadPercent: Int, thermalLevel: ThermalLevel, coreCount: Int) {
        self.loadPercent = loadPercent
        self.thermalLevel = thermalLevel
        self.coreCount = coreCount
    }

    public static let empty = CPUMetrics(loadPercent: 0, thermalLevel: .nominal, coreCount: ProcessInfo.processInfo.processorCount)
}

public struct NetworkMetrics: Sendable {
    public let uploadBytesPerSec: Int64
    public let downloadBytesPerSec: Int64
    public let isConnected: Bool
    public let interfaceName: String

    public init(uploadBytesPerSec: Int64, downloadBytesPerSec: Int64, isConnected: Bool, interfaceName: String) {
        self.uploadBytesPerSec = uploadBytesPerSec
        self.downloadBytesPerSec = downloadBytesPerSec
        self.isConnected = isConnected
        self.interfaceName = interfaceName
    }

    public static let empty = NetworkMetrics(uploadBytesPerSec: 0, downloadBytesPerSec: 0, isConnected: false, interfaceName: "Wi-Fi")
}

public struct ConnectedDevice: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let batteryPercent: Int
    public let transport: String

    public init(id: String, name: String, batteryPercent: Int, transport: String) {
        self.id = id
        self.name = name
        self.batteryPercent = batteryPercent
        self.transport = transport
    }
}

public struct SpeedTestResult: Sendable {
    public let downloadMbps: Double
    public let uploadMbps: Double
    public let responsivenessRPM: Int?
    public let testedAt: Date

    public init(downloadMbps: Double, uploadMbps: Double, responsivenessRPM: Int?, testedAt: Date = Date()) {
        self.downloadMbps = downloadMbps
        self.uploadMbps = uploadMbps
        self.responsivenessRPM = responsivenessRPM
        self.testedAt = testedAt
    }
}

public struct SystemSnapshot: Sendable {
    public let macModelName: String
    public let diskSpace: DiskSpaceInfo
    public let memory: MemoryMetrics
    public let battery: BatteryMetrics
    public let cpu: CPUMetrics
    public let network: NetworkMetrics
    public let connectedDevices: [ConnectedDevice]
    public let healthStatus: MacHealthStatus

    public init(
        macModelName: String,
        diskSpace: DiskSpaceInfo,
        memory: MemoryMetrics,
        battery: BatteryMetrics,
        cpu: CPUMetrics,
        network: NetworkMetrics,
        connectedDevices: [ConnectedDevice],
        healthStatus: MacHealthStatus
    ) {
        self.macModelName = macModelName
        self.diskSpace = diskSpace
        self.memory = memory
        self.battery = battery
        self.cpu = cpu
        self.network = network
        self.connectedDevices = connectedDevices
        self.healthStatus = healthStatus
    }

    public static let initial = SystemSnapshot(
        macModelName: "Mac",
        diskSpace: DiskSpaceService.currentDiskSpace(),
        memory: .empty,
        battery: .notPresent,
        cpu: .empty,
        network: .empty,
        connectedDevices: [],
        healthStatus: .good
    )
}

public enum SystemMonitorService {
    public static func computeHealthStatus(
        disk: DiskSpaceInfo,
        memory: MemoryMetrics,
        cpu: CPUMetrics,
        battery: BatteryMetrics
    ) -> MacHealthStatus {
        let lowDiskCritical = disk.totalBytes > 0 && (disk.availableBytes < 10_000_000_000 || disk.usedFraction > 0.95)
        if lowDiskCritical || memory.pressurePercent >= 90 || cpu.thermalLevel == .critical {
            return .critical
        }

        let lowDiskAttention = disk.totalBytes > 0 && disk.availableBytes < 25_000_000_000
        if lowDiskAttention || memory.pressurePercent >= 75 || cpu.loadPercent >= 85 || cpu.thermalLevel == .serious {
            return .attention
        }

        return .good
    }

    public static func parseConnectedDevices(plistData: Data) -> [ConnectedDevice] {
        guard !plistData.isEmpty,
              let root = try? PropertyListSerialization.propertyList(from: plistData, format: nil) else {
            return []
        }

        var collected: [ConnectedDevice] = []
        var seenIDs: Set<String> = []

        func walk(_ node: Any) {
            if let array = node as? [Any] {
                for item in array {
                    walk(item)
                }
                return
            }

            guard let dict = node as? [String: Any] else { return }

            if let product = (dict["Product"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !product.isEmpty,
               let battery = dict["BatteryPercent"] as? Int {
                let clamped = min(100, max(0, battery))
                let serial = (dict["SerialNumber"] as? String)
                    ?? (dict["DeviceAddress"] as? String)
                    ?? product
                let transport = (dict["Transport"] as? String) ?? "Bluetooth"
                if !seenIDs.contains(serial) {
                    seenIDs.insert(serial)
                    collected.append(
                        ConnectedDevice(
                            id: serial,
                            name: product,
                            batteryPercent: clamped,
                            transport: transport
                        )
                    )
                }
            }

            for (_, value) in dict {
                if value is [Any] || value is [String: Any] {
                    walk(value)
                }
            }
        }

        walk(root)
        return collected.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    public static func parseBatteryInfo(plistData: Data) -> BatteryMetrics {
        guard !plistData.isEmpty,
              let root = try? PropertyListSerialization.propertyList(from: plistData, format: nil) else {
            return .notPresent
        }

        func findBatteryDict(_ node: Any) -> [String: Any]? {
            if let array = node as? [Any] {
                for item in array {
                    if let found = findBatteryDict(item) { return found }
                }
                return nil
            }
            guard let dict = node as? [String: Any] else { return nil }
            if dict["CurrentCapacity"] != nil && (dict["CycleCount"] != nil || dict["IsCharging"] != nil) {
                return dict
            }
            for (_, value) in dict {
                if value is [Any] || value is [String: Any],
                   let found = findBatteryDict(value) {
                    return found
                }
            }
            return nil
        }

        guard let batteryDict = findBatteryDict(root) else {
            return .notPresent
        }

        let current = batteryDict["CurrentCapacity"] as? Int ?? 0
        let maxCap = batteryDict["MaxCapacity"] as? Int ?? 100
        let percent: Int
        if maxCap > 0 && current <= maxCap && maxCap != 100 {
            percent = min(100, max(0, Int((Double(current) / Double(maxCap) * 100.0).rounded())))
        } else {
            percent = min(100, max(0, current))
        }

        let isCharging = (batteryDict["IsCharging"] as? Bool) ?? ((batteryDict["IsCharging"] as? Int ?? 0) != 0)
        let externalConnected = (batteryDict["ExternalConnected"] as? Bool) ?? ((batteryDict["ExternalConnected"] as? Int ?? 0) != 0)
        let cycleCount = batteryDict["CycleCount"] as? Int

        var healthPercent: Int?
        if let rawMax = batteryDict["AppleRawMaxCapacity"] as? Int,
           let design = batteryDict["DesignCapacity"] as? Int,
           design > 0 {
            healthPercent = min(100, max(0, Int((Double(rawMax) / Double(design) * 100.0).rounded())))
        }

        let statusText: String
        if isCharging {
            statusText = "Mengisi Daya"
        } else if externalConnected && percent >= 99 {
            statusText = "Penuh (Adaptor)"
        } else if externalConnected {
            statusText = "Tersambung Adaptor"
        } else {
            statusText = "Daya Baterai"
        }

        return BatteryMetrics(
            isPresent: true,
            percent: percent,
            isCharging: isCharging,
            isPluggedIn: externalConnected,
            healthPercent: healthPercent,
            cycleCount: cycleCount,
            statusText: statusText
        )
    }

    public static func parseNetworkQualityJSON(data: Data) -> SpeedTestResult? {
        guard !data.isEmpty,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        let dlBits = (json["dl_throughput"] as? NSNumber)?.doubleValue ?? 0
        let ulBits = (json["ul_throughput"] as? NSNumber)?.doubleValue ?? 0
        guard dlBits > 0 || ulBits > 0 else { return nil }

        let responsiveness = (json["responsiveness"] as? NSNumber)?.intValue
        return SpeedTestResult(
            downloadMbps: dlBits / 1_000_000.0,
            uploadMbps: ulBits / 1_000_000.0,
            responsivenessRPM: responsiveness,
            testedAt: Date()
        )
    }

    public static func runSpeedTest() async -> Result<SpeedTestResult, Error> {
        await Task.detached(priority: .userInitiated) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/networkQuality")
            process.arguments = ["-c", "-M", "8"]
            let stdout = Pipe()
            let stderr = Pipe()
            process.standardOutput = stdout
            process.standardError = stderr

            do {
                try process.run()
                process.waitUntilExit()
                let data = stdout.fileHandleForReading.readDataToEndOfFile()
                if process.terminationStatus == 0, let parsed = parseNetworkQualityJSON(data: data) {
                    return .success(parsed)
                }
                let errText = String(data: stderr.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
                    .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                return .failure(
                    NSError(
                        domain: "SystemMonitorService",
                        code: Int(process.terminationStatus),
                        userInfo: [NSLocalizedDescriptionKey: errText.isEmpty ? "Gagal mengukur kecepatan internet." : errText]
                    )
                )
            } catch {
                return .failure(error)
            }
        }.value
    }

    public static func formatThroughput(bytesPerSec: Int64) -> String {
        let clamped = max(0, bytesPerSec)
        if clamped < 1024 {
            return "\(clamped) B/s"
        } else if clamped < 1024 * 1024 {
            return "\(clamped / 1024) KB/s"
        } else {
            let mb = Double(clamped) / (1024.0 * 1024.0)
            return String(format: "%.1f MB/s", mb)
        }
    }
}

public actor SystemMonitorSampler {
    private struct CPUTicks {
        let user: UInt64
        let system: UInt64
        let idle: UInt64
        let nice: UInt64
    }

    private struct NetByteSample {
        let rxBytes: UInt64
        let txBytes: UInt64
        let timestamp: Date
    }

    private var cachedModelName: String?
    private var previousCPUTicks: CPUTicks?
    private var previousNetSample: NetByteSample?
    private var lastSlowRefresh: Date = .distantPast
    private var cachedBattery: BatteryMetrics = .notPresent
    private var cachedDevices: [ConnectedDevice] = []

    public init() {}

    public func sample(forceSlowRefresh: Bool = false) -> SystemSnapshot {
        let modelName = resolveMacModelName()
        let disk = DiskSpaceService.currentDiskSpace()
        let memory = readMemoryMetrics()
        let cpu = readCPUMetrics()
        let network = readNetworkMetrics()

        let now = Date()
        if forceSlowRefresh || now.timeIntervalSince(lastSlowRefresh) >= 10.0 {
            cachedBattery = readBatteryMetrics()
            cachedDevices = readConnectedDevices()
            lastSlowRefresh = now
        }

        let health = SystemMonitorService.computeHealthStatus(
            disk: disk,
            memory: memory,
            cpu: cpu,
            battery: cachedBattery
        )

        return SystemSnapshot(
            macModelName: modelName,
            diskSpace: disk,
            memory: memory,
            battery: cachedBattery,
            cpu: cpu,
            network: network,
            connectedDevices: cachedDevices,
            healthStatus: health
        )
    }

    private func resolveMacModelName() -> String {
        if let cachedModelName { return cachedModelName }

        let output = runCommandOutput(executable: "/usr/sbin/system_profiler", arguments: ["SPHardwareDataType"])
        for line in output.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("Model Name:") {
                let value = trimmed.replacingOccurrences(of: "Model Name:", with: "")
                    .trimmingCharacters(in: .whitespaces)
                if !value.isEmpty {
                    cachedModelName = value
                    return value
                }
            }
        }

        var size = 0
        sysctlbyname("hw.model", nil, &size, nil, 0)
        if size > 0 {
            var buffer = [CChar](repeating: 0, count: size)
            if sysctlbyname("hw.model", &buffer, &size, nil, 0) == 0 {
                let fallback = String(decoding: buffer.prefix(while: { $0 != 0 }).map { UInt8(bitPattern: $0) }, as: UTF8.self)
                if !fallback.isEmpty {
                    cachedModelName = fallback
                    return fallback
                }
            }
        }

        cachedModelName = "Mac"
        return "Mac"
    }

    private func readMemoryMetrics() -> MemoryMetrics {
        let totalBytes = Int64(ProcessInfo.processInfo.physicalMemory)
        let pageSize = Int64(sysconf(_SC_PAGESIZE))
        guard totalBytes > 0, pageSize > 0 else { return .empty }

        var vmStats = vm_statistics64_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &vmStats) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, intPtr, &count)
            }
        }
        guard result == KERN_SUCCESS else { return .empty }

        let active = Int64(vmStats.active_count) * pageSize
        let wired = Int64(vmStats.wire_count) * pageSize
        let compressed = Int64(vmStats.compressor_page_count) * pageSize
        let usedBytes = min(totalBytes, max(0, active + wired + compressed))
        let freeBytes = max(0, totalBytes - usedBytes)
        let pressurePercent = min(100, max(0, Int((Double(usedBytes) * 100.0 / Double(totalBytes)).rounded())))

        return MemoryMetrics(
            totalBytes: totalBytes,
            usedBytes: usedBytes,
            freeBytes: freeBytes,
            pressurePercent: pressurePercent
        )
    }

    private func readCPUMetrics() -> CPUMetrics {
        var loadInfo = host_cpu_load_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &loadInfo) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, intPtr, &count)
            }
        }

        var loadPercent = 0
        if result == KERN_SUCCESS {
            let current = CPUTicks(
                user: UInt64(loadInfo.cpu_ticks.0),
                system: UInt64(loadInfo.cpu_ticks.1),
                idle: UInt64(loadInfo.cpu_ticks.2),
                nice: UInt64(loadInfo.cpu_ticks.3)
            )
            if let prev = previousCPUTicks {
                let dUser = current.user >= prev.user ? current.user - prev.user : 0
                let dSys = current.system >= prev.system ? current.system - prev.system : 0
                let dIdle = current.idle >= prev.idle ? current.idle - prev.idle : 0
                let dNice = current.nice >= prev.nice ? current.nice - prev.nice : 0
                let total = dUser + dSys + dIdle + dNice
                if total > 0 {
                    let active = dUser + dSys + dNice
                    loadPercent = min(100, max(0, Int((Double(active) * 100.0 / Double(total)).rounded())))
                }
            }
            previousCPUTicks = current
        }

        let thermal: ThermalLevel
        switch ProcessInfo.processInfo.thermalState {
        case .nominal:
            thermal = .nominal
        case .fair:
            thermal = .fair
        case .serious:
            thermal = .serious
        case .critical:
            thermal = .critical
        @unknown default:
            thermal = .nominal
        }

        return CPUMetrics(
            loadPercent: loadPercent,
            thermalLevel: thermal,
            coreCount: ProcessInfo.processInfo.processorCount
        )
    }

    private func readNetworkMetrics() -> NetworkMetrics {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr else {
            return .empty
        }
        defer { freeifaddrs(firstAddr) }

        var totalRx: UInt64 = 0
        var totalTx: UInt64 = 0
        var activeInterface = false

        var cursor: UnsafeMutablePointer<ifaddrs>? = firstAddr
        while let current = cursor {
            let flags = current.pointee.ifa_flags
            let isUp = (flags & UInt32(IFF_UP)) != 0
            let isRunning = (flags & UInt32(IFF_RUNNING)) != 0
            let isLoopback = (flags & UInt32(IFF_LOOPBACK)) != 0

            if isUp && isRunning && !isLoopback,
               let addr = current.pointee.ifa_addr,
               addr.pointee.sa_family == UInt8(AF_LINK),
               let namePtr = current.pointee.ifa_name {
                let name = String(cString: namePtr)
                if name.hasPrefix("en"), let dataPtr = current.pointee.ifa_data {
                    let ifData = dataPtr.assumingMemoryBound(to: if_data.self).pointee
                    totalRx &+= UInt64(ifData.ifi_ibytes)
                    totalTx &+= UInt64(ifData.ifi_obytes)
                    activeInterface = true
                }
            }
            cursor = current.pointee.ifa_next
        }

        let now = Date()
        var rxRate: Int64 = 0
        var txRate: Int64 = 0
        if let prev = previousNetSample {
            let dt = now.timeIntervalSince(prev.timestamp)
            if dt > 0.1 {
                let dRx = totalRx >= prev.rxBytes ? totalRx - prev.rxBytes : 0
                let dTx = totalTx >= prev.txBytes ? totalTx - prev.txBytes : 0
                rxRate = Int64(Double(dRx) / dt)
                txRate = Int64(Double(dTx) / dt)
            }
        }
        previousNetSample = NetByteSample(rxBytes: totalRx, txBytes: totalTx, timestamp: now)

        return NetworkMetrics(
            uploadBytesPerSec: txRate,
            downloadBytesPerSec: rxRate,
            isConnected: activeInterface,
            interfaceName: "Wi-Fi"
        )
    }

    private func readBatteryMetrics() -> BatteryMetrics {
        let data = runCommandData(executable: "/usr/sbin/ioreg", arguments: ["-r", "-c", "AppleSmartBattery", "-a"])
        return SystemMonitorService.parseBatteryInfo(plistData: data)
    }

    private func readConnectedDevices() -> [ConnectedDevice] {
        let data = runCommandData(executable: "/usr/sbin/ioreg", arguments: ["-a", "-r", "-k", "BatteryPercent", "-d", "1"])
        return SystemMonitorService.parseConnectedDevices(plistData: data)
    }

    private func runCommandOutput(executable: String, arguments: [String]) -> String {
        let data = runCommandData(executable: executable, arguments: arguments)
        return String(data: data, encoding: .utf8) ?? ""
    }

    private func runCommandData(executable: String, arguments: [String]) -> Data {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
            return pipe.fileHandleForReading.readDataToEndOfFile()
        } catch {
            return Data()
        }
    }
}

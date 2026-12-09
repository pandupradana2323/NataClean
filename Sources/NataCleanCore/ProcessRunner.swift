import Foundation

public struct ProcessRunResult: @unchecked Sendable {
    public let exitCode: Int32
    public let stdout: Data
    public let stderr: Data
    public let timedOut: Bool
    public let launchError: Error?

    public init(
        exitCode: Int32,
        stdout: Data,
        stderr: Data,
        timedOut: Bool = false,
        launchError: Error? = nil
    ) {
        self.exitCode = exitCode
        self.stdout = stdout
        self.stderr = stderr
        self.timedOut = timedOut
        self.launchError = launchError
    }
}

public enum ProcessRunner {
    private final class DataBox: @unchecked Sendable {
        private let lock = NSLock()
        private var storage = Data()

        func set(_ data: Data) {
            lock.lock()
            storage = data
            lock.unlock()
        }

        func get() -> Data {
            lock.lock()
            defer { lock.unlock() }
            return storage
        }
    }

    public static func run(
        executable: String,
        arguments: [String],
        timeoutSeconds: TimeInterval? = 30
    ) -> ProcessRunResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        let exitSemaphore = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in
            exitSemaphore.signal()
        }

        do {
            try process.run()
        } catch {
            try? stdoutPipe.fileHandleForReading.close()
            try? stderrPipe.fileHandleForReading.close()
            return ProcessRunResult(exitCode: -1, stdout: Data(), stderr: Data(), timedOut: false, launchError: error)
        }

        let outBox = DataBox()
        let errBox = DataBox()
        let group = DispatchGroup()
        let readQueue = DispatchQueue.global(qos: .userInitiated)

        let outHandle = stdoutPipe.fileHandleForReading
        let errHandle = stderrPipe.fileHandleForReading

        group.enter()
        readQueue.async {
            outBox.set(outHandle.readDataToEndOfFile())
            group.leave()
        }

        group.enter()
        readQueue.async {
            errBox.set(errHandle.readDataToEndOfFile())
            group.leave()
        }

        var timedOut = false
        if let timeoutSeconds {
            let deadline = DispatchTime.now() + timeoutSeconds
            if exitSemaphore.wait(timeout: deadline) == .timedOut {
                timedOut = true
                if process.isRunning {
                    process.terminate()
                }
                _ = exitSemaphore.wait(timeout: .now() + .seconds(1))
            }
        } else {
            exitSemaphore.wait()
        }

        if timedOut {
            _ = group.wait(timeout: .now() + .seconds(2))
        } else {
            group.wait()
        }

        try? outHandle.close()
        try? errHandle.close()

        return ProcessRunResult(
            exitCode: timedOut ? -1 : process.terminationStatus,
            stdout: outBox.get(),
            stderr: errBox.get(),
            timedOut: timedOut,
            launchError: nil
        )
    }
}

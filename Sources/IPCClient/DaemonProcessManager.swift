import DeviceModels
import Foundation

/// Supervises the Go `nestclean-daemon` helper process with strict stdin-pipe ownership
/// so quitting or crashing NestClean.app NEVER leaves zombie daemon processes (Ship-Readiness #10).
public actor DaemonProcessManager {
    public let socketPath: String
    private let explicitBinaryURL: URL?
    private var process: Process?
    private var stdinPipe: Pipe?

    public init(socketPath: String? = nil, binaryURL: URL? = nil) {
        self.socketPath = socketPath ?? Self.defaultSocketPath()
        self.explicitBinaryURL = binaryURL
    }

    public static func defaultSocketPath() -> String {
        let fm = FileManager.default
        if let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            let dir = appSupport.appendingPathComponent("com.nestclean.app", isDirectory: true)
            let candidate = dir.appendingPathComponent("daemon.sock").path
            if candidate.utf8.count <= 100 {
                return candidate
            }
        }
        return "/tmp/nestclean-daemon.sock"
    }

    public func resolveBinaryURL() throws -> URL {
        if let explicitBinaryURL {
            guard FileManager.default.isExecutableFile(atPath: explicitBinaryURL.path) else {
                throw IPCClientError.daemonBinaryNotFound([explicitBinaryURL.path])
            }
            return explicitBinaryURL
        }

        var candidates: [URL] = []
        if let envPath = ProcessInfo.processInfo.environment["NESTCLEAN_DAEMON_PATH"], !envPath.isEmpty {
            candidates.append(URL(fileURLWithPath: envPath))
        }
        candidates.append(Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/nestclean-daemon"))
        if let execURL = Bundle.main.executableURL {
            let dir = execURL.deletingLastPathComponent()
            candidates.append(dir.appendingPathComponent("nestclean-daemon"))
            let repoRootGuess = dir
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
            candidates.append(repoRootGuess.appendingPathComponent("build/nestclean-daemon"))
        }
        candidates.append(
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
                .appendingPathComponent("build/nestclean-daemon")
        )

        for url in candidates {
            if FileManager.default.isExecutableFile(atPath: url.path) {
                return url
            }
        }
        throw IPCClientError.daemonBinaryNotFound(candidates.map(\.path))
    }

    /// Launches a freshly owned `nestclean-daemon` bound to our stdin pipe and verifies schema compatibility.
    @discardableResult
    public func ensureRunning() async throws -> DaemonPingResult {
        if let proc = process, proc.isRunning, let pong = try? await probePing() {
            try validateSchemaVersion(pong)
            return pong
        }

        // If a stale daemon from a previous run is occupying the socket, ask it to shut down cleanly first.
        if (try? await probePing()) != nil {
            await requestRemoteShutdown()
            try? await Task.sleep(for: .milliseconds(120))
        }

        let binaryURL = try resolveBinaryURL()
        let socketDir = URL(fileURLWithPath: socketPath).deletingLastPathComponent()
        try FileManager.default.createDirectory(at: socketDir, withIntermediateDirectories: true)

        let pipe = Pipe()
        let proc = Process()
        proc.executableURL = binaryURL
        proc.arguments = ["serve", "--socket", socketPath, "--watch-stdin"]
        proc.standardInput = pipe
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.standardError

        try proc.run()
        self.process = proc
        self.stdinPipe = pipe

        // Wait up to 8 seconds for readiness (accommodates macOS cold-binary Gatekeeper scan).
        let deadline = Date().addingTimeInterval(8.0)
        var lastError: Error = IPCClientError.daemonFailedToStart("timeout waiting for daemon socket")
        while Date() < deadline {
            if !proc.isRunning {
                throw IPCClientError.daemonFailedToStart("process exited early with status \(proc.terminationStatus)")
            }
            do {
                let pong = try await probePing()
                try validateSchemaVersion(pong)
                return pong
            } catch let err as IPCClientError {
                if case .protocolVersionMismatch = err {
                    stop()
                    throw err
                }
                lastError = err
                try await Task.sleep(for: .milliseconds(40))
            } catch {
                lastError = error
                try await Task.sleep(for: .milliseconds(40))
            }
        }
        stop()
        throw IPCClientError.daemonFailedToStart(lastError.localizedDescription)
    }

    public func stop() {
        // Closing our stdin pipe write-end triggers immediate graceful exit in Go's `--watch-stdin` goroutine.
        if let pipe = stdinPipe {
            try? pipe.fileHandleForWriting.close()
            stdinPipe = nil
        }
        guard let proc = process else { return }
        process = nil
        if proc.isRunning {
            proc.terminate()
            let waitUntil = Date().addingTimeInterval(1.0)
            while proc.isRunning && Date() < waitUntil {
                Thread.sleep(forTimeInterval: 0.02)
            }
            if proc.isRunning {
                kill(proc.processIdentifier, SIGKILL)
            }
        }
    }

    private func validateSchemaVersion(_ pong: DaemonPingResult) throws {
        let expected = UnixSocketConnection.expectedProtocolVersion
        guard pong.protocolVersion == expected else {
            throw IPCClientError.protocolVersionMismatch(expected: expected, actual: pong.protocolVersion)
        }
    }

    private func probePing() async throws -> DaemonPingResult {
        let client = NestCleanClient(socketPath: socketPath)
        try await client.connect()
        defer {
            Task { await client.disconnect() }
        }
        return try await client.ping()
    }

    private func requestRemoteShutdown() async {
        let client = NestCleanClient(socketPath: socketPath)
        guard (try? await client.connect()) != nil else { return }
        _ = try? await client.shutdownDaemon()
        await client.disconnect()
    }
}

import Darwin
import DeviceModels
import Foundation

public struct IPCNotification: Sendable {
    public let method: String
    public let paramsData: Data

    public init(method: String, paramsData: Data) {
        self.method = method
        self.paramsData = paramsData
    }

    public func decodeParams<T: Decodable>(_ type: T.Type) throws -> T {
        try JSONDecoder().decode(type, from: paramsData)
    }
}

private struct RawEnvelope: Decodable {
    let jsonrpc: String?
    let id: String?
    let method: String?
    let error: RPCError?
}

/// Low-level NDJSON JSON-RPC 2.0 transport over a POSIX Unix Domain Socket.
public actor UnixSocketConnection {
    public static let expectedProtocolVersion = "1.0.0"

    private let socketPath: String
    private var fileDescriptor: Int32 = -1
    private var nextRequestID: UInt64 = 0
    private var pending: [String: CheckedContinuation<Data, Error>] = [:]
    private var subscribers: [UUID: AsyncStream<IPCNotification>.Continuation] = [:]
    private let readQueue = DispatchQueue(label: "com.nestra.ipc.read", qos: .userInitiated)
    private var isReading = false

    public init(socketPath: String) {
        self.socketPath = socketPath
    }

    public var isConnected: Bool {
        fileDescriptor >= 0
    }

    public func connect() throws {
        if fileDescriptor >= 0 {
            return
        }

        let pathBytes = Array(socketPath.utf8)
        let maxPathLen = MemoryLayout.size(ofValue: sockaddr_un().sun_path) - 1
        guard pathBytes.count <= maxPathLen else {
            throw IPCClientError.socketPathTooLong(socketPath)
        }

        let fd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else {
            throw IPCClientError.connectionFailed(String(cString: strerror(errno)))
        }

        // Prevent SIGPIPE when peer disconnects mid-write.
        var noSigPipe: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &addr.sun_path) { buf in
            for (idx, byte) in pathBytes.enumerated() {
                buf[idx] = byte
            }
            buf[pathBytes.count] = 0
        }

        let addrLen = socklen_t(MemoryLayout<sockaddr_un>.size)
        let connectResult = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                Darwin.connect(fd, sockPtr, addrLen)
            }
        }
        guard connectResult == 0 else {
            let reason = String(cString: strerror(errno))
            Darwin.close(fd)
            throw IPCClientError.connectionFailed(reason)
        }

        fileDescriptor = fd
        startReadLoop(fd: fd)
    }

    public func disconnect() {
        let fd = fileDescriptor
        fileDescriptor = -1
        if fd >= 0 {
            Darwin.shutdown(fd, SHUT_RDWR)
            Darwin.close(fd)
        }
        failAllPending(with: IPCClientError.disconnected)
        finishAllSubscribers()
    }

    public func notifications() -> AsyncStream<IPCNotification> {
        let id = UUID()
        return AsyncStream { continuation in
            subscribers[id] = continuation
            continuation.onTermination = { [weak self] _ in
                Task {
                    await self?.removeSubscriber(id: id)
                }
            }
        }
    }

    private func removeSubscriber(id: UUID) {
        subscribers.removeValue(forKey: id)
    }

    public func call<Params: Encodable, Result: Decodable>(
        method: String,
        params: Params? = Optional<EmptyParams>.none,
        timeoutSeconds: Double = 10.0,
        as resultType: Result.Type = Result.self
    ) async throws -> Result {
        guard fileDescriptor >= 0 else {
            throw IPCClientError.notConnected
        }

        nextRequestID += 1
        let requestID = "req-\(nextRequestID)"
        let startedAt = ContinuousClock.now

        var payloadObject: [String: Any] = [
            "jsonrpc": "2.0",
            "id": requestID,
            "method": method,
        ]
        if let params {
            let encodedParams = try JSONEncoder().encode(params)
            payloadObject["params"] = try JSONSerialization.jsonObject(with: encodedParams)
        }

        var lineData = try JSONSerialization.data(withJSONObject: payloadObject, options: [])
        lineData.append(0x0A) // '\n'

        // Ship-Readiness #54: enforce bounded timeout so hung USB/lockdownd calls never freeze continuations.
        let timeoutTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(timeoutSeconds))
            guard !Task.isCancelled else { return }
            await self?.failPending(requestID: requestID, with: IPCClientError.timeout(method: method, seconds: timeoutSeconds))
        }
        defer { timeoutTask.cancel() }

        let responseLine: Data = try await withCheckedThrowingContinuation { continuation in
            pending[requestID] = continuation
            do {
                try writeAll(fd: fileDescriptor, data: lineData)
            } catch {
                pending.removeValue(forKey: requestID)
                continuation.resume(throwing: error)
            }
        }

        #if DEBUG
        let elapsed = ContinuousClock.now - startedAt
        let ms = Double(elapsed.components.seconds) * 1000.0 + Double(elapsed.components.attoseconds) / 1e15
        if ms > 150 {
            fputs(String(format: "[Nestra IPC] slow call id=%@ method=%@ duration=%.1fms\n", requestID, method, ms), stderr)
        }
        #else
        _ = startedAt
        #endif

        let envelope = try JSONDecoder().decode(RawEnvelope.self, from: responseLine)
        if let rpcError = envelope.error {
            throw IPCClientError.rpc(rpcError)
        }

        guard
            let jsonObj = try JSONSerialization.jsonObject(with: responseLine) as? [String: Any],
            let resultObj = jsonObj["result"]
        else {
            throw IPCClientError.invalidResponse("missing result field for \(method)")
        }

        let resultData = try JSONSerialization.data(withJSONObject: resultObj, options: [])
        return try JSONDecoder().decode(resultType, from: resultData)
    }

    private func failPending(requestID: String, with error: Error) {
        if let cont = pending.removeValue(forKey: requestID) {
            cont.resume(throwing: error)
        }
    }

    private func writeAll(fd: Int32, data: Data) throws {
        try data.withUnsafeBytes { rawBuffer in
            guard let base = rawBuffer.baseAddress else { return }
            var totalWritten = 0
            while totalWritten < rawBuffer.count {
                let written = Darwin.write(fd, base.advanced(by: totalWritten), rawBuffer.count - totalWritten)
                if written < 0 {
                    if errno == EINTR {
                        continue
                    }
                    throw IPCClientError.connectionFailed(String(cString: strerror(errno)))
                }
                if written == 0 {
                    throw IPCClientError.disconnected
                }
                totalWritten += written
            }
        }
    }

    private func startReadLoop(fd: Int32) {
        guard !isReading else { return }
        isReading = true

        readQueue.async { [weak self] in
            var buffer = Data()
            var chunk = [UInt8](repeating: 0, count: 16 * 1024)

            while true {
                let n = Darwin.read(fd, &chunk, chunk.count)
                if n > 0 {
                    buffer.append(contentsOf: chunk[0..<n])
                    while let newlineIndex = buffer.firstIndex(of: 0x0A) {
                        let line = Data(buffer[..<newlineIndex])
                        buffer.removeSubrange(...newlineIndex)
                        guard !line.isEmpty else { continue }
                        let conn = self
                        Task {
                            await conn?.handleIncomingLine(line)
                        }
                    }
                } else if n == 0 {
                    break
                } else {
                    if errno == EINTR {
                        continue
                    }
                    break
                }
            }

            let conn = self
            Task {
                await conn?.handleReadLoopEnded(fd: fd)
            }
        }
    }

    private func handleIncomingLine(_ line: Data) {
        guard let envelope = try? JSONDecoder().decode(RawEnvelope.self, from: line) else {
            return
        }

        if let id = envelope.id, let continuation = pending.removeValue(forKey: id) {
            continuation.resume(returning: line)
            return
        }

        if let method = envelope.method,
           let obj = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
           let paramsObj = obj["params"],
           let paramsData = try? JSONSerialization.data(withJSONObject: paramsObj) {
            let note = IPCNotification(method: method, paramsData: paramsData)
            for (_, cont) in subscribers {
                cont.yield(note)
            }
        }
    }

    private func handleReadLoopEnded(fd: Int32) {
        isReading = false
        if fileDescriptor == fd {
            fileDescriptor = -1
            Darwin.close(fd)
        }
        failAllPending(with: IPCClientError.disconnected)
        finishAllSubscribers()
    }

    private func failAllPending(with error: Error) {
        let items = pending
        pending.removeAll()
        for (_, cont) in items {
            cont.resume(throwing: error)
        }
    }

    private func finishAllSubscribers() {
        let items = subscribers
        subscribers.removeAll()
        for (_, cont) in items {
            cont.finish()
        }
    }
}

public struct EmptyParams: Encodable, Sendable {}

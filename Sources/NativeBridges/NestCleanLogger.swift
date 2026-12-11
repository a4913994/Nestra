import Foundation

/// Structured JSONL logger shared with `nestclean-daemon` & `nestclean logs` CLI
/// at `~/Library/Logs/NestClean/nestclean.jsonl`.
public enum NestCleanLogger {
    private static let lock = NSLock()

    public static var logFileURL: URL {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return home.appendingPathComponent("Library/Logs/NestClean/nestclean.jsonl")
    }

    public static func log(
        level: String = "info",
        event: String,
        message: String,
        meta: [String: String] = [:]
    ) {
        let ts = ISO8601DateFormatter().string(from: Date())
        var payload: [String: Any] = [
            "ts": ts,
            "source": "app",
            "level": level,
            "event": event,
            "message": message,
        ]
        if !meta.isEmpty {
            payload["meta"] = meta
        }
        guard let data = try? JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys]),
              var line = String(data: data, encoding: .utf8) else {
            return
        }
        line.append("\n")
        guard let lineData = line.data(using: .utf8) else { return }

        lock.lock()
        defer { lock.unlock() }

        let url = logFileURL
        let fm = FileManager.default
        try? fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let attrs = try? fm.attributesOfItem(atPath: url.path),
           let size = (attrs[.size] as? NSNumber)?.int64Value,
           size > 5 * 1024 * 1024 {
            let rotated = url.appendingPathExtension("1")
            try? fm.removeItem(at: rotated)
            try? fm.moveItem(at: url, to: rotated)
        }
        if !fm.fileExists(atPath: url.path) {
            fm.createFile(atPath: url.path, contents: lineData)
        } else if let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: lineData)
        }
    }
}

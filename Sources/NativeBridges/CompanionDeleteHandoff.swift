import AppKit
import Foundation

public struct CompanionDeleteBatchItem: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let filename: String
    public let verifiedMacSHA256: String
    public let byteSize: Int64

    public init(id: String, filename: String, verifiedMacSHA256: String, byteSize: Int64) {
        self.id = id
        self.filename = filename
        self.verifiedMacSHA256 = verifiedMacSHA256
        self.byteSize = byteSize
    }
}

public struct CompanionDeleteBatchExport: Sendable, Equatable {
    public let textListURL: URL
    public let jsonBatchURL: URL
    public let filenames: [String]
    public let createdAt: Date

    public init(textListURL: URL, jsonBatchURL: URL, filenames: [String], createdAt: Date = Date()) {
        self.textListURL = textListURL
        self.jsonBatchURL = jsonBatchURL
        self.filenames = filenames
        self.createdAt = createdAt
    }
}

/// Scheme 2 Engine: Zero-install iOS Shortcuts handoff (Universal Clipboard + AirDrop .txt) AND
/// signed SHA-256 JSON batch handoff for NestClean CompanionIOS (`PhotoDeletionCoordinator`).
public enum CompanionDeleteHandoff {
    public static func exportDeleteBatch(
        specs: [VerifiedPhotoMatchSpec],
        archiveDirectory: URL
    ) throws -> CompanionDeleteBatchExport {
        try FileManager.default.createDirectory(at: archiveDirectory, withIntermediateDirectories: true)

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let stamp = formatter.string(from: Date())

        let filenames = specs.map(\.filename)
        let textContent = filenames.joined(separator: "\n") + "\n"
        let textURL = archiveDirectory.appendingPathComponent("NestClean-待删除清单-\(stamp).txt")
        try textContent.write(to: textURL, atomically: true, encoding: .utf8)

        let items = specs.map {
            CompanionDeleteBatchItem(
                id: $0.remotePath,
                filename: $0.filename,
                verifiedMacSHA256: $0.sha256,
                byteSize: $0.byteSize
            )
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let jsonData = try encoder.encode(items)
        let jsonURL = archiveDirectory.appendingPathComponent("nestclean-delete-batch-\(stamp).json")
        try jsonData.write(to: jsonURL, options: .atomic)

        return CompanionDeleteBatchExport(
            textListURL: textURL,
            jsonBatchURL: jsonURL,
            filenames: filenames
        )
    }

    /// Copies clean newline-separated filenames to macOS Universal Clipboard so iPhone Shortcuts can read directly.
    @MainActor
    public static func copyFilenamesToUniversalClipboard(_ filenames: [String]) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(filenames.joined(separator: "\n"), forType: .string)
    }

    /// Triggers macOS native AirDrop sheet for the exported deletion list file.
    @MainActor
    public static func sendViaAirDrop(_ url: URL) -> Bool {
        guard let service = NSSharingService(named: .sendViaAirDrop) else { return false }
        if service.canPerform(withItems: [url]) {
            service.perform(withItems: [url])
            return true
        }
        return false
    }
}

import CryptoKit
import DeviceModels
import Foundation
import ImageIO

/// Persistent incremental archive index stored on Mac per device UDID.
public actor ArchiveIndexStore {
    private let indexFileURL: URL
    private var recordsByKey: [String: ArchiveRecord] = [:]

    public init(indexFileURL: URL) {
        self.indexFileURL = indexFileURL
        if let data = try? Data(contentsOf: indexFileURL),
           let decoded = try? JSONDecoder().decode([String: ArchiveRecord].self, from: data) {
            self.recordsByKey = decoded
        }
    }

    private func compositeKey(deviceUDID: String, assetID: String) -> String {
        "\(deviceUDID)::\(assetID)"
    }

    public func existingRecord(deviceUDID: String, assetID: String) -> ArchiveRecord? {
        recordsByKey[compositeKey(deviceUDID: deviceUDID, assetID: assetID)]
    }

    public func record(_ entry: ArchiveRecord) throws {
        recordsByKey[compositeKey(deviceUDID: entry.deviceUDID, assetID: entry.assetID)] = entry
        try persist()
    }

    public func allRecords() -> [ArchiveRecord] {
        Array(recordsByKey.values)
    }

    private func persist() throws {
        let dir = indexFileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(recordsByKey)
        let tempURL = dir.appendingPathComponent(".\(indexFileURL.lastPathComponent).tmp")
        try data.write(to: tempURL, options: .atomic)
        if FileManager.default.fileExists(atPath: indexFileURL.path) {
            _ = try FileManager.default.replaceItemAt(indexFileURL, withItemAt: tempURL)
        } else {
            try FileManager.default.moveItem(at: tempURL, to: indexFileURL)
        }
    }
}

/// Implements the redline safety pipeline:
/// 1. Refuse iCloud-only placeholders (Risk #13).
/// 2. Stream copy to atomic `.part` file under `YYYY/MM/`.
/// 3. Copy `.AAE` edit sidecar and Live Photo `.MOV` pair when present.
/// 4. Verify byte size, SHA-256 digest, and container decodability (`CGImageSource` for images).
/// 5. Preserve original capture timestamps (`creationDate` / `modificationDate`).
/// 6. Only after verification succeeds, commit incremental index and issue `safeToDeleteFromPhone = true`.
public actor SafeExportPipeline {
    private let indexStore: ArchiveIndexStore

    public init(indexStore: ArchiveIndexStore) {
        self.indexStore = indexStore
    }

    public func exportAndVerify(
        asset: MediaAsset,
        deviceUDID: String,
        archiveRoot: URL
    ) async throws -> ExportVerificationReceipt {
        // Redline #1: Never export or authorize deletion of an iCloud placeholder.
        if asset.isCloudPlaceholderOnly {
            throw MediaPipelineError.cloudPlaceholderNotOriginal(asset.filename)
        }

        let fm = FileManager.default
        let sourceAttrs = try fm.attributesOfItem(atPath: asset.localURL.path)
        let expectedSize = (sourceAttrs[.size] as? NSNumber)?.int64Value ?? asset.byteSize
        let sourceHash = try Self.sha256Hex(of: asset.localURL)

        // Incremental skip if already archived and destination still intact with matching hash.
        if let existing = await indexStore.existingRecord(deviceUDID: deviceUDID, assetID: asset.id) {
            let existingURL = archiveRoot.appendingPathComponent(existing.relativeDestinationPath)
            if fm.fileExists(atPath: existingURL.path),
               let destHash = try? Self.sha256Hex(of: existingURL),
               destHash == existing.sha256,
               destHash == sourceHash {
                return ExportVerificationReceipt(
                    assetID: asset.id,
                    destinationURL: existingURL,
                    sha256: destHash,
                    byteSize: existing.byteSize,
                    verifiedReadable: existing.verifiedDecode,
                    skippedAlreadyArchived: true,
                    safeToDeleteFromPhone: true
                )
            }
        }

        // Organize into YYYY/MM/ folder.
        let cal = Calendar(identifier: .gregorian)
        let comps = cal.dateComponents([.year, .month], from: asset.createdAt)
        let yearStr = String(format: "%04d", comps.year ?? 1970)
        let monthStr = String(format: "%02d", comps.month ?? 1)
        let relativeDir = "\(yearStr)/\(monthStr)"
        let targetDir = archiveRoot.appendingPathComponent(relativeDir, isDirectory: true)
        try fm.createDirectory(at: targetDir, withIntermediateDirectories: true)

        let destinationURL = Self.uniqueDestinationURL(in: targetDir, filename: asset.filename, sourceHashPrefix: String(sourceHash.prefix(6)))
        let tempPartURL = targetDir.appendingPathComponent(".\(destinationURL.lastPathComponent).part")
        if fm.fileExists(atPath: tempPartURL.path) {
            try? fm.removeItem(at: tempPartURL)
        }

        do {
            try fm.copyItem(at: asset.localURL, to: tempPartURL)

            // Verify byte size.
            let partAttrs = try fm.attributesOfItem(atPath: tempPartURL.path)
            let actualSize = (partAttrs[.size] as? NSNumber)?.int64Value ?? -1
            guard actualSize == expectedSize else {
                throw MediaPipelineError.sizeMismatch(expected: expectedSize, actual: actualSize)
            }

            // Verify SHA-256 digest.
            let destHash = try Self.sha256Hex(of: tempPartURL)
            guard destHash == sourceHash else {
                throw MediaPipelineError.checksumMismatch(expected: sourceHash, actual: destHash)
            }

            // Verify container readability for still photos / screenshots.
            let readable = Self.verifyDecodable(url: tempPartURL, kind: asset.kind)
            guard readable else {
                throw MediaPipelineError.unreadableExportedMedia(tempPartURL)
            }

            // Atomic promote `.part` -> final destination.
            if fm.fileExists(atPath: destinationURL.path) {
                try fm.removeItem(at: destinationURL)
            }
            try fm.moveItem(at: tempPartURL, to: destinationURL)

            // Preserve original capture date metadata on filesystem.
            try? fm.setAttributes(
                [.creationDate: asset.createdAt, .modificationDate: asset.createdAt],
                ofItemAtPath: destinationURL.path
            )

            // Copy sidecars (.AAE edit data, Live Photo .MOV) when present.
            if let aae = asset.sidecarAAEURL, fm.fileExists(atPath: aae.path) {
                let aaeDest = targetDir.appendingPathComponent(aae.lastPathComponent)
                if !fm.fileExists(atPath: aaeDest.path) {
                    try? fm.copyItem(at: aae, to: aaeDest)
                }
            }
            if let mov = asset.livePhotoVideoURL, fm.fileExists(atPath: mov.path) {
                let movDest = targetDir.appendingPathComponent(mov.lastPathComponent)
                if !fm.fileExists(atPath: movDest.path) {
                    try? fm.copyItem(at: mov, to: movDest)
                }
            }

            let relPath = "\(relativeDir)/\(destinationURL.lastPathComponent)"
            let record = ArchiveRecord(
                assetID: asset.id,
                deviceUDID: deviceUDID,
                relativeDestinationPath: relPath,
                byteSize: actualSize,
                sha256: destHash,
                archivedAt: Date(),
                verifiedDecode: readable
            )
            try await indexStore.record(record)

            return ExportVerificationReceipt(
                assetID: asset.id,
                destinationURL: destinationURL,
                sha256: destHash,
                byteSize: actualSize,
                verifiedReadable: readable,
                skippedAlreadyArchived: false,
                safeToDeleteFromPhone: true
            )
        } catch {
            // Redline: Clean up incomplete `.part` file on any failure.
            try? fm.removeItem(at: tempPartURL)
            throw error
        }
    }

    /// Gatekeeper checked before any deletion is allowed to proceed.
    public static func authorizeDeletion(receipts: [ExportVerificationReceipt]) throws -> [String] {
        var allowedIDs: [String] = []
        for r in receipts {
            guard r.safeToDeleteFromPhone, r.verifiedReadable, !r.sha256.isEmpty else {
                throw MediaPipelineError.deletionBlockedUnverified(r.assetID)
            }
            allowedIDs.append(r.assetID)
        }
        return allowedIDs
    }

    public static func sha256Hex(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while autoreleasepool(invoking: {
            let chunk = handle.readData(ofLength: 1024 * 1024)
            if chunk.isEmpty { return false }
            hasher.update(data: chunk)
            return true
        }) {}
        let digest = hasher.finalize()
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private static func verifyDecodable(url: URL, kind: MediaKind) -> Bool {
        switch kind {
        case .photo, .livePhoto, .screenshot:
            guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return false }
            return CGImageSourceGetCount(src) > 0
        case .video:
            // Basic non-empty check; full AVAsset validation can be added for MP4/MOV tracks.
            let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value ?? 0
            return size > 0
        }
    }

    private static func uniqueDestinationURL(in dir: URL, filename: String, sourceHashPrefix: String) -> URL {
        let candidate = dir.appendingPathComponent(filename)
        if !FileManager.default.fileExists(atPath: candidate.path) {
            return candidate
        }
        let stem = candidate.deletingPathExtension().lastPathComponent
        let ext = candidate.pathExtension
        let disambiguated = ext.isEmpty ? "\(stem)-\(sourceHashPrefix)" : "\(stem)-\(sourceHashPrefix).\(ext)"
        return dir.appendingPathComponent(disambiguated)
    }
}

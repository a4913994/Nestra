import AVFoundation
import Foundation

public struct VideoTranscodeReceipt: Sendable, Equatable {
    public let sourceURL: URL
    public let outputURL: URL
    public let originalBytes: Int64
    public let compressedBytes: Int64

    public init(sourceURL: URL, outputURL: URL, originalBytes: Int64, compressedBytes: Int64) {
        self.sourceURL = sourceURL
        self.outputURL = outputURL
        self.originalBytes = originalBytes
        self.compressedBytes = compressedBytes
    }

    public var savedBytes: Int64 {
        max(0, originalBytes - compressedBytes)
    }

    public var savedPercent: Int {
        guard originalBytes > 0 else { return 0 }
        return max(0, Int((Double(savedBytes) / Double(originalBytes) * 100.0).rounded()))
    }
}

public enum VideoTranscodePreset: String, Sendable, CaseIterable {
    case hevc1080p = "HEVC 1080p（省 60–75%）"
    case hevcOriginalResolution = "HEVC 原分辨率高画质"

    var avPreset: String {
        switch self {
        case .hevc1080p: return AVAssetExportPresetHEVC1920x1080
        case .hevcOriginalResolution: return AVAssetExportPresetHEVCHighestQuality
        }
    }
}

/// Hardware-accelerated Apple Silicon HEVC (H.265) video slimming engine using AVFoundation / VideoToolbox.
/// Strictly preserves original video untouched + copies creation date & metadata onto the slimmed output.
public enum VideoTranscoder {
    public static func transcodeToHEVC(
        sourceURL: URL,
        outputDirectory: URL,
        preset: VideoTranscodePreset = .hevc1080p
    ) async throws -> VideoTranscodeReceipt {
        let fm = FileManager.default
        guard fm.fileExists(atPath: sourceURL.path) else {
            throw NSError(domain: "VideoTranscoder", code: 404, userInfo: [NSLocalizedDescriptionKey: "找不到源视频文件"])
        }
        try fm.createDirectory(at: outputDirectory, withIntermediateDirectories: true)

        let origAttrs = try fm.attributesOfItem(atPath: sourceURL.path)
        let originalBytes = (origAttrs[.size] as? NSNumber)?.int64Value ?? 0
        let origCreationDate = origAttrs[.creationDate] as? Date

        let stem = sourceURL.deletingPathExtension().lastPathComponent
        let outputURL = outputDirectory.appendingPathComponent("\(stem)-HEVC.mp4")
        try? fm.removeItem(at: outputURL)

        let asset = AVURLAsset(url: sourceURL)
        let isCompatible = await AVAssetExportSession.compatibility(
            ofExportPreset: preset.avPreset,
            with: asset,
            outputFileType: .mp4
        )
        let chosenPreset = isCompatible ? preset.avPreset : AVAssetExportPresetHEVCHighestQuality

        guard let session = AVAssetExportSession(asset: asset, presetName: chosenPreset) else {
            throw NSError(domain: "VideoTranscoder", code: 500, userInfo: [NSLocalizedDescriptionKey: "当前视频不支持 HEVC 硬件转码"])
        }
        session.shouldOptimizeForNetworkUse = true
        session.metadata = try? await asset.load(.metadata)

        do {
            if #available(macOS 15.0, *) {
                try await session.export(to: outputURL, as: .mp4)
            } else {
                session.outputURL = outputURL
                session.outputFileType = .mp4
                await session.export()
                if let err = session.error {
                    throw err
                }
            }
        } catch {
            try? fm.removeItem(at: outputURL)
            throw error
        }

        // Preserve original file creation date so Photos / Finder timeline ordering stays intact!
        if let origCreationDate {
            try? fm.setAttributes([.creationDate: origCreationDate], ofItemAtPath: outputURL.path)
        }

        let newAttrs = try fm.attributesOfItem(atPath: outputURL.path)
        let compressedBytes = (newAttrs[.size] as? NSNumber)?.int64Value ?? 0

        return VideoTranscodeReceipt(
            sourceURL: sourceURL,
            outputURL: outputURL,
            originalBytes: originalBytes,
            compressedBytes: compressedBytes
        )
    }
}

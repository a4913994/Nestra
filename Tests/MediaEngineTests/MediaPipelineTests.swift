import CoreGraphics
import DeviceModels
import Foundation
import ImageIO
import MediaEngine
import UniformTypeIdentifiers
import XCTest

final class MediaPipelineTests: XCTestCase {
    private func makeTempDir() throws -> URL {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("nc-media-\(UUID().uuidString.prefix(8))", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func writeSyntheticPNG(
        to url: URL,
        width: Int = 256,
        height: Int = 256,
        checkerboard: Bool,
        gps: (lat: Double, lon: Double)? = nil
    ) throws {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            XCTFail("Failed to allocate CGContext")
            return
        }

        if checkerboard {
            // High-frequency sharp pattern
            for y in stride(from: 0, to: height, by: 16) {
                for x in stride(from: 0, to: width, by: 16) {
                    let isWhite = ((x / 16) + (y / 16)) % 2 == 0
                    ctx.setFillColor(red: isWhite ? 0.95 : 0.1, green: isWhite ? 0.95 : 0.35, blue: isWhite ? 0.95 : 0.4, alpha: 1)
                    ctx.fill(CGRect(x: x, y: y, width: 16, height: 16))
                }
            }
        } else {
            // Flat / heavily blurred smooth fill -> very low edge sharpness
            ctx.setFillColor(red: 0.48, green: 0.50, blue: 0.52, alpha: 1)
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }

        guard let cgImage = ctx.makeImage(),
              let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            XCTFail("Failed to create image destination")
            return
        }

        var props: [CFString: Any] = [:]
        if let gps {
            props[kCGImagePropertyGPSDictionary] = [
                kCGImagePropertyGPSLatitude: abs(gps.lat),
                kCGImagePropertyGPSLatitudeRef: gps.lat >= 0 ? "N" : "S",
                kCGImagePropertyGPSLongitude: abs(gps.lon),
                kCGImagePropertyGPSLongitudeRef: gps.lon >= 0 ? "E" : "W",
            ]
        }
        CGImageDestinationAddImage(dest, cgImage, props as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(dest))
    }

    func testSafeExportVerifyIncrementalAndRedlineBlocks() async throws {
        let workDir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: workDir) }

        let srcPhoto = workDir.appendingPathComponent("IMG_0001.png")
        let sidecarAAE = workDir.appendingPathComponent("IMG_0001.AAE")
        try writeSyntheticPNG(to: srcPhoto, checkerboard: true)
        try Data("<plist/>".utf8).write(to: sidecarAAE)

        let archiveRoot = workDir.appendingPathComponent("Archive", isDirectory: true)
        let indexURL = archiveRoot.appendingPathComponent("index.json")
        let pipeline = SafeExportPipeline(indexStore: ArchiveIndexStore(indexFileURL: indexURL))

        let captureDate = Date(timeIntervalSince1970: 1_735_689_600) // 2025-01-01 UTC
        let asset = MediaAsset(
            id: "asset-1",
            filename: "IMG_0001.png",
            localURL: srcPhoto,
            sidecarAAEURL: sidecarAAE,
            kind: .photo,
            byteSize: Int64(try Data(contentsOf: srcPhoto).count),
            createdAt: captureDate
        )

        // 1. First export verifies SHA-256 + decodability + YYYY/MM/ placement + AAE sidecar.
        let r1 = try await pipeline.exportAndVerify(asset: asset, deviceUDID: "DEV-1", archiveRoot: archiveRoot)
        XCTAssertTrue(r1.verifiedReadable)
        XCTAssertTrue(r1.safeToDeleteFromPhone)
        XCTAssertFalse(r1.skippedAlreadyArchived)
        XCTAssertTrue(r1.destinationURL.path.contains("/2025/01/IMG_0001.png"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: r1.destinationURL.deletingLastPathComponent().appendingPathComponent("IMG_0001.AAE").path))

        let allowed = try SafeExportPipeline.authorizeDeletion(receipts: [r1])
        XCTAssertEqual(allowed, ["asset-1"])

        // 2. Second run skips already-archived asset incrementally.
        let r2 = try await pipeline.exportAndVerify(asset: asset, deviceUDID: "DEV-1", archiveRoot: archiveRoot)
        XCTAssertTrue(r2.skippedAlreadyArchived)
        XCTAssertEqual(r2.sha256, r1.sha256)

        // 3. Redline: iCloud placeholder-only asset MUST be refused.
        let cloudAsset = MediaAsset(
            id: "asset-cloud",
            filename: "IMG_CLOUD.heic",
            localURL: srcPhoto,
            kind: .photo,
            byteSize: 100,
            createdAt: captureDate,
            isCloudPlaceholderOnly: true
        )
        do {
            _ = try await pipeline.exportAndVerify(asset: cloudAsset, deviceUDID: "DEV-1", archiveRoot: archiveRoot)
            XCTFail("Expected cloudPlaceholderNotOriginal error")
        } catch MediaPipelineError.cloudPlaceholderNotOriginal {
            // Expected
        }

        // 4. Redline: Corrupted non-image bytes MUST fail decodability and clean up `.part`.
        let badFile = workDir.appendingPathComponent("CORRUPT.png")
        try Data("not a valid png".utf8).write(to: badFile)
        let badAsset = MediaAsset(
            id: "asset-bad",
            filename: "CORRUPT.png",
            localURL: badFile,
            kind: .photo,
            byteSize: 15,
            createdAt: captureDate
        )
        do {
            _ = try await pipeline.exportAndVerify(asset: badAsset, deviceUDID: "DEV-1", archiveRoot: archiveRoot)
            XCTFail("Expected unreadableExportedMedia error")
        } catch MediaPipelineError.unreadableExportedMedia {
            let finalCorruptPath = archiveRoot.appendingPathComponent("2025/01/CORRUPT.png")
            XCTAssertFalse(FileManager.default.fileExists(atPath: finalCorruptPath.path))
        }
    }

    func testVisionSimilarityBlurAndOfflinePlaces() async throws {
        try XCTSkipIf(
            ProcessInfo.processInfo.environment["CI"] != nil,
            "Apple Vision / CoreML models hang on virtualized headless macOS CI VMs without GPU/ANE"
        )
        let workDir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: workDir) }

        let sharp1 = workDir.appendingPathComponent("sharp_1.png")
        let sharp2 = workDir.appendingPathComponent("sharp_2.png")
        let blurry = workDir.appendingPathComponent("blurry.png")

        // Two identical sharp photos in Hangzhou + one flat/blurry photo in Tokyo.
        try writeSyntheticPNG(to: sharp1, checkerboard: true, gps: (30.2741, 120.1551))
        try writeSyntheticPNG(to: sharp2, checkerboard: true, gps: (30.2745, 120.1555))
        try writeSyntheticPNG(to: blurry, checkerboard: false, gps: (35.6762, 139.6503))

        let assets = try VisionMediaAnalyzer.discoverAssets(in: workDir)
        XCTAssertEqual(assets.count, 3)

        let analyzer = VisionMediaAnalyzer()
        let summary = await analyzer.analyze(assets: assets)

        XCTAssertEqual(summary.similarityGroups.count, 1, "Two identical sharp PNGs must cluster into 1 similarity group")
        XCTAssertEqual(summary.similarityGroups.first?.candidatesToDelete.count, 1)
        XCTAssertFalse(summary.similarityGroups.first?.evidence.isEmpty ?? true)

        let blurryItems = summary.bucketItems[.blurryPhotos] ?? []
        XCTAssertTrue(blurryItems.contains(where: { $0.asset.filename == "blurry.png" }), "Flat image should be flagged blurry")

        let cities = Set(summary.placeGroups.map(\.city))
        XCTAssertTrue(cities.contains("杭州市"))
        XCTAssertTrue(cities.contains("东京"))
    }

    func testVideoTranscoderRejectsMissingSourceAndComputesSavings() async {
        let missing = URL(fileURLWithPath: "/tmp/nonexistent-nestra-video-9999.mov")
        do {
            _ = try await VideoTranscoder.transcodeToHEVC(
                sourceURL: missing,
                outputDirectory: FileManager.default.temporaryDirectory
            )
            XCTFail("Expected missing source file error")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("找不到源视频文件"))
        }

        let receipt = VideoTranscodeReceipt(
            sourceURL: URL(fileURLWithPath: "/tmp/a.mov"),
            outputURL: URL(fileURLWithPath: "/tmp/a-HEVC.mp4"),
            originalBytes: 1_000_000_000,
            compressedBytes: 320_000_000
        )
        XCTAssertEqual(receipt.savedBytes, 680_000_000)
        XCTAssertEqual(receipt.savedPercent, 68)
    }
}

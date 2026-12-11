import DeviceModels
import Foundation
import NativeBridges
import XCTest

final class NativeBridgesTests: XCTestCase {
    func testIOKitSpeedInterpretation() {
        let usb2 = IOKitUSBProbe.interpretSpeed(code: 2)
        XCTAssertEqual(usb2.mbps, 480)
        XCTAssertTrue(usb2.label.contains("USB 2.0"))

        let usb3 = IOKitUSBProbe.interpretSpeed(code: 4)
        XCTAssertEqual(usb3.mbps, 10000)
        XCTAssertTrue(usb3.label.contains("10 Gb/s"))
    }

    func testBLEProximityLockHysteresisPreventsJitter() {
        var evaluator = ProximityLockEvaluator(
            lockThresholdRSSI: -78,
            returnThresholdRSSI: -68,
            consecutiveAwaySamplesRequired: 3,
            alpha: 0.6
        )

        // Single momentary drop must NOT trigger lock.
        XCTAssertFalse(evaluator.ingest(rssi: -55))
        XCTAssertFalse(evaluator.ingest(rssi: -82))
        XCTAssertFalse(evaluator.ingest(rssi: -58))
        XCTAssertEqual(evaluator.state, .near)

        // Sustained walk-away triggers lock exactly once.
        _ = evaluator.ingest(rssi: -85)
        _ = evaluator.ingest(rssi: -86)
        let triggered = evaluator.ingest(rssi: -88) || evaluator.ingest(rssi: -88)
        XCTAssertTrue(triggered)
        XCTAssertEqual(evaluator.state, .away)

        // Further away readings do not re-trigger lock.
        XCTAssertFalse(evaluator.ingest(rssi: -90))

        // Returning near resets state cleanly.
        _ = evaluator.ingest(rssi: -55)
        _ = evaluator.ingest(rssi: -55)
        XCTAssertEqual(evaluator.state, .near)
    }

    func testLANEncryptedTransferSealAndOpen() async throws {
        let secret = Data("usb-paired-session-secret-32bytes".utf8)
        let sender = LANTransferService(pairingSecret: secret)
        let receiver = LANTransferService(pairingSecret: secret)
        let intruder = LANTransferService(pairingSecret: Data("wrong-key".utf8))

        let env = LANTransferService.TransferEnvelope(
            kind: "text",
            filename: nil,
            sha256: "abc123",
            payloadBase64: Data("hello-iphone".utf8).base64EncodedString()
        )
        let cipher = try await sender.seal(env)
        let opened = try await receiver.open(cipher)
        XCTAssertEqual(opened.kind, "text")
        XCTAssertEqual(opened.sha256, "abc123")

        do {
            _ = try await intruder.open(cipher)
            XCTFail("Expected decryption failure with wrong key")
        } catch {
            // Expected AES-GCM authentication failure
        }
    }

    func testMacPhotoLibraryExactMatchingPreventsFalseDelete() {
        let now = Date()
        let spec = VerifiedPhotoMatchSpec(
            remotePath: "/DCIM/104APPLE/IMG_2480.JPG",
            filename: "IMG_2480.JPG",
            byteSize: 2_345_678,
            sha256: String(repeating: "a", count: 64),
            createdAt: now,
            pixelWidth: 4032,
            pixelHeight: 3024
        )

        // Tier 1: Exact case-insensitive filename + exact byte size => match.
        XCTAssertTrue(MacPhotoLibraryBridge.matchesSpec(
            resourceFilename: "img_2480.jpg",
            resourceByteSize: 2_345_678,
            assetPixelWidth: 4032,
            assetPixelHeight: 3024,
            assetCreationDate: now.addingTimeInterval(3600),
            spec: spec
        ))

        // Tier 2: Same filename + exact pixel dimensions (handles minor iCloud resource size delta) => match.
        XCTAssertTrue(MacPhotoLibraryBridge.matchesSpec(
            resourceFilename: "IMG_2480.JPG",
            resourceByteSize: 2_340_000,
            assetPixelWidth: 3024,
            assetPixelHeight: 4032,
            assetCreationDate: now.addingTimeInterval(3600),
            spec: spec
        ))

        // Tier 3: Renamed WeChat/PNG save with exact pixel dimensions + EXIF capture timestamp within 2s => match.
        XCTAssertTrue(MacPhotoLibraryBridge.matchesSpec(
            resourceFilename: "mmexport17330001.jpg",
            resourceByteSize: 2_340_111,
            assetPixelWidth: 4032,
            assetPixelHeight: 3024,
            assetCreationDate: now.addingTimeInterval(1.5),
            spec: spec
        ))

        // Same filename from a different year with different byte size AND different pixel dimensions => MUST reject!
        XCTAssertFalse(MacPhotoLibraryBridge.matchesSpec(
            resourceFilename: "IMG_2480.JPG",
            resourceByteSize: 9_876_543,
            assetPixelWidth: 1920,
            assetPixelHeight: 1080,
            assetCreationDate: now.addingTimeInterval(-86400 * 365),
            spec: spec
        ))

        // Different filename AND different dimensions => reject.
        XCTAssertFalse(MacPhotoLibraryBridge.matchesSpec(
            resourceFilename: "IMG_9999.JPG",
            resourceByteSize: 2_345_678,
            assetPixelWidth: 1200,
            assetPixelHeight: 900,
            assetCreationDate: now,
            spec: spec
        ))

        // Video with unique filename in library (even with slight iCloud transcode byte-size delta & nil pixelWidth) => MUST match!
        let videoSpec = VerifiedPhotoMatchSpec(
            remotePath: "/DCIM/103APPLE/IMG_2940.MP4",
            filename: "IMG_2940.MP4",
            byteSize: 13_400_000,
            sha256: "",
            createdAt: now.addingTimeInterval(-86400 * 30),
            pixelWidth: nil,
            pixelHeight: nil
        )
        XCTAssertTrue(MacPhotoLibraryBridge.matchesSpec(
            resourceFilename: "IMG_2940.MP4",
            resourceByteSize: 12_950_000,
            assetPixelWidth: 1920,
            assetPixelHeight: 1080,
            assetCreationDate: now.addingTimeInterval(-86400 * 90),
            isUniqueFilenameInLibrary: true,
            spec: videoSpec
        ))
    }

    func testPhotoKitPathEncodingRoundTrip() {
        let id = "A1B2C3D4-E5F6-7890-ABCD-EF1234567890/L0/001"
        let encoded = MacPhotoLibraryBridge.photoKitPath(forLocalIdentifier: id)
        XCTAssertTrue(encoded.hasPrefix("photokit://"))
        XCTAssertEqual(MacPhotoLibraryBridge.localIdentifier(fromPath: encoded), id)
        XCTAssertNil(MacPhotoLibraryBridge.localIdentifier(fromPath: "/DCIM/102APPLE/IMG_2487.JPG"))
    }

    func testCompanionDeleteHandoffExportsTextAndSHA256Batch() throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("nc-handoff-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmp) }

        let sha = String(repeating: "f", count: 64)
        let specs = [
            VerifiedPhotoMatchSpec(remotePath: "/DCIM/100APPLE/IMG_0001.JPG", filename: "IMG_0001.JPG", byteSize: 123456, sha256: sha),
            VerifiedPhotoMatchSpec(remotePath: "/DCIM/100APPLE/IMG_0002.HEIC", filename: "IMG_0002.HEIC", byteSize: 654321, sha256: sha),
        ]
        let exported = try CompanionDeleteHandoff.exportDeleteBatch(specs: specs, archiveDirectory: tmp)
        XCTAssertEqual(exported.filenames, ["IMG_0001.JPG", "IMG_0002.HEIC"])
        let txt = try String(contentsOf: exported.textListURL, encoding: .utf8)
        XCTAssertTrue(txt.contains("IMG_0001.JPG"))
        XCTAssertTrue(txt.contains("IMG_0002.HEIC"))

        let jsonData = try Data(contentsOf: exported.jsonBatchURL)
        let decoded = try JSONDecoder().decode([CompanionDeleteBatchItem].self, from: jsonData)
        XCTAssertEqual(decoded.count, 2)
        XCTAssertEqual(decoded[0].verifiedMacSHA256, sha)
    }
}

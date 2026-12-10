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
}

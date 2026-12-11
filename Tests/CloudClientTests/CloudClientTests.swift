import CloudClient
import CryptoKit
import Foundation
import XCTest

final class CloudClientTests: XCTestCase {
    func testEd25519OfflineReceiptVerificationAndTamperRejection() throws {
        let privKey = Curve25519.Signing.PrivateKey()
        let pubBase64 = privKey.publicKey.rawRepresentation.base64EncodedString()

        let payload = CloudReceiptPayload(
            licenseKey: "NC-ABCD-EF12-3456-7890",
            plan: "pro_lifetime",
            deviceHash: "deadbeef1234",
            activeCount: 1,
            maxDevices: 3,
            issuedAt: "2026-12-11T00:00:00Z",
            expiresAt: nil
        )
        let canonical = NestCleanCloudClient.canonicalPayloadData(for: payload)
        let sig = try privKey.signature(for: canonical).base64EncodedString()

        let validReceipt = CloudSignedReceipt(payload: payload, signature: sig, publicKey: pubBase64)
        XCTAssertTrue(NestCleanCloudClient.verifyOfflineSignature(for: validReceipt))

        // Tampered plan must FAIL verification!
        let tamperedPayload = CloudReceiptPayload(
            licenseKey: payload.licenseKey,
            plan: "enterprise_unlimited",
            deviceHash: payload.deviceHash,
            activeCount: 1,
            maxDevices: 99,
            issuedAt: payload.issuedAt,
            expiresAt: nil
        )
        let tampered = CloudSignedReceipt(payload: tamperedPayload, signature: sig, publicKey: pubBase64)
        XCTAssertFalse(NestCleanCloudClient.verifyOfflineSignature(for: tampered))

        // Expired receipt must FAIL even with valid signature!
        let expiredPayload = CloudReceiptPayload(
            licenseKey: payload.licenseKey,
            plan: "trial_7d",
            deviceHash: payload.deviceHash,
            activeCount: 1,
            maxDevices: 1,
            issuedAt: "2020-01-01T00:00:00Z",
            expiresAt: "2020-01-08T00:00:00Z"
        )
        let expCanonical = NestCleanCloudClient.canonicalPayloadData(for: expiredPayload)
        let expSig = try privKey.signature(for: expCanonical).base64EncodedString()
        let expired = CloudSignedReceipt(payload: expiredPayload, signature: expSig, publicKey: pubBase64)
        XCTAssertFalse(NestCleanCloudClient.verifyOfflineSignature(for: expired))
    }

    func testSemanticVersionComparison() {
        XCTAssertTrue(NestCleanCloudClient.isVersion("0.3.0", newerThan: "0.2.0"))
        XCTAssertTrue(NestCleanCloudClient.isVersion("v1.0.0", newerThan: "0.9.9"))
        XCTAssertFalse(NestCleanCloudClient.isVersion("0.2.0", newerThan: "0.2.0"))
        XCTAssertFalse(NestCleanCloudClient.isVersion("0.1.9", newerThan: "0.2.0"))
    }
}

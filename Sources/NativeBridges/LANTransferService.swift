import CryptoKit
import Foundation
import Network

/// Encrypted LAN Bonjour transfer protocol (`_nestclean._tcp`) paired once over USB.
public actor LANTransferService {
    public static let bonjourServiceType = "_nestclean._tcp"

    public struct TransferEnvelope: Codable, Sendable {
        public let kind: String // "file" | "text" | "delete_batch"
        public let filename: String?
        public let sha256: String
        public let payloadBase64: String
        public let createdAt: Date

        public init(kind: String, filename: String?, sha256: String, payloadBase64: String, createdAt: Date = Date()) {
            self.kind = kind
            self.filename = filename
            self.sha256 = sha256
            self.payloadBase64 = payloadBase64
            self.createdAt = createdAt
        }
    }

    private var listener: NWListener?
    private let pairingKey: SymmetricKey

    public init(pairingSecret: Data = Data("nestclean-local-pairing-key".utf8)) {
        self.pairingKey = SymmetricKey(data: SHA256.hash(data: pairingSecret))
    }

    public func startAdvertising() throws {
        guard listener == nil else { return }
        let params = NWParameters.tcp
        let nwListener = try NWListener(using: params)
        nwListener.service = NWListener.Service(name: Host.current().localizedName ?? "Mac", type: Self.bonjourServiceType)
        nwListener.newConnectionHandler = { conn in
            conn.start(queue: .global(qos: .utility))
        }
        nwListener.start(queue: .global(qos: .utility))
        listener = nwListener
    }

    public func stop() {
        listener?.cancel()
        listener = nil
    }

    /// Encrypts an outgoing payload with AES-GCM using the USB-established pairing key.
    public func seal(_ envelope: TransferEnvelope) throws -> Data {
        let plain = try JSONEncoder().encode(envelope)
        let sealed = try AES.GCM.seal(plain, using: pairingKey)
        guard let combined = sealed.combined else {
            throw NSError(domain: "LANTransferService", code: -1, userInfo: [NSLocalizedDescriptionKey: "AES-GCM combined box unavailable"])
        }
        return combined
    }

    /// Decrypts and authenticates an incoming payload from the paired iPhone.
    public func open(_ encrypted: Data) throws -> TransferEnvelope {
        let box = try AES.GCM.SealedBox(combined: encrypted)
        let plain = try AES.GCM.open(box, using: pairingKey)
        return try JSONDecoder().decode(TransferEnvelope.self, from: plain)
    }
}

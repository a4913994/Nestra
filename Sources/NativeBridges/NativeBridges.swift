import DeviceModels
import Foundation

public protocol USBCableProbing: Sendable {
    func probeConnectedAppleDevices() async throws -> [USBCableInfo]
}

public protocol PhotoDeviceBrowsing: Sendable {
    func startBrowsing() async
    func stopBrowsing() async
}

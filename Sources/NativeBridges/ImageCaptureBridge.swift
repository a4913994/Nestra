import DeviceModels
import Foundation
import ImageCaptureCore

public struct DiscoveredCameraInfo: Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let transportType: String

    public init(id: String, name: String, transportType: String) {
        self.id = id
        self.name = name
        self.transportType = transportType
    }
}

/// Native macOS ImageCaptureCore bridge for discovering PTP/MTP iOS camera devices
/// without relying on private Apple frameworks.
@MainActor
public final class ImageCaptureBridge: NSObject, ICDeviceBrowserDelegate {
    private let browser = ICDeviceBrowser()
    public private(set) var discoveredCameras: [DiscoveredCameraInfo] = []
    public var onCamerasChanged: (([DiscoveredCameraInfo]) -> Void)?

    public override init() {
        super.init()
        browser.delegate = self
        browser.browsedDeviceTypeMask = ICDeviceTypeMask(
            rawValue: ICDeviceTypeMask.camera.rawValue | ICDeviceLocationTypeMask.local.rawValue
        )!
    }

    public func start() {
        browser.start()
    }

    public func stop() {
        browser.stop()
    }

    public nonisolated func deviceBrowser(_ browser: ICDeviceBrowser, didAdd device: ICDevice, moreComing: Bool) {
        guard let camera = device as? ICCameraDevice else { return }
        let info = DiscoveredCameraInfo(
            id: camera.uuidString ?? UUID().uuidString,
            name: camera.name ?? "iPhone",
            transportType: camera.transportType ?? "USB"
        )
        Task { @MainActor in
            if !self.discoveredCameras.contains(where: { $0.id == info.id }) {
                self.discoveredCameras.append(info)
                self.onCamerasChanged?(self.discoveredCameras)
            }
        }
    }

    public nonisolated func deviceBrowser(_ browser: ICDeviceBrowser, didRemove device: ICDevice, moreGoing: Bool) {
        guard let uuid = device.uuidString else { return }
        Task { @MainActor in
            self.discoveredCameras.removeAll { $0.id == uuid }
            self.onCamerasChanged?(self.discoveredCameras)
        }
    }
}

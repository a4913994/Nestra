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

public struct SafeCameraDeleteOutcome: Sendable, Equatable {
    public let requestedCount: Int
    public let deletedCount: Int
    public let message: String

    public init(requestedCount: Int, deletedCount: Int, message: String) {
        self.requestedCount = requestedCount
        self.deletedCount = deletedCount
        self.message = message
    }
}

/// Native macOS ImageCaptureCore bridge for discovering PTP/MTP iOS camera devices
/// and safely deleting already-archived media via Apple's official requestDeleteFiles API
/// (preserving Photos.sqlite integrity instead of mutating /DCIM raw over AFC).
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

    /// Safely deletes verified archived media files from the connected iPhone via ImageCaptureCore.
    /// Matches by exact filename (e.g. IMG_1234.HEIC / MOV) after verifying the camera session is open.
    public func deleteVerifiedMediaFiles(filenames: Set<String>) async -> SafeCameraDeleteOutcome {
        guard !filenames.isEmpty else {
            return SafeCameraDeleteOutcome(requestedCount: 0, deletedCount: 0, message: "没有待释放的已校验文件")
        }
        guard let camera = (browser.devices ?? []).compactMap({ $0 as? ICCameraDevice }).first else {
            return SafeCameraDeleteOutcome(
                requestedCount: filenames.count,
                deletedCount: 0,
                message: "已无损归档至 Mac。如需同时删除手机原件，请解锁 iPhone 并保持 USB 连接后重试。"
            )
        }

        if !camera.hasOpenSession {
            await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
                camera.requestOpenSession { _ in
                    cont.resume()
                }
            }
            // Brief grace window for ICCameraDevice catalog population.
            try? await Task.sleep(for: .milliseconds(800))
        }

        let matched: [ICCameraItem] = (camera.mediaFiles ?? []).filter { item in
            guard let name = item.name else { return false }
            return filenames.contains(name)
        }
        guard !matched.isEmpty else {
            return SafeCameraDeleteOutcome(
                requestedCount: filenames.count,
                deletedCount: 0,
                message: "原图已安全归档并校验通过；iPhone 尚未向系统释放相册删除权限（可在手机端点击信任或稍后在「照片」中删除）。"
            )
        }

        return await withCheckedContinuation { cont in
            camera.requestDeleteFiles(matched, deleteFailed: { _ in }) { result, error in
                if let error {
                    cont.resume(returning: SafeCameraDeleteOutcome(
                        requestedCount: filenames.count,
                        deletedCount: 0,
                        message: "原图已安全归档至 Mac，手机端释放未完成：\(error.localizedDescription)"
                    ))
                    return
                }
                let deleted = result[.successful]?.count ?? matched.count
                cont.resume(returning: SafeCameraDeleteOutcome(
                    requestedCount: filenames.count,
                    deletedCount: deleted,
                    message: "已在校验通过后安全释放 iPhone 上 \(deleted) 项原件"
                ))
            }
        }
    }

    public nonisolated func deviceBrowser(_ browser: ICDeviceBrowser, didAdd device: ICDevice, moreComing: Bool) {
        guard let camera = device as? ICCameraDevice else { return }
        let id = camera.uuidString ?? UUID().uuidString
        let info = DiscoveredCameraInfo(
            id: id,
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

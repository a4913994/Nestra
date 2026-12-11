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

public enum USBCameraDeleteCapability: String, Sendable, Equatable {
    case usbDirectReady
    case iCloudRestricted
    case deviceLocked
    case unavailable
}

public struct SafeCameraDeleteOutcome: Sendable, Equatable {
    public let requestedCount: Int
    public let deletedCount: Int
    public let deletedFilenames: Set<String>
    public let lockedCount: Int
    public let catalogCount: Int
    public let message: String

    public init(
        requestedCount: Int,
        deletedCount: Int,
        deletedFilenames: Set<String> = [],
        lockedCount: Int = 0,
        catalogCount: Int = 0,
        message: String
    ) {
        self.requestedCount = requestedCount
        self.deletedCount = deletedCount
        self.deletedFilenames = deletedFilenames
        self.lockedCount = lockedCount
        self.catalogCount = catalogCount
        self.message = message
    }
}

/// Native macOS ImageCaptureCore bridge with full ICCameraDeviceDelegate catalog synchronization.
/// Properly awaits `deviceDidBecomeReady(withCompleteContentCatalog:)` before matching & calling `requestDeleteFiles`,
/// and reports exact per-file deletion receipts (never falsely claiming deletion when locked or iCloud-managed).
@MainActor
public final class ImageCaptureBridge: NSObject, ICDeviceBrowserDelegate, ICCameraDeviceDelegate {
    private let browser = ICDeviceBrowser()
    public private(set) var discoveredCameras: [DiscoveredCameraInfo] = []
    public var onCamerasChanged: (([DiscoveredCameraInfo]) -> Void)?

    private var catalogReadyIDs: Set<String> = []
    private var catalogWaiters: [String: [CheckedContinuation<Bool, Never>]] = [:]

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

    /// Lightweight proactive preflight probe: detects BEFORE user spends time curating photos
    /// whether this USB iPhone permits direct PTP deletion or has iCloud Photos enabled / screen locked.
    public func probeUSBCameraDeleteCapability() async -> USBCameraDeleteCapability {
        // Poll browser.devices briefly (up to 2.5s in 250ms steps) while ICDeviceBrowser enumerates USB PTP camera.
        for _ in 0..<10 {
            if !(browser.devices ?? []).compactMap({ $0 as? ICCameraDevice }).isEmpty {
                break
            }
            try? await Task.sleep(for: .milliseconds(250))
        }
        guard let camera = (browser.devices ?? []).compactMap({ $0 as? ICCameraDevice }).first else {
            return .unavailable
        }

        let camID = camera.uuidString ?? camera.name ?? "iphone"
        camera.delegate = self

        if !camera.hasOpenSession {
            _ = await withCheckedContinuation { (cont: CheckedContinuation<Error?, Never>) in
                camera.requestOpenSession { err in
                    cont.resume(returning: err)
                }
            }
        }

        if camera.isAccessRestrictedAppleDevice {
            return .deviceLocked
        }

        // Wait up to 4 seconds for Apple PTP capabilities to finalize.
        if !catalogReadyIDs.contains(camID) && !camera.capabilities.contains("ICCameraDeviceCanDeleteOneFile") {
            _ = await waitForCatalogReady(cameraID: camID, timeoutSeconds: 4.0)
        }

        if camera.isAccessRestrictedAppleDevice {
            return .deviceLocked
        }
        if camera.capabilities.contains("ICCameraDeviceCanDeleteOneFile") {
            return .usbDirectReady
        }
        return .iCloudRestricted
    }

    /// Safely deletes verified archived media files from the connected iPhone via ImageCaptureCore.
    /// Waits for the complete PTP content catalog, checks lock/iCloud status, and returns exact deleted filenames.
    public func deleteVerifiedMediaFiles(filenames: Set<String>) async -> SafeCameraDeleteOutcome {
        guard !filenames.isEmpty else {
            return SafeCameraDeleteOutcome(requestedCount: 0, deletedCount: 0, message: "没有待释放的已校验文件")
        }
        guard let camera = (browser.devices ?? []).compactMap({ $0 as? ICCameraDevice }).first else {
            return SafeCameraDeleteOutcome(
                requestedCount: filenames.count,
                deletedCount: 0,
                message: "已无损归档至 Mac。未检测到系统相机接口，请解锁 iPhone 并保持 USB 连接后重试。"
            )
        }

        let camID = camera.uuidString ?? camera.name ?? "iphone"
        camera.delegate = self

        if !camera.hasOpenSession {
            let openErr: Error? = await withCheckedContinuation { cont in
                camera.requestOpenSession { err in
                    cont.resume(returning: err)
                }
            }
            if let openErr {
                return SafeCameraDeleteOutcome(
                    requestedCount: filenames.count,
                    deletedCount: 0,
                    message: "原图已无损归档至 Mac；打开手机相册会话失败：\(openErr.localizedDescription)"
                )
            }
        }

        if camera.isAccessRestrictedAppleDevice {
            return SafeCameraDeleteOutcome(
                requestedCount: filenames.count,
                deletedCount: 0,
                message: "原图已安全归档至 Mac；iPhone 当前处于锁屏状态，请先解锁手机屏幕后再重试删除原件。"
            )
        }

        // Wait for Apple's complete content catalog callback (up to 12 seconds) instead of a blind short sleep!
        if !catalogReadyIDs.contains(camID) && (camera.mediaFiles ?? []).isEmpty {
            _ = await waitForCatalogReady(cameraID: camID, timeoutSeconds: 12.0)
        }

        // Give one brief tick if mediaFiles are still populating right as catalog completes.
        if (camera.mediaFiles ?? []).isEmpty {
            try? await Task.sleep(for: .milliseconds(400))
        }

        let catalog = camera.mediaFiles ?? []

        // Check Apple's real PTP delete capability: iOS omits ICCameraDeviceCanDeleteOneFile whenever iCloud Photos is enabled!
        let canDeleteOverUSB = camera.capabilities.contains("ICCameraDeviceCanDeleteOneFile")
        if !canDeleteOverUSB {
            return SafeCameraDeleteOutcome(
                requestedCount: filenames.count,
                deletedCount: 0,
                lockedCount: filenames.count,
                catalogCount: catalog.count,
                message: "原图已无损归档并校验至 Mac；但检测到这台 iPhone 开启了「iCloud 照片」，苹果系统限制禁止通过 USB 从电脑直接删除原件（已从「智能去重」移出，如需释放手机空间请在 iPhone「照片」中删除）。"
            )
        }

        let wantedLower = Set(filenames.map { $0.lowercased() })
        let matched = catalog.filter { item in
            guard let name = item.name else { return false }
            return wantedLower.contains(name.lowercased())
        }

        guard !matched.isEmpty else {
            return SafeCameraDeleteOutcome(
                requestedCount: filenames.count,
                deletedCount: 0,
                catalogCount: catalog.count,
                message: catalog.isEmpty
                    ? "原图已安全归档至 Mac；系统尚未获取到手机相册目录（请解锁 iPhone 并在手机上点「信任」）。"
                    : "原图已安全归档至 Mac；在手机当前相册目录（\(catalog.count) 项）中未找到待删文件名（可能已删除或由 iCloud 云端托管）。"
            )
        }

        let lockedItems = matched.filter { $0.isLocked }
        let deletableItems = matched.filter { !$0.isLocked }

        if deletableItems.isEmpty {
            return SafeCameraDeleteOutcome(
                requestedCount: filenames.count,
                deletedCount: 0,
                lockedCount: lockedItems.count,
                catalogCount: catalog.count,
                message: "原图已安全归档并校验通过；但手机端全部 \(lockedItems.count) 项已被系统锁定（常见于开启了 iCloud 照片优化），请在 iPhone「照片」中删除。"
            )
        }

        return await withCheckedContinuation { cont in
            camera.requestDeleteFiles(deletableItems, deleteFailed: { _ in }) { result, error in
                let succeeded = result[.successful] ?? []
                let failed = result[.failed] ?? []
                let deletedNames = Set(succeeded.compactMap { $0.name })
                let deletedCount = deletedNames.count

                if deletedCount == 0 {
                    let reason = error?.localizedDescription ?? (failed.isEmpty ? "iOS 拒绝了 USB 删除请求（若已开启 iCloud 照片，苹果会禁止通过电脑直接删除）" : "手机端拒绝删除 \(failed.count) 项（若已开启 iCloud 照片，苹果会禁止通过电脑直接删除）")
                    cont.resume(returning: SafeCameraDeleteOutcome(
                        requestedCount: filenames.count,
                        deletedCount: 0,
                        deletedFilenames: [],
                        lockedCount: lockedItems.count,
                        catalogCount: catalog.count,
                        message: "原图已安全归档至 Mac；手机端未删除：\(reason)"
                    ))
                    return
                }

                let extraNote = lockedItems.count > 0 ? "（另有 \(lockedItems.count) 项受系统/iCloud 锁定未删）" : ""
                cont.resume(returning: SafeCameraDeleteOutcome(
                    requestedCount: filenames.count,
                    deletedCount: deletedCount,
                    deletedFilenames: deletedNames,
                    lockedCount: lockedItems.count,
                    catalogCount: catalog.count,
                    message: "已在校验通过后真正删除 iPhone 上 \(deletedCount) 项原件\(extraNote)"
                ))
            }
        }
    }

    private func waitForCatalogReady(cameraID: String, timeoutSeconds: Double) async -> Bool {
        if catalogReadyIDs.contains(cameraID) { return true }
        return await withCheckedContinuation { cont in
            catalogWaiters[cameraID, default: []].append(cont)
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(timeoutSeconds))
                self?.resolveCatalogWaiters(cameraID: cameraID, ready: false)
            }
        }
    }

    private func resolveCatalogWaiters(cameraID: String, ready: Bool) {
        if ready {
            catalogReadyIDs.insert(cameraID)
        }
        guard let waiters = catalogWaiters.removeValue(forKey: cameraID), !waiters.isEmpty else { return }
        for w in waiters {
            w.resume(returning: ready)
        }
    }

    // MARK: - ICDeviceBrowserDelegate

    public nonisolated func deviceBrowser(_ browser: ICDeviceBrowser, didAdd device: ICDevice, moreComing: Bool) {
        guard let camera = device as? ICCameraDevice else { return }
        let id = camera.uuidString ?? camera.name ?? UUID().uuidString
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
        let uuid = device.uuidString ?? device.name ?? ""
        Task { @MainActor in
            self.catalogReadyIDs.remove(uuid)
            self.resolveCatalogWaiters(cameraID: uuid, ready: false)
            self.discoveredCameras.removeAll { $0.id == uuid }
            self.onCamerasChanged?(self.discoveredCameras)
        }
    }

    // MARK: - ICCameraDeviceDelegate

    public nonisolated func device(_ device: ICDevice, didOpenSessionWithError error: Error?) {}

    public nonisolated func device(_ device: ICDevice, didCloseSessionWithError error: Error?) {
        let id = device.uuidString ?? device.name ?? ""
        Task { @MainActor in
            self.catalogReadyIDs.remove(id)
        }
    }

    public nonisolated func didRemove(_ device: ICDevice) {
        let id = device.uuidString ?? device.name ?? ""
        Task { @MainActor in
            self.catalogReadyIDs.remove(id)
            self.resolveCatalogWaiters(cameraID: id, ready: false)
        }
    }

    public nonisolated func deviceDidBecomeReady(withCompleteContentCatalog device: ICCameraDevice) {
        let id = device.uuidString ?? device.name ?? "iphone"
        Task { @MainActor in
            self.resolveCatalogWaiters(cameraID: id, ready: true)
        }
    }

    public nonisolated func cameraDevice(_ camera: ICCameraDevice, didAdd items: [ICCameraItem]) {}
    public nonisolated func cameraDevice(_ camera: ICCameraDevice, didRemove items: [ICCameraItem]) {}
    public nonisolated func cameraDevice(_ camera: ICCameraDevice, didReceiveThumbnail thumbnail: CGImage?, for item: ICCameraItem, error: Error?) {}
    public nonisolated func cameraDevice(_ camera: ICCameraDevice, didReceiveMetadata metadata: [AnyHashable: Any]?, for item: ICCameraItem, error: Error?) {}
    public nonisolated func cameraDevice(_ camera: ICCameraDevice, didRenameItems items: [ICCameraItem]) {}
    public nonisolated func cameraDeviceDidChangeCapability(_ camera: ICCameraDevice) {}
    public nonisolated func cameraDevice(_ camera: ICCameraDevice, didReceivePTPEvent eventData: Data) {}
    public nonisolated func deviceDidBecomeReadyWithCompleteContentCatalog(_ device: ICCameraDevice) {
        let id = device.uuidString ?? device.name ?? "iphone"
        Task { @MainActor in
            self.resolveCatalogWaiters(cameraID: id, ready: true)
        }
    }
    public nonisolated func cameraDeviceDidRemoveAccessRestriction(_ device: ICDevice) {}
    public nonisolated func cameraDeviceDidEnableAccessRestriction(_ device: ICDevice) {}
}

import DeviceModels
import Foundation
import IOKit
import IOKit.usb

/// Reads real negotiated USB link speed and device identity for connected Apple iOS devices via macOS IOKit.
public struct IOKitUSBProbe: USBCableProbing, Sendable {
    private static let appleVendorID = 0x05ac

    public init() {}

    public func probeConnectedAppleDevices() async throws -> [USBCableInfo] {
        guard let matching = IOServiceMatching("IOUSBHostDevice") else {
            return []
        }

        var iterator: io_iterator_t = 0
        let kr = IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator)
        guard kr == KERN_SUCCESS else {
            return []
        }
        defer { IOObjectRelease(iterator) }

        var results: [USBCableInfo] = []
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }

            guard let vendorID = intProperty(service, key: "idVendor"),
                  vendorID == Self.appleVendorID else {
                continue
            }

            let productName = stringProperty(service, key: "USB Product Name")
                ?? stringProperty(service, key: "kUSBProductString")
                ?? "Apple USB Device"

            // Focus on iPhone / iPad devices.
            let lower = productName.lowercased()
            guard lower.contains("iphone") || lower.contains("ipad") else {
                continue
            }

            let serial = stringProperty(service, key: "USB Serial Number")
                ?? stringProperty(service, key: "kUSBSerialNumberString")
            // "Device Speed" is 0-based (0=Low, 1=Full, 2=High 480Mb/s, 3=Super 5Gb/s, 4=Super+ 10Gb/s).
            // "USBSpeed" on IOUSBHostFamily is 1-based (1=Low, 2=Full, 3=High 480Mb/s, 4=Super 5Gb/s).
            let usbSpeedCode: Int = {
                if let devSpeed = intProperty(service, key: "Device Speed") {
                    return devSpeed
                }
                if let hostSpeed = intProperty(service, key: "USBSpeed") {
                    return max(0, hostSpeed - 1)
                }
                return 2
            }()
            let (mbps, label, advice) = Self.interpretSpeed(code: usbSpeedCode)
            let powerMa = intProperty(service, key: "kUSBRequestedPower")

            results.append(
                USBCableInfo(
                    productName: productName,
                    serialNumber: serial,
                    linkSpeedMbps: mbps,
                    speedLabel: label,
                    maxBusPowerMa: powerMa,
                    advice: advice
                )
            )
        }
        return results
    }

    public static func interpretSpeed(code: Int) -> (mbps: Int, label: String, advice: String) {
        switch code {
        case 0:
            return (1, "USB 1.0 (1.5 Mb/s)", "极低速连接，建议更换数据线")
        case 1:
            return (12, "USB 1.1 (12 Mb/s)", "低速连接，传输大视频会很慢")
        case 2:
            return (480, "USB 2.0 (480 Mb/s)", "标准充电线速率；Pro 机型换 USB 3 线可提速 10–20 倍")
        case 3:
            return (5000, "USB 3.0 (5 Gb/s)", "高速连接，适合导出大视频与加密备份")
        case 4:
            return (10000, "USB 3.1/3.2 (10 Gb/s)", "满速 USB-C 传输通道")
        case 5:
            return (20000, "USB 3.2 Gen 2x2 (20 Gb/s)", "超高速传输通道")
        default:
            return (480, "USB (code \(code))", "已建立 USB 数据连接")
        }
    }

    private func intProperty(_ service: io_registry_entry_t, key: String) -> Int? {
        guard let prop = IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() else {
            return nil
        }
        return (prop as? NSNumber)?.intValue
    }

    private func stringProperty(_ service: io_registry_entry_t, key: String) -> String? {
        guard let prop = IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() else {
            return nil
        }
        return prop as? String
    }
}

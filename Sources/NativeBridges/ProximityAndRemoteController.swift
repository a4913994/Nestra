import ApplicationServices
import CoreGraphics
import Foundation

public enum ProximityState: String, Sendable, Equatable {
    case near
    case away
}

/// Smooths noisy CoreBluetooth RSSI readings with EMA + hysteresis to trigger Mac auto-lock
/// reliably without false locks (Step 10 & Risk #15 compliant: locks only, never stores login password).
public struct ProximityLockEvaluator: Sendable {
    public let lockThresholdRSSI: Double
    public let returnThresholdRSSI: Double
    public let consecutiveAwaySamplesRequired: Int
    public let alpha: Double

    public private(set) var smoothedRSSI: Double?
    public private(set) var state: ProximityState = .near
    private var awayStreak = 0

    public init(
        lockThresholdRSSI: Double = -78.0,
        returnThresholdRSSI: Double = -68.0,
        consecutiveAwaySamplesRequired: Int = 3,
        alpha: Double = 0.35
    ) {
        self.lockThresholdRSSI = lockThresholdRSSI
        self.returnThresholdRSSI = returnThresholdRSSI
        self.consecutiveAwaySamplesRequired = max(1, consecutiveAwaySamplesRequired)
        self.alpha = alpha
    }

    /// Feeds a new BLE RSSI sample (in dBm, negative numbers like -55 near / -85 far).
    /// Returns `true` on the transition from `.near` -> `.away` when Mac should lock.
    public mutating func ingest(rssi: Double) -> Bool {
        if let prev = smoothedRSSI {
            smoothedRSSI = alpha * rssi + (1.0 - alpha) * prev
        } else {
            smoothedRSSI = rssi
        }
        guard let current = smoothedRSSI else { return false }

        if state == .near {
            if current <= lockThresholdRSSI {
                awayStreak += 1
                if awayStreak >= consecutiveAwaySamplesRequired {
                    state = .away
                    awayStreak = 0
                    return true
                }
            } else {
                awayStreak = 0
            }
        } else {
            if current >= returnThresholdRSSI {
                state = .near
                awayStreak = 0
            }
        }
        return false
    }
}

public enum PresentationCommand: String, Codable, Sendable {
    case nextSlide = "next_slide"
    case previousSlide = "previous_slide"
    case playPause = "play_pause"
    case toggleFullscreen = "toggle_fullscreen"
}

/// Executes presentation remote commands on macOS via CGEvent (requires Accessibility permission)
/// and safe screen lock via `pmset displaysleepnow` (never stores or replays user login passwords).
public struct MacRemoteActionExecutor: Sendable {
    public init() {}

    public func hasAccessibilityPermission() -> Bool {
        AXIsProcessTrusted()
    }

    public func lockScreenSafely() throws {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        proc.arguments = ["displaysleepnow"]
        try proc.run()
    }

    @discardableResult
    public func executePresentationCommand(_ command: PresentationCommand) -> Bool {
        guard hasAccessibilityPermission() else { return false }
        let keyCode: CGKeyCode
        var flags: CGEventFlags = []
        switch command {
        case .nextSlide:
            keyCode = 124 // Right Arrow
        case .previousSlide:
            keyCode = 123 // Left Arrow
        case .playPause:
            keyCode = 49 // Space
        case .toggleFullscreen:
            keyCode = 3 // 'f' with Ctrl+Cmd
            flags = [.maskControl, .maskCommand]
        }
        guard let src = CGEventSource(stateID: .hidSystemState),
              let down = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: true),
              let up = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: false) else {
            return false
        }
        down.flags = flags
        up.flags = flags
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
        return true
    }
}

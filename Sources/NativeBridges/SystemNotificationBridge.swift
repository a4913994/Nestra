import Foundation
import UserNotifications

/// Native macOS Notification Center bridge (Ship-Readiness #61).
/// Strictly guarded for `.app` bundle execution so unit tests and CLI binaries never crash (Risk #9).
public actor SystemNotificationBridge {
    public static let shared = SystemNotificationBridge()
    private var requestedAuthorization = false

    private var isAppBundleContext: Bool {
        Bundle.main.bundleURL.pathExtension == "app" && Bundle.main.bundleIdentifier != nil
    }

    public func post(title: String, body: String) async {
        guard isAppBundleContext else { return }

        let center = UNUserNotificationCenter.current()
        if !requestedAuthorization {
            requestedAuthorization = true
            _ = try? await center.requestAuthorization(options: [.alert, .sound])
        }

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default

        let req = UNNotificationRequest(
            identifier: "nestclean-\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        try? await center.add(req)
    }
}

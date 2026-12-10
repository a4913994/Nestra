import AppKit
import DesignTokens
import DeviceModels
import SwiftUI

/// Native macOS MenuBarExtra popover panel for quick status, clipboard-to-iPhone transfer, and main window activation.
public struct MenuBarPopoverView: View {
    let store: NestCleanAppStore
    let onOpenMainWindow: () -> Void

    public init(store: NestCleanAppStore, onOpenMainWindow: @escaping () -> Void) {
        self.store = store
        self.onOpenMainWindow = onOpenMainWindow
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "iphone.gen3")
                    .font(.title2)
                    .foregroundStyle(NestColors.brandAccent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.overview?.device.name ?? "NestClean")
                        .font(.headline)
                    Text(store.overview.map { "\($0.device.modelName) · 剩余 \(ByteFormat.gbString($0.storage.availableBytes))" } ?? "等待 iPhone 连接")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Circle()
                    .fill(store.isDaemonConnected ? NestColors.statusOnline : NestColors.statusCaution)
                    .frame(width: 8, height: 8)
            }

            Divider()

            VStack(spacing: 6) {
                Button {
                    onOpenMainWindow()
                } label: {
                    Label("打开 NestClean 主窗口", systemImage: "macwindow")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.borderedProminent)
                .tint(NestColors.brandAccent)

                Button {
                    if let str = NSPasteboard.general.string(forType: .string), !str.isEmpty {
                        store.showToast(.info, "已准备加密发送剪贴板文本（\(str.count) 字）到 iPhone")
                    }
                } label: {
                    Label("发送剪贴板到 iPhone", systemImage: "doc.on.clipboard")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.bordered)

                Button {
                    Task { await store.evaluateConnectionState() }
                } label: {
                    Label("刷新设备与存储状态", systemImage: "arrow.clockwise")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.bordered)
            }

            Divider()

            HStack {
                SettingsLink {
                    Text("设置…")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                Spacer()
                Button("退出 NestClean") {
                    NSApp.terminate(nil)
                }
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(width: 280)
    }
}

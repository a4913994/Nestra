import DesignTokens
import SwiftUI

/// Standard macOS Preferences window wired to `⌘,` via the `Settings` scene (per axiom-macos/skills/settings.md).
public struct NestCleanSettingsView: View {
    let store: NestCleanAppStore

    @AppStorage("nestclean.autoArchiveOnPlugIn") private var autoArchiveOnPlugIn = false
    @AppStorage("nestclean.verifySHA256BeforeDelete") private var verifySHA256BeforeDelete = true
    @AppStorage("nestclean.bleAutoLockEnabled") private var bleAutoLockEnabled = false
    @AppStorage("nestclean.visionMaxConcurrency") private var visionMaxConcurrency = 4

    public init(store: NestCleanAppStore) {
        self.store = store
    }

    public var body: some View {
        TabView {
            Form {
                Section("相册与归档安全") {
                    Toggle("删除前强制校验原图大小与 SHA-256（推荐）", isOn: $verifySHA256BeforeDelete)
                    Toggle("插线连接 iPhone 后自动运行增量归档", isOn: $autoArchiveOnPlugIn)
                    LabeledContent("默认归档路径", value: store.archiveDirectory.path)
                        .font(.caption.monospaced())
                }
                Section("端侧 AI 性能") {
                    Stepper("Apple Vision 并发数：\(visionMaxConcurrency)", value: $visionMaxConcurrency, in: 1...8)
                }
            }
            .formStyle(.grouped)
            .tabItem {
                Label("通用与归档", systemImage: "gearshape")
            }

            Form {
                Section("iPhone 伴侣端联动") {
                    Toggle("携带 iPhone 离开时自动锁屏（CoreBluetooth）", isOn: $bleAutoLockEnabled)
                    Text("安全说明：NestClean 仅调用系统锁屏指令，绝不记录或回放你的 macOS 登录密码。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
            .tabItem {
                Label("跨端联动", systemImage: "iphone.and.arrow.forward")
            }

            Form {
                Section("后台守护进程 (nestclean-daemon)") {
                    LabeledContent("运行状态", value: store.isDaemonConnected ? "已连接" : "未连接")
                    if let ping = store.daemonPing {
                        LabeledContent("版本", value: "v\(ping.version) (RPC \(ping.protocolVersion))")
                        LabeledContent("PID", value: "\(ping.pid)")
                            .monospacedDigit()
                        LabeledContent("Unix Socket", value: ping.socketPath)
                            .font(.caption.monospaced())
                    }
                    Button("重新探测并刷新状态") {
                        Task { await store.evaluateConnectionState() }
                    }
                }
            }
            .formStyle(.grouped)
            .tabItem {
                Label("诊断", systemImage: "stethoscope")
            }
        }
        .scenePadding()
        .frame(width: 520, height: 300)
    }
}

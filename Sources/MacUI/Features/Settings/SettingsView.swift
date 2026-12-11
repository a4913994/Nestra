import AppKit
import DesignTokens
import DeviceModels
import NativeBridges
import SwiftUI

/// Native macOS Preferences window wired to `⌘,` & MenuBarExtra via the `Settings` scene.
public struct NestCleanSettingsView: View {
    let store: NestCleanAppStore

    @AppStorage("nestclean.autoArchiveOnPlugIn") private var autoArchiveOnPlugIn = false
    @AppStorage("nestclean.verifySHA256BeforeDelete") private var verifySHA256BeforeDelete = true
    @AppStorage("nestclean.visionMaxConcurrency") private var visionMaxConcurrency = 4

    public init(store: NestCleanAppStore) {
        self.store = store
    }

    public var body: some View {
        TabView {
            Form {
                Section("界面外观") {
                    Picker("外观模式", selection: Binding(
                        get: { store.appearanceMode },
                        set: { store.appearanceMode = $0 }
                    )) {
                        ForEach(AppAppearanceMode.allCases, id: \.self) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("相册与归档安全") {
                    Toggle("删除前强制校验原图大小与 SHA-256（推荐）", isOn: $verifySHA256BeforeDelete)
                    Toggle("插线连接 iPhone 后提醒运行资料归档", isOn: $autoArchiveOnPlugIn)
                    HStack {
                        LabeledContent("默认归档目录", value: store.archiveDirectory.path)
                            .font(.caption.monospaced())
                        Button("更改…") { pickArchiveDirectory() }
                        Button("访达") {
                            try? FileManager.default.createDirectory(at: store.archiveDirectory, withIntermediateDirectories: true)
                            NSWorkspace.shared.open(store.archiveDirectory)
                        }
                    }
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
                Section("远程云端知识库与授权服务 (nestclean-server)") {
                    TextField("服务端地址", text: Binding(
                        get: { store.cloudServerURL },
                        set: { store.cloudServerURL = $0 }
                    ), prompt: Text("http://127.0.0.1:8787 或 https://api.yourdomain.com"))
                    LabeledContent("Pro 授权状态", value: store.isProLicenseActive ? "已激活（Ed25519 离线验签）" : "未激活")
                    HStack {
                        Button("打开远程服务与激活码面板…") {
                            store.showLicenseModal = true
                            for win in NSApp.windows where win.canBecomeMain {
                                win.makeKeyAndOrderFront(nil)
                            }
                            NSApp.activate(ignoringOtherApps: true)
                        }
                        Button("立即同步云端应用攻略") {
                            Task { await store.enrichAppsFromCloudServer(force: true) }
                        }
                        .disabled(store.cloudServerURL.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    Text("隐私承诺：远程服务仅接收公开 Bundle ID 查询 App Store 下架与清理攻略，绝不上传照片或设备隐私。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
            .tabItem {
                Label("云端与授权", systemImage: "cloud")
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
                    HStack {
                        Button("重新探测并刷新状态") {
                            Task { await store.evaluateConnectionState() }
                        }
                        Button("在访达中打开运行日志") {
                            let logURL = FileManager.default.homeDirectoryForCurrentUser
                                .appendingPathComponent("Library/Logs/NestClean/nestclean.jsonl")
                            if FileManager.default.fileExists(atPath: logURL.path) {
                                NSWorkspace.shared.activateFileViewerSelecting([logURL])
                            } else {
                                NSWorkspace.shared.open(logURL.deletingLastPathComponent())
                            }
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .tabItem {
                Label("诊断与日志", systemImage: "stethoscope")
            }
        }
        .scenePadding()
        .frame(width: 540, height: 340)
    }

    private func pickArchiveDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "设为归档目录"
        if panel.runModal() == .OK, let url = panel.url {
            store.archiveDirectory = url
            store.showToast(.success, "原图归档目录已更新为「\(url.lastPathComponent)」")
        }
    }
}

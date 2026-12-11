import AppKit
import DesignTokens
import DeviceModels
import NativeBridges
import SwiftUI

/// Native macOS Preferences window (100% Pure Local, Offline-First, Live Bilingual i18n Switching!).
public struct NestCleanSettingsView: View {
    let store: NestCleanAppStore

    @AppStorage("nestclean.autoArchiveOnPlugIn") private var autoArchiveOnPlugIn = false
    @AppStorage("nestclean.verifySHA256BeforeDelete") private var verifySHA256BeforeDelete = true
    @AppStorage("nestclean.visionMaxConcurrency") private var visionMaxConcurrency = 4

    public init(store: NestCleanAppStore) {
        self.store = store
    }

    public var body: some View {
        let l10n = NestL10n.shared
        TabView {
            Form {
                Section(L("语言与外观", "Language & Appearance")) {
                    Picker(L("界面语言", "Language"), selection: Binding(
                        get: { l10n.language },
                        set: { l10n.language = $0 }
                    )) {
                        ForEach(AppLanguage.allCases) { lang in
                            Text(lang.displayName).tag(lang)
                        }
                    }
                    .pickerStyle(.segmented)

                    Picker(L("外观模式", "Appearance"), selection: Binding(
                        get: { store.appearanceMode },
                        set: { store.appearanceMode = $0 }
                    )) {
                        ForEach(AppAppearanceMode.allCases, id: \.self) { mode in
                            Text(appearanceTitle(mode)).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section(L("相册与归档安全", "Photos & Archive Safety")) {
                    Toggle(L("删除前强制校验原图大小与 SHA-256（推荐）", "Verify original file size & SHA-256 before deletion"), isOn: $verifySHA256BeforeDelete)
                    Toggle(L("插线连接 iPhone 后提醒运行资料归档", "Remind to archive device data on USB connect"), isOn: $autoArchiveOnPlugIn)
                    HStack {
                        LabeledContent(L("默认归档目录", "Archive Folder"), value: store.archiveDirectory.path)
                            .font(.caption.monospaced())
                        Button(L("更改…", "Change…")) { pickArchiveDirectory() }
                        Button(L("访达", "Finder")) {
                            try? FileManager.default.createDirectory(at: store.archiveDirectory, withIntermediateDirectories: true)
                            NSWorkspace.shared.open(store.archiveDirectory)
                        }
                    }
                }

                Section(L("本地应用百科与端侧 AI", "Local App Knowledge & On-Device AI")) {
                    LabeledContent(
                        L("内置本地应用百科", "Built-in Local App Guides"),
                        value: L("\(LocalAppKnowledgeBase.entries.count) 款常见中英文应用（100% 离线可用）", "\(LocalAppKnowledgeBase.entries.count) popular iOS apps (100% offline)")
                    )
                    Stepper(
                        L("Apple Vision 并发数：\(visionMaxConcurrency)", "Apple Vision Concurrency: \(visionMaxConcurrency)"),
                        value: $visionMaxConcurrency,
                        in: 1...8
                    )
                }
            }
            .formStyle(.grouped)
            .tabItem {
                Label(L("通用与语言", "General"), systemImage: "gearshape")
            }

            Form {
                Section(L("本地守护进程 (nestclean-daemon)", "Local Background Daemon")) {
                    LabeledContent(L("运行状态", "Status"), value: store.isDaemonConnected ? L("已连接", "Connected") : L("未连接", "Disconnected"))
                    if let ping = store.daemonPing {
                        LabeledContent(L("版本", "Version"), value: "v\(ping.version) (RPC \(ping.protocolVersion))")
                        LabeledContent("PID", value: "\(ping.pid)")
                            .monospacedDigit()
                        LabeledContent("Unix Socket", value: ping.socketPath)
                            .font(.caption.monospaced())
                    }
                    HStack {
                        Button(L("重新探测并刷新状态", "Re-probe & Refresh")) {
                            Task { await store.evaluateConnectionState() }
                        }
                        Button(L("在访达中打开运行日志", "Reveal Log in Finder")) {
                            let logURL = FileManager.default.homeDirectoryForCurrentUser
                                .appendingPathComponent("Library/Logs/NestClean/nestclean.jsonl")
                            if FileManager.default.fileExists(atPath: logURL.path) {
                                NSWorkspace.shared.activateFileViewerSelecting([logURL])
                            } else {
                                NSWorkspace.shared.open(logURL.deletingLastPathComponent())
                            }
                        }
                    }
                    Text(L(
                        "隐私承诺：NestClean 100% 本地运行，无需注册账号，不部署私有服务端，绝不上传照片或设备隐私。",
                        "Privacy Pledge: NestClean runs 100% locally with no account, no private server, and zero photo or device telemetry uploads."
                    ))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
            .tabItem {
                Label(L("诊断与隐私", "Diagnostics"), systemImage: "stethoscope")
            }
        }
        .scenePadding()
        .frame(width: 560, height: 390)
    }

    private func appearanceTitle(_ mode: AppAppearanceMode) -> String {
        switch mode {
        case .system: return L("跟随系统", "System")
        case .darkGlass: return L("深色", "Dark")
        case .lightGlass: return L("浅色", "Light")
        }
    }

    private func pickArchiveDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = L("设为归档目录", "Set Archive Folder")
        if panel.runModal() == .OK, let url = panel.url {
            store.archiveDirectory = url
            store.showToast(.success, L("原图归档目录已更新为「\(url.lastPathComponent)」", "Archive folder set to \"\(url.lastPathComponent)\""))
        }
    }
}

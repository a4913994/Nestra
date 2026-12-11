import AppKit
import DesignTokens
import DeviceModels
import MacUI
import SwiftUI

@MainActor
final class NestCleanAppDelegate: NSObject, NSApplicationDelegate {
    var onWillTerminate: (@MainActor () -> Void)?
    var onOpenDroppedURLs: (@MainActor ([URL]) -> Void)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// Ship-Readiness #11/#15: clicking the Dock icon restores the main window instead of doing nothing.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            for win in sender.windows where win.canBecomeMain {
                win.makeKeyAndOrderFront(nil)
            }
        }
        sender.activate(ignoringOtherApps: true)
        return true
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        let fileURLs = urls.filter { $0.isFileURL }
        if !fileURLs.isEmpty {
            onOpenDroppedURLs?(fileURLs)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        onWillTerminate?()
    }
}

struct NestCleanCommands: Commands {
    let store: NestCleanAppStore

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("扫描本地照片文件夹…") {
                let panel = NSOpenPanel()
                panel.canChooseDirectories = true
                panel.canChooseFiles = false
                panel.prompt = "扫描目录"
                if panel.runModal() == .OK, let url = panel.url {
                    Task { await store.scanMediaDirectory(url) }
                }
            }
            .keyboardShortcut("o", modifiers: [.command, .shift])
        }

        CommandMenu("前往") {
            Button("后退") {
                store.router.goBack()
            }
            .keyboardShortcut("[", modifiers: .command)
            .disabled(!store.router.canGoBack)

            Button("前进") {
                store.router.goForward()
            }
            .keyboardShortcut("]", modifiers: .command)
            .disabled(!store.router.canGoForward)

            Divider()

            Button("硬件检测报告…") {
                store.showHardwareReport = true
            }
            .keyboardShortcut("i", modifiers: [.command, .option])
        }

        CommandGroup(after: .appInfo) {
            Button("检查更新…") {
                Task { await store.checkForUpdates(silent: false) }
            }
        }

        CommandMenu("设备") {
            Button("命令面板…") {
                store.showCommandPalette.toggle()
            }
            .keyboardShortcut("k", modifiers: .command)

            Divider()

            Button("重新检测连接") {
                Task { await store.evaluateConnectionState() }
            }
            .keyboardShortcut("r", modifiers: .command)

            Button(store.isSandboxPreview ? "退出体验模式" : "进入体验模式") {
                Task {
                    if store.isSandboxPreview {
                        await store.exitSandboxPreview()
                    } else {
                        await store.enterSandboxPreview()
                    }
                }
            }
            .keyboardShortcut("d", modifiers: [.command, .shift])

            Button("整理主屏幕") {
                store.router.navigate(to: .homeScreen)
            }
            .keyboardShortcut("h", modifiers: [.command, .shift])
        }

        CommandMenu("工作区") {
            ForEach(WorkspaceTab.allCases) { tab in
                Button(tab.title) {
                    store.router.switchTab(tab)
                }
                .keyboardShortcut(KeyEquivalent(tab.shortcutDigit), modifiers: .command)
            }
        }
    }
}

@main
struct NestCleanApp: App {
    @NSApplicationDelegateAdaptor(NestCleanAppDelegate.self) private var appDelegate
    @State private var store = NestCleanAppStore()

    var body: some Scene {
        WindowGroup("NestClean", id: "main") {
            NestCleanRootView(store: store)
                .frame(minWidth: 1020, minHeight: 680)
                .tint(NestColors.celadon)
                .task {
                    appDelegate.onWillTerminate = { [store] in
                        Task.detached {
                            await store.shutdown()
                        }
                    }
                    appDelegate.onOpenDroppedURLs = { [store] urls in
                        guard let first = urls.first else { return }
                        var isDir: ObjCBool = false
                        let target = (FileManager.default.fileExists(atPath: first.path, isDirectory: &isDir) && isDir.boolValue)
                            ? first
                            : first.deletingLastPathComponent()
                        Task {
                            if store.handshakePhase != .ready {
                                await store.enterSandboxPreview()
                            }
                            await store.scanMediaDirectory(target)
                        }
                    }
                    await store.bootstrap()
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1120, height: 740)
        .commands {
            NestCleanCommands(store: store)
        }

        MenuBarExtra("NestClean", systemImage: "iphone.gen3") {
            MenuBarPopoverView(store: store) {
                for win in NSApp.windows where win.canBecomeMain {
                    win.makeKeyAndOrderFront(nil)
                }
                NSApp.activate(ignoringOtherApps: true)
            }
        }
        .menuBarExtraStyle(.window)

        Settings {
            NestCleanSettingsView(store: store)
        }
    }
}

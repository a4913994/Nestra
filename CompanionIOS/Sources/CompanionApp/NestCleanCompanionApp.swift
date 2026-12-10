#if os(iOS)
import SwiftUI

@main
struct NestCleanCompanionApp: App {
    var body: some Scene {
        WindowGroup {
            TabView {
                CompanionMacStatusView()
                    .tabItem { Label("Mac 联动", systemImage: "laptopcomputer") }
                CompanionRemoteView()
                    .tabItem { Label("演示遥控", systemImage: "play.rectangle") }
                CompanionTransferView()
                    .tabItem { Label("加密互传", systemImage: "arrow.left.arrow.right") }
                CompanionDeleteConfirmView()
                    .tabItem { Label("删图确认", systemImage: "trash") }
            }
        }
    }
}

struct CompanionMacStatusView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "lock.laptopcomputer").font(.system(size: 48)).foregroundStyle(.teal)
            Text("离开自动锁屏").font(.title2.bold())
            Text("通过 CoreBluetooth 监测与已配对 Mac 的实时距离，走开自动锁屏，回来配合 Touch ID / Apple Watch 快速解锁。")
                .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }.padding()
    }
}

struct CompanionRemoteView: View {
    var body: some View {
        VStack(spacing: 20) {
            Text("演讲遥控器").font(.title2.bold())
            HStack(spacing: 24) {
                Button("上一页") {}
                Button("播放 / 暂停") {}
                Button("下一页") {}
            }.buttonStyle(.borderedProminent)
        }.padding()
    }
}

struct CompanionTransferView: View {
    var body: some View {
        VStack(spacing: 12) {
            Text("局域网加密互传").font(.title2.bold())
            Text("与 Mac 在同一局域网下使用首次插线协商的 AES-GCM 密钥免扫码互传照片、文件与文本。")
                .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }.padding()
    }
}

struct CompanionDeleteConfirmView: View {
    var body: some View {
        VStack(spacing: 12) {
            Text("确认移入「最近删除」").font(.title2.bold())
            Text("仅接收已在 Mac 端通过 SHA-256 完整原图校验的待删列表，删除后保留在系统「最近删除」30 天。")
                .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }.padding()
    }
}
#endif

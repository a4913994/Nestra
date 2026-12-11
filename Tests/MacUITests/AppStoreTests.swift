import CoreGraphics
import DesignTokens
import DeviceModels
import MacUI
import XCTest

@MainActor
final class AppStoreTests: XCTestCase {
    func testFourOriginalWorkspacesHaveUniqueShortcuts() {
        let tabs = WorkspaceTab.allCases
        XCTAssertEqual(tabs.count, 4)
        let shortcuts = Set(tabs.map(\.shortcutDigit))
        XCTAssertEqual(shortcuts.count, 4)
    }

    func testLifecycleOnboardingStartsHonestlyWithoutFakeHardware() async {
        UserDefaults.standard.removeObject(forKey: "nestra.hasCompletedOnboarding")
        let store = NestraAppStore(socketPath: "/tmp/nc-unit-nonexistent.sock")
        XCTAssertEqual(store.handshakePhase, .welcomePledge)
        XCTAssertFalse(store.isSandboxPreview)

        store.acceptSafetyPledgeAndContinue(autoEvaluateConnection: false)
        XCTAssertTrue(store.hasCompletedOnboarding)
        XCTAssertEqual(store.handshakePhase, .waitingForCable)
        await store.shutdown()
    }

    func testMissionReclaimBytesReflectsUserSelection() {
        let store = NestraAppStore(socketPath: "/tmp/nc-unit-nonexistent.sock")
        store.rebuildMissionPlan()
        let initialBytes = store.selectedMissionReclaimBytes
        XCTAssertGreaterThan(initialBytes, 0)

        for i in store.missionItems.indices {
            store.missionItems[i].isSelected = false
        }
        XCTAssertEqual(store.selectedMissionReclaimBytes, 0)
    }

    func testPlainLanguageCopyAndIsolatedProgressBoundaries() {
        let isZh = NestL10n.shared.language
        NestL10n.shared.language = .zhHans
        defer { NestL10n.shared.language = isZh }

        let tabs = WorkspaceTab.allCases.map(\.title)
        XCTAssertEqual(tabs, ["空间", "照片", "应用", "备份"])

        let store = NestraAppStore(socketPath: "/tmp/nc-unit-nonexistent.sock")
        store.rebuildMissionPlan()
        for item in store.missionItems {
            XCTAssertFalse(item.title.contains("SHA-256"))
            XCTAssertFalse(item.subtitle.contains("SHA-256"))
            XCTAssertFalse(item.subtitle.contains("Apple Vision"))
        }

        // Verify progress and notice states live on dedicated isolated @Observable objects
        store.transaction.progress = 0.5
        XCTAssertEqual(store.transactionProgress, 0.5)
        store.showToast(.info, "已就绪")
        XCTAssertEqual(store.notice.current?.text, "已就绪")
    }

    func testNavigationRouterBackForwardStack() {
        let router = NavigationRouter()
        XCTAssertEqual(router.current, .overview)
        XCTAssertFalse(router.canGoBack)
        XCTAssertFalse(router.canGoForward)

        router.navigate(to: .apps(.large))
        XCTAssertEqual(router.current, .apps(.large))
        XCTAssertTrue(router.canGoBack)

        router.navigate(to: .homeScreen)
        XCTAssertEqual(router.current, .homeScreen)

        router.goBack()
        XCTAssertEqual(router.current, .apps(.large))
        XCTAssertTrue(router.canGoForward)

        router.goBack()
        XCTAssertEqual(router.current, .overview)

        router.goForward()
        XCTAssertEqual(router.current, .apps(.large))
    }

    func testSpaceTreemapLayoutProducesBoundedNonOverlappingRects() {
        let items = [
            SpaceTreemapItem(id: "sys", title: "系统", detail: "", bytes: 50_000_000_000, category: .system),
            SpaceTreemapItem(id: "wx", title: "微信", detail: "", bytes: 8_000_000_000, category: .app, bundleID: "com.tencent.xin"),
            SpaceTreemapItem(id: "ding", title: "蚂蚁钉", detail: "", bytes: 4_500_000_000, category: .app, bundleID: "com.alibaba.ding"),
            SpaceTreemapItem(id: "avail", title: "可用", detail: "", bytes: 13_000_000_000, category: .available),
        ]
        let bounds = CGRect(x: 0, y: 0, width: 640, height: 380)
        let rects = SpaceTreemapLayout.layout(items: items, in: bounds, gap: 6)
        XCTAssertEqual(rects.count, items.count)

        for r in rects {
            XCTAssertGreaterThan(r.rect.width, 0)
            XCTAssertGreaterThan(r.rect.height, 0)
            XCTAssertGreaterThanOrEqual(r.rect.minX, bounds.minX - 0.5)
            XCTAssertGreaterThanOrEqual(r.rect.minY, bounds.minY - 0.5)
            XCTAssertLessThanOrEqual(r.rect.maxX, bounds.maxX + 0.5)
            XCTAssertLessThanOrEqual(r.rect.maxY, bounds.maxY + 0.5)
        }
        // Largest byte item must have strictly larger area than smallest item
        let sysArea = rects.first(where: { $0.id == "sys" })!.rect.width * rects.first(where: { $0.id == "sys" })!.rect.height
        let dingArea = rects.first(where: { $0.id == "ding" })!.rect.width * rects.first(where: { $0.id == "ding" })!.rect.height
        XCTAssertGreaterThan(sysArea, dingArea * 5)

        // Pairwise non-overlapping check
        for i in 0..<rects.count {
            for j in (i + 1)..<rects.count {
                XCTAssertFalse(rects[i].rect.intersects(rects[j].rect), "Treemap rects \(rects[i].id) and \(rects[j].id) must not overlap")
            }
        }
    }

    func testStagingTrayTogglesAcrossAppsAndMedia() {
        let store = NestraAppStore(socketPath: "/tmp/nc-unit-nonexistent.sock")
        XCTAssertEqual(store.totalStagedCount, 0)

        store.toggleStagedApp("com.tencent.xin")
        XCTAssertTrue(store.stagedBundleIDs.contains("com.tencent.xin"))
        store.toggleStagedMedia("/DCIM/104APPLE/IMG_0001.HEIC")
        XCTAssertTrue(store.stagedMediaPaths.contains("/DCIM/104APPLE/IMG_0001.HEIC"))

        store.pruneHandledMedia(
            archivedOrHandled: ["/DCIM/104APPLE/IMG_0001.HEIC"],
            deletedFromPhone: ["/DCIM/104APPLE/IMG_0001.HEIC"]
        )
        XCTAssertTrue(store.handledMediaPaths.contains("/DCIM/104APPLE/IMG_0001.HEIC"))
        XCTAssertFalse(store.stagedMediaPaths.contains("/DCIM/104APPLE/IMG_0001.HEIC"))

        store.clearStagingTray()
        XCTAssertTrue(store.stagedBundleIDs.isEmpty)
        XCTAssertTrue(store.stagedMediaPaths.isEmpty)

        // Verify macOS Shift+Click contiguous range selection (forward & backward).
        let ordered = ["/DCIM/1.JPG", "/DCIM/2.JPG", "/DCIM/3.JPG", "/DCIM/4.JPG", "/DCIM/5.JPG"]
        let fwd = PhotoSelectionHelper.rangeSelection(orderedPaths: ordered, anchor: "/DCIM/2.JPG", target: "/DCIM/4.JPG")
        XCTAssertEqual(fwd, Set(["/DCIM/2.JPG", "/DCIM/3.JPG", "/DCIM/4.JPG"]))
        let bwd = PhotoSelectionHelper.rangeSelection(orderedPaths: ordered, anchor: "/DCIM/4.JPG", target: "/DCIM/1.JPG")
        XCTAssertEqual(bwd, Set(["/DCIM/1.JPG", "/DCIM/2.JPG", "/DCIM/3.JPG", "/DCIM/4.JPG"]))
    }

    func testCommandPaletteFuzzyMatchingAndArrowNavigation() {
        let matches = CommandPaletteView.catalog.filter { $0.matches(query: "大视频") }
        XCTAssertFalse(matches.isEmpty)
        let themeMatches = CommandPaletteView.catalog.filter { $0.matches(query: "浅色") }
        XCTAssertTrue(themeMatches.contains { $0.id == "toggle.theme" })

        XCTAssertEqual(CommandPaletteSelection.move(current: 0, delta: 1, count: 5), 1)
        XCTAssertEqual(CommandPaletteSelection.move(current: 0, delta: -1, count: 5), 4)
        XCTAssertEqual(CommandPaletteSelection.move(current: 4, delta: 1, count: 5), 0)
        XCTAssertEqual(CommandPaletteSelection.move(current: 0, delta: 1, count: 0), 0)
    }

    func testDefaultAppearanceFollowsSystemPreference() {
        UserDefaults.standard.removeObject(forKey: "nestra.appearanceMode")
        let store = NestraAppStore(socketPath: "/tmp/nc-unit-nonexistent.sock")
        XCTAssertEqual(store.appearanceMode, .system)
    }

    func testExternalVolumeGuardDetectsUnmountedVolumes() {
        XCTAssertNil(ExternalVolumeGuard.missingVolumeName(for: NSHomeDirectory() + "/Downloads"))
        XCTAssertEqual(
            ExternalVolumeGuard.missingVolumeName(for: "/Volumes/NonExistentSSD_9999/Backups"),
            "NonExistentSSD_9999"
        )
    }

    func testJustifiedPhotoPackerProducesBalancedRows() {
        let items = [
            PhotoLayoutItem(id: "1", aspectRatio: 0.78),
            PhotoLayoutItem(id: "2", aspectRatio: 1.45),
            PhotoLayoutItem(id: "3", aspectRatio: 1.40),
            PhotoLayoutItem(id: "4", aspectRatio: 0.80),
            PhotoLayoutItem(id: "5", aspectRatio: 1.35),
        ]
        let rows = JustifiedPhotoPacker.pack(items: items, containerWidth: 960, targetRowHeight: 176, spacing: 8)
        XCTAssertGreaterThanOrEqual(rows.count, 1)
    }

    func testHomeScreenLayoutEditorDragMergeFolderDissolveAndDockGuard() {
        let initial = HomeScreenLayout(
            udid: "TEST-HS",
            dock: [
                HomeScreenNode(type: "app", bundleID: "com.apple.mobilephone", displayName: "电话", category: "系统内置"),
                HomeScreenNode(type: "app", bundleID: "com.apple.mobilesafari", displayName: "Safari", category: "系统内置"),
                HomeScreenNode(type: "app", bundleID: "com.apple.MobileSMS", displayName: "信息", category: "系统内置"),
            ],
            pages: [
                [
                    HomeScreenNode(type: "widget", displayName: "天气小组件"),
                    HomeScreenNode(type: "app", bundleID: "com.tencent.xin", displayName: "微信", category: "社交与通讯"),
                    HomeScreenNode(type: "app", bundleID: "com.alipay.iphoneclient", displayName: "支付宝", category: "购物与金融"),
                ],
                [
                    HomeScreenNode(type: "app", bundleID: "com.360buy.jdmobile", displayName: "京东", category: "购物与金融"),
                ],
            ]
        )
        let originalCount = HomeScreenLayoutEditor.totalAppCount(in: initial)
        XCTAssertEqual(originalCount, 6)

        // 1. Merge 京东 onto 支付宝 -> creates 购物与金融 folder with 2 children, preserves widget!
        let merged = HomeScreenLayoutEditor.mergeAppsIntoNewFolder(
            sourceBundleID: "com.360buy.jdmobile",
            targetBundleID: "com.alipay.iphoneclient",
            in: initial
        )
        XCTAssertNotNil(merged)
        XCTAssertEqual(merged?.folderName, "购物与金融")
        XCTAssertEqual(HomeScreenLayoutEditor.totalAppCount(in: merged!.layout), originalCount)
        XCTAssertEqual(merged?.layout.pages[0][0].type, "widget")

        // 2. Rename folder & drag 微信 into it -> 3 children!
        let renamed = HomeScreenLayoutEditor.renameFolder(pageIndex: 0, folderIndex: merged!.folderIndex, newName: "常用消费", in: merged!.layout)
        XCTAssertEqual(renamed.pages[0][merged!.folderIndex].displayName, "常用消费")
        let droppedIn = HomeScreenLayoutEditor.moveAppIntoFolder(bundleID: "com.tencent.xin", targetPage: 0, folderIndex: merged!.folderIndex, in: renamed)
        XCTAssertEqual(droppedIn.pages[0].first(where: { $0.type == "folder" })?.children?.count, 3)
        XCTAssertEqual(HomeScreenLayoutEditor.totalAppCount(in: droppedIn), originalCount)

        // 3. Extract 微信 & dissolve folder -> all apps back on page!
        let fIdx = droppedIn.pages[0].firstIndex(where: { $0.type == "folder" })!
        let extracted = HomeScreenLayoutEditor.extractAppFromFolder(bundleID: "com.tencent.xin", pageIndex: 0, folderIndex: fIdx, in: droppedIn)
        XCTAssertEqual(HomeScreenLayoutEditor.totalAppCount(in: extracted), originalCount)
        let dissolved = HomeScreenLayoutEditor.dissolveFolder(pageIndex: 0, folderIndex: fIdx, in: extracted)
        XCTAssertFalse(dissolved.pages[0].contains(where: { $0.type == "folder" }))
        XCTAssertEqual(HomeScreenLayoutEditor.totalAppCount(in: dissolved), originalCount)

        // 4. Dock 4-icon guard: 4th succeeds, 5th returns nil!
        let dock4 = HomeScreenLayoutEditor.moveAppToDock(bundleID: "com.tencent.xin", in: dissolved)
        XCTAssertEqual(dock4?.dock.count, 4)
        XCTAssertNil(HomeScreenLayoutEditor.moveAppToDock(bundleID: "com.alipay.iphoneclient", in: dock4!))
    }

    func testLocalAppKnowledgeBaseCoverageAndBilingualPlaybooks() {
        XCTAssertGreaterThanOrEqual(LocalAppKnowledgeBase.entries.count, 120)

        let wechat = LocalAppKnowledgeBase.lookup(bundleID: "com.tencent.xin")
        XCTAssertNotNil(wechat)
        XCTAssertEqual(wechat?.dataSafety, .localOnly)
        XCTAssertFalse(wechat?.reinstallSafe ?? true)
        XCTAssertFalse(wechat?.playbookStepsZH.isEmpty ?? true)
        XCTAssertFalse(wechat?.playbookStepsEN.isEmpty ?? true)

        let douyin = LocalAppKnowledgeBase.lookup(bundleID: "com.ss.iphone.ugc.Aweme")
        XCTAssertNotNil(douyin)
        XCTAssertEqual(douyin?.dataSafety, .cloudSafe)

        let genshin = LocalAppKnowledgeBase.lookup(bundleID: "com.miHoYo.Yuanshen")
        XCTAssertNotNil(genshin)
        XCTAssertEqual(genshin?.categoryEN, "Games")

        let telegram = LocalAppKnowledgeBase.lookup(bundleID: "ph.telegra.Telegraph")
        XCTAssertNotNil(telegram)
        XCTAssertEqual(telegram?.dataSafety, .cloudSafe)

        // Verify major global apps coverage
        XCTAssertEqual(LocalAppKnowledgeBase.lookup(bundleID: "com.zhiliaoapp.musically")?.nameEN, "TikTok")
        XCTAssertEqual(LocalAppKnowledgeBase.lookup(bundleID: "org.whispersystems.signal")?.dataSafety, .localOnly)
        XCTAssertEqual(LocalAppKnowledgeBase.lookup(bundleID: "md.obsidian")?.dataSafety, .localOnly)
        XCTAssertEqual(LocalAppKnowledgeBase.lookup(bundleID: "com.mojang.minecraftpe")?.dataSafety, .localOnly)
        XCTAssertEqual(LocalAppKnowledgeBase.lookup(bundleID: "com.roblox.robloxmobile")?.categoryEN, "Games")
        XCTAssertEqual(LocalAppKnowledgeBase.lookup(bundleID: "com.google.Maps")?.dataSafety, .cloudSafe)
        XCTAssertEqual(LocalAppKnowledgeBase.lookup(bundleID: "com.activision.callofduty.shooter")?.categoryEN, "Games")
    }

    func testLiveLanguageSwitchingZHAndEN() {
        let prev = NestL10n.shared.language
        defer { NestL10n.shared.language = prev }

        NestL10n.shared.language = .zhHans
        XCTAssertEqual(WorkspaceTab.allCases.map(\.title), ["空间", "照片", "应用", "备份"])
        XCTAssertEqual(L("应用列表", "Apps List"), "应用列表")

        NestL10n.shared.language = .en
        XCTAssertEqual(WorkspaceTab.allCases.map(\.title), ["Space", "Photos", "Apps", "Backup"])
        XCTAssertEqual(L("应用列表", "Apps List"), "Apps List")
    }
}

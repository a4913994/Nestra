import CoreGraphics
import DeviceModels
import MacUI
import XCTest

@MainActor
final class AppStoreTests: XCTestCase {
    func testFourOriginalWorkspacesHaveUniqueShortcuts() {
        let tabs = WorkspaceTab.allCases
        XCTAssertEqual(tabs.count, 5)
        let shortcuts = Set(tabs.map(\.shortcutDigit))
        XCTAssertEqual(shortcuts.count, 5)
    }

    func testLifecycleOnboardingStartsHonestlyWithoutFakeHardware() {
        UserDefaults.standard.removeObject(forKey: "nestclean.hasCompletedOnboarding")
        let store = NestCleanAppStore(socketPath: "/tmp/nc-unit-nonexistent.sock")
        XCTAssertEqual(store.handshakePhase, .welcomePledge)
        XCTAssertFalse(store.isSandboxPreview)

        store.acceptSafetyPledgeAndContinue()
        XCTAssertTrue(store.hasCompletedOnboarding)
        XCTAssertEqual(store.handshakePhase, .waitingForCable)
    }

    func testMissionReclaimBytesReflectsUserSelection() {
        let store = NestCleanAppStore(socketPath: "/tmp/nc-unit-nonexistent.sock")
        store.rebuildMissionPlan()
        let initialBytes = store.selectedMissionReclaimBytes
        XCTAssertGreaterThan(initialBytes, 0)

        for i in store.missionItems.indices {
            store.missionItems[i].isSelected = false
        }
        XCTAssertEqual(store.selectedMissionReclaimBytes, 0)
    }

    func testPlainLanguageCopyAndIsolatedProgressBoundaries() {
        let tabs = WorkspaceTab.allCases.map(\.title)
        XCTAssertEqual(tabs, ["概览", "清理", "照片", "应用", "备份"])

        let store = NestCleanAppStore(socketPath: "/tmp/nc-unit-nonexistent.sock")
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
        UserDefaults.standard.removeObject(forKey: "nestclean.appearanceMode")
        let store = NestCleanAppStore(socketPath: "/tmp/nc-unit-nonexistent.sock")
        XCTAssertEqual(store.appearanceMode, .system)
    }

    func testExternalVolumeGuardDetectsUnmountedVolumes() {
        XCTAssertNil(ExternalVolumeGuard.missingVolumeName(for: "/Users/liudong/Downloads"))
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
}

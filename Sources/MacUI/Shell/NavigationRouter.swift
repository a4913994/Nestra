import Foundation
import Observation

public enum PhotoRouteFilter: String, Equatable, Hashable, CaseIterable, Sendable {
    case all = "图库"
    case videosOnly = "视频"
    case largeVideos = "大视频"
    case photosOnly = "照片"
}

public enum AppRouteFilter: String, Equatable, Hashable, CaseIterable, Sendable {
    case all = "全部"
    case large = "大于 1 GB"
    case heavyData = "文稿偏大"
}

public enum AppRoute: Equatable, Hashable, Sendable {
    case overview
    case cleanup
    case photos(PhotoRouteFilter)
    case apps(AppRouteFilter)
    case homeScreen
    case vault

    public var workspaceTab: WorkspaceTab {
        switch self {
        case .overview: return .triage
        case .cleanup: return .cleanup
        case .photos: return .media
        case .apps, .homeScreen: return .apps
        case .vault: return .vault
        }
    }

    public var breadcrumbTitle: String {
        switch self {
        case .overview: return "概览"
        case .cleanup: return "清理"
        case .photos(let f): return f == .all ? "照片" : "照片 · \(f.rawValue)"
        case .apps(let f): return f == .all ? "应用" : "应用 · \(f.rawValue)"
        case .homeScreen: return "应用 · 主屏幕"
        case .vault: return "备份"
        }
    }
}

@MainActor
@Observable
public final class NavigationRouter {
    public private(set) var current: AppRoute = .overview
    public private(set) var backStack: [AppRoute] = []
    public private(set) var forwardStack: [AppRoute] = []

    public init(initial: AppRoute = .overview) {
        self.current = initial
    }

    public var canGoBack: Bool { !backStack.isEmpty }
    public var canGoForward: Bool { !forwardStack.isEmpty }

    public func navigate(to route: AppRoute) {
        guard route != current else { return }
        backStack.append(current)
        if backStack.count > 40 {
            backStack.removeFirst(backStack.count - 40)
        }
        current = route
        forwardStack.removeAll()
    }

    public func switchTab(_ tab: WorkspaceTab) {
        switch tab {
        case .triage: navigate(to: .overview)
        case .cleanup: navigate(to: .cleanup)
        case .media: navigate(to: .photos(.all))
        case .apps: navigate(to: .apps(.all))
        case .vault: navigate(to: .vault)
        }
    }

    public func goBack() {
        guard let prev = backStack.popLast() else { return }
        forwardStack.append(current)
        current = prev
    }

    public func goForward() {
        guard let next = forwardStack.popLast() else { return }
        backStack.append(current)
        current = next
    }
}

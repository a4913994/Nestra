import Foundation

/// 5 crisp, symmetrical primary workspaces for NestClean:
/// 空间 (⌘1) · 照片 (⌘2) · 应用 (⌘3) · 主屏 (⌘4) · 备份 (⌘5)
public enum WorkspaceTab: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case triage     // 空间
    case media      // 照片
    case apps       // 应用
    case homeScreen // 主屏
    case vault      // 备份

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .triage: return "空间"
        case .media: return "照片"
        case .apps: return "应用"
        case .homeScreen: return "主屏"
        case .vault: return "备份"
        }
    }

    public var shortLabel: String { title }

    public var systemImage: String {
        switch self {
        case .triage: return "square.grid.2x2"
        case .media: return "photo.on.rectangle"
        case .apps: return "square.stack.3d.up"
        case .homeScreen: return "apps.iphone"
        case .vault: return "externaldrive"
        }
    }

    public var shortcutDigit: Character {
        switch self {
        case .triage: return "1"
        case .media: return "2"
        case .apps: return "3"
        case .homeScreen: return "4"
        case .vault: return "5"
        }
    }
}

public enum RightDrawerKind: String, Identifiable, Sendable {
    case transaction
    case hardwareDetails
    case homeScreen
    case devicesArchive

    public var id: String { rawValue }
}

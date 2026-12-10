import Foundation

/// 5 clear workspaces for NestClean's original top-left text tab strip.
public enum WorkspaceTab: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case triage     // 概览
    case cleanup    // 清理
    case media      // 照片
    case apps       // 应用
    case vault      // 备份

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .triage: return "概览"
        case .cleanup: return "清理"
        case .media: return "照片"
        case .apps: return "应用"
        case .vault: return "备份"
        }
    }

    public var shortLabel: String { title }

    public var systemImage: String {
        switch self {
        case .triage: return "iphone"
        case .cleanup: return "sparkles"
        case .media: return "photo.on.rectangle"
        case .apps: return "square.stack.3d.up"
        case .vault: return "externaldrive"
        }
    }

    public var shortcutDigit: Character {
        switch self {
        case .triage: return "1"
        case .cleanup: return "2"
        case .media: return "3"
        case .apps: return "4"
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

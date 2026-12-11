import Foundation

/// 4 crisp, symmetrical flagship workspaces for NestClean:
/// 空间 (⌘1) · 照片 (⌘2) · 应用 (⌘3，含「应用列表 | 主屏布局」) · 备份 (⌘4)
public enum WorkspaceTab: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case triage // 空间
    case media  // 照片
    case apps   // 应用（内含 应用列表 | 主屏布局）
    case vault  // 备份

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .triage: return "空间"
        case .media: return "照片"
        case .apps: return "应用"
        case .vault: return "备份"
        }
    }

    public var shortLabel: String { title }

    public var systemImage: String {
        switch self {
        case .triage: return "square.grid.2x2"
        case .media: return "photo.on.rectangle"
        case .apps: return "square.stack.3d.up"
        case .vault: return "externaldrive"
        }
    }

    public var shortcutDigit: Character {
        switch self {
        case .triage: return "1"
        case .media: return "2"
        case .apps: return "3"
        case .vault: return "4"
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

import DesignTokens
import Foundation

/// 4 crisp, symmetrical flagship workspaces for NestClean:
/// 空间 / Space (⌘1) · 照片 / Photos (⌘2) · 应用 / Apps (⌘3) · 备份 / Backup (⌘4)
public enum WorkspaceTab: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case triage // 空间 / Space
    case media  // 照片 / Photos
    case apps   // 应用 / Apps
    case vault  // 备份 / Backup

    public var id: String { rawValue }

    @MainActor
    public var title: String {
        switch self {
        case .triage: return L("空间", "Space")
        case .media: return L("照片", "Photos")
        case .apps: return L("应用", "Apps")
        case .vault: return L("备份", "Backup")
        }
    }

    @MainActor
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
